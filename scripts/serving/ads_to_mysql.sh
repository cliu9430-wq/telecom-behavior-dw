#!/usr/bin/env bash

# Keep secrets out of inherited shell tracing and exported shell variables.
set +xa
set -euo pipefail
umask 077

# 1. Define runtime configuration
DATAX_HOME="${DATAX_HOME:-/bigdata/server/datax}"
DATAX_SCRIPT="${DATAX_HOME}/bin/datax.py"
CONF_DIR="${DATAX_CONF_DIR:-/bigdata/conf/datax}"
HDFS_BASE="/behavior/ads"

TABLES=(
    "ads_behavior_overview_1d"
    "ads_behavior_hour_1d"
    "ads_behavior_city_1d"
    "ads_url_network_1d"
    "ads_url_terminal_1d"
    "ads_behavior_device_1d"
)

# 2. Define utility functions
log() {
    printf '[%s] %s\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

fail() {
    log "[ERROR] $*" >&2
    exit 1
}

validate_date() {
    local input_date="$1"
    local normalized_date

    [[ "$input_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] \
        || return 1

    normalized_date=$(date -d "$input_date" +%F 2>/dev/null) \
        || return 1

    [[ "$normalized_date" == "$input_date" ]]
}

list_data_files() {
    local partition="$1" listing="$2"
    local mode length path name found=false

    # Hadoop -ls columns: mode replication owner group bytes date time path.
    while read -r mode _ _ _ length _ _ path; do
        path=${path#"$HDFS_DEFAULT_FS"}
        [[ "$path" == "$partition/"* ]] || continue
        name=${path##*/}
        [[ "$name" == [._]* ]] && continue

        if [[ "$mode" != -* || ! "$length" =~ ^[0-9]+$ ||
              "$path" == *'*'* || "$path" == *'?'* ]]; then
            fail "Unexpected visible HDFS entry: $path"
        fi
        [[ "$length" != 0 ]] || fail "Empty HDFS data file: $path"

        printf '%s\n' "$path"
        found=true
    done <<< "$listing"

    [[ "$found" == true ]] || fail "No visible non-empty data file: $partition"
}

render_job() {
    # Pass the password to the renderer over stdin, not argv or the environment.
    printf '%s' "$MYSQL_PASSWORD" | python3 -c '
import json
import sys

template, target, biz_date, source_files = sys.argv[1:]
try:
    with open(template, encoding="utf-8") as source:
        job = json.load(source)

    content = job["job"]["content"][0]
    reader = content["reader"]["parameter"]
    writer = content["writer"]["parameter"]
    reader["path"] = source_files.splitlines()
    reader["column"][-1]["value"] = biz_date
    writer["preSql"] = [sql.replace("${biz_date}", biz_date) for sql in writer["preSql"]]
    writer["password"] = sys.stdin.buffer.read().decode("utf-8")

    # Escape literal dollar signs before DataX processes the JSON.
    payload = json.dumps(job, ensure_ascii=True, allow_nan=False).replace("$", r"\u0024")
    with open(target, "x", encoding="utf-8") as config:
        config.write(payload)
except (OSError, ValueError, KeyError, IndexError, TypeError):
    sys.exit("Unable to render private DataX job configuration")
' "$@"
}

# 3. Validate input arguments
if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <start_date> <end_date>"
    echo "Example: $0 2026-11-02 2026-11-08"
    exit 1
fi

START_DATE="$1"
END_DATE="$2"

validate_date "$START_DATE" \
    || fail "Invalid start_date: $START_DATE"

validate_date "$END_DATE" \
    || fail "Invalid end_date: $END_DATE"

if [[ "$START_DATE" > "$END_DATE" ]]; then
    fail "start_date must not be later than end_date"
fi

# 4. Check runtime dependencies
command -v python3 >/dev/null 2>&1 \
    || fail "python3 is not available"

command -v hdfs >/dev/null 2>&1 \
    || fail "hdfs command is not available"

[[ -r "$DATAX_SCRIPT" && -s "$DATAX_SCRIPT" ]] \
    || fail "DataX startup script is unavailable"

# 5. Validate the templates and use their HDFS endpoint for preflight.
if ! HDFS_DEFAULT_FS=$(python3 - "$CONF_DIR" "$HDFS_BASE" "${TABLES[@]}" <<'PY'
import json
import re
import sys
from pathlib import Path

conf_dir, hdfs_base, *tables = sys.argv[1:]
default_fs = None
for table in tables:
    path = Path(conf_dir) / f"{table}.json"
    try:
        content, = json.loads(path.read_text(encoding="utf-8"))["job"]["content"]
        reader = content["reader"]["parameter"]
        writer = content["writer"]["parameter"]
        connection, = writer["connection"]
        endpoint = reader["defaultFS"].rstrip("/")
        if (
            not re.fullmatch(r"hdfs://[^/\s]+", endpoint)
            or default_fs not in (None, endpoint)
            or content["reader"]["name"] != "hdfsreader"
            or reader["fileType"] != "orc"
            or reader["path"] != f"{hdfs_base}/{table}/dt=${{biz_date}}/*"
            or reader["column"][-1] != {"value": "${biz_date}", "type": "string"}
            or content["writer"]["name"] != "mysqlwriter"
            or writer["password"] != "${mysql_password}"
            or writer["writeMode"] != "insert"
            or connection["table"] != [table]
            or writer["preSql"] != [f"DELETE FROM {table} WHERE dt = '${{biz_date}}'"]
        ):
            raise ValueError
    except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError):
        sys.exit(f"Invalid DataX template or inconsistent HDFS source: {path}")
    default_fs = endpoint

print(default_fs)
PY
); then
    fail "DataX template preflight failed"
fi

log "[CHECK] All DataX templates passed preflight"

# 6. Generate business dates
BIZ_DATES=()
current_date="$START_DATE"

while [[ "$current_date" < "$END_DATE" || \
         "$current_date" == "$END_DATE" ]]; do

    BIZ_DATES+=("$current_date")

    current_date=$(date -d "$current_date +1 day" +%F)
done

TOTAL_TASKS=$((${#BIZ_DATES[@]} * ${#TABLES[@]}))
COMPLETED_TASKS=0

# 7. Check every source partition before launching any DataX job.
# This is a file metadata check; ORC content and rows are validated separately.
log "[CHECK] Checking HDFS source partitions and file sizes"
SOURCE_FILES=()
for table_index in "${!TABLES[@]}"; do
    table="${TABLES[$table_index]}"
    partition_paths=()
    for biz_date in "${BIZ_DATES[@]}"; do
        partition_paths+=("${HDFS_BASE}/${table}/dt=${biz_date}")
    done

    if ! listing=$(hdfs dfs -fs "$HDFS_DEFAULT_FS" -ls "${partition_paths[@]}"); then
        fail "Missing or unreadable HDFS source partition for $table"
    fi

    for date_index in "${!BIZ_DATES[@]}"; do
        files=$(list_data_files "${partition_paths[$date_index]}" "$listing") || exit 1
        # Store paths in the same date-major order used by the sync loop.
        task_index=$((date_index * ${#TABLES[@]} + table_index))
        SOURCE_FILES[$task_index]="$files"
    done
done

log "[CHECK] All required HDFS partitions passed file metadata checks"

# 8. Read MySQL password
unset MYSQL_PASSWORD
IFS= read -r -s -p "DataX MySQL password: " MYSQL_PASSWORD \
    || fail "Could not read MySQL password"
printf '\n' >&2

[[ -n "$MYSQL_PASSWORD" ]] \
    || fail "MySQL password must not be empty"

RUN_DIR=""
cleanup() {
    unset MYSQL_PASSWORD
    if [[ -n "$RUN_DIR" ]] &&
       ! { rm -f -- "$RUN_DIR/job.json" && rmdir -- "$RUN_DIR"; }; then
        log "[ERROR] Could not clean private DataX directory: $RUN_DIR" >&2
        return 1
    fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
RUN_DIR=$(mktemp -d /tmp/datax-ads.XXXXXXXX) \
    || fail "Could not create private DataX directory"
JOB_FILE="$RUN_DIR/job.json"

# 9. Start batch synchronization
BATCH_START_TIME=$(date +%s)

log "ADS to MySQL batch synchronization started"
log "Date range: ${START_DATE} to ${END_DATE}"
log "Total tasks: ${TOTAL_TASKS}"

for biz_date in "${BIZ_DATES[@]}"; do

    DAY_START_TIME=$(date +%s)

    log "[DAY START] Date: ${biz_date}"

    for table in "${TABLES[@]}"; do

        TASK_START_TIME=$(date +%s)
        conf_file="${CONF_DIR}/${table}.json"

        log "[START] Date: ${biz_date} | Table: ${table}"

        render_job "$conf_file" "$JOB_FILE" "$biz_date" "${SOURCE_FILES[$COMPLETED_TASKS]}" \
            || fail "Could not render config for $table on $biz_date"

        EXIT_CODE=0
        python3 "$DATAX_SCRIPT" --loglevel info \
            -j "-Xms256m -Xmx512m -XX:-HeapDumpOnOutOfMemoryError" \
            "$JOB_FILE" </dev/null || EXIT_CODE=$?
        rm -f -- "$JOB_FILE" || fail "Could not remove private DataX job configuration"

        if [[ "$EXIT_CODE" -eq 0 ]]; then

            COMPLETED_TASKS=$((COMPLETED_TASKS + 1))
            TASK_END_TIME=$(date +%s)
            TASK_DURATION=$((TASK_END_TIME - TASK_START_TIME))

            log "[SUCCESS] Date: ${biz_date} | Table: ${table}"
            log "Task duration: ${TASK_DURATION}s"
            log "Progress: ${COMPLETED_TASKS}/${TOTAL_TASKS}"

        else
            log "[FAILED] Date: ${biz_date} | Table: ${table}"
            log "DataX exit code: ${EXIT_CODE}"
            log "Completed tasks: ${COMPLETED_TASKS}/${TOTAL_TASKS}"
            log "Fix the error, then rerun all six tables for ${biz_date} and reconcile the data."

            exit "$EXIT_CODE"
        fi
    done

    DAY_END_TIME=$(date +%s)
    DAY_DURATION=$((DAY_END_TIME - DAY_START_TIME))

    log "[DAY SUCCESS] Date: ${biz_date}"
    log "Daily duration: ${DAY_DURATION}s"
done

# 10. Print batch execution summary
BATCH_END_TIME=$(date +%s)
TOTAL_DURATION=$((BATCH_END_TIME - BATCH_START_TIME))

log "ADS to MySQL batch synchronization completed successfully"
log "Date range: ${START_DATE} to ${END_DATE}"
log "Completed tasks: ${COMPLETED_TASKS}/${TOTAL_TASKS}"
log "Total duration: ${TOTAL_DURATION}s"
