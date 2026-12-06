#!/usr/bin/env bash

set -euo pipefail

# 1. Define runtime configuration
DATAX_HOME="${DATAX_HOME:-/bigdata/server/datax}"
DATAX_SCRIPT="${DATAX_HOME}/bin/datax.py"
CONF_DIR="/bigdata/conf/datax"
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

# 5. Validate DataX configuration files
for table in "${TABLES[@]}"; do
    conf_file="${CONF_DIR}/${table}.json"

    [[ -f "$conf_file" && -r "$conf_file" && -s "$conf_file" ]] \
        || fail "Configuration missing, unreadable or empty: $conf_file"

    python3 -m json.tool "$conf_file" >/dev/null \
        || fail "Invalid JSON configuration: $conf_file"
done

log "[CHECK] All DataX configuration files are valid"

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

# 7. Check all source partitions before synchronization
log "[CHECK] Checking HDFS source partitions"

for table in "${TABLES[@]}"; do
    table_path="${HDFS_BASE}/${table}"

    if ! partition_list=$(hdfs dfs -ls "$table_path"); then
        fail "Failed to list HDFS partitions: $table_path"
    fi

    for biz_date in "${BIZ_DATES[@]}"; do
        partition_path="${table_path}/dt=${biz_date}"

        if ! awk '{print $NF}' <<< "$partition_list" \
            | grep -Fxq "$partition_path"; then
            fail "Missing source partition: $partition_path"
        fi

        if ! hdfs dfs -test -e "${partition_path}/*"; then
            fail "No source file found: $partition_path"
        fi
    done
done

log "[CHECK] All required source partitions are available"

# 8. Read MySQL password
read -r -s -p "DataX MySQL password: " MYSQL_PASSWORD
echo

[[ -n "$MYSQL_PASSWORD" ]] \
    || fail "MySQL password must not be empty"

trap 'unset MYSQL_PASSWORD' EXIT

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

        if python3 "$DATAX_SCRIPT" \
            -j "-Xms256m -Xmx512m" \
            -p "-Dbiz_date=${biz_date} -Dmysql_password=${MYSQL_PASSWORD}" \
            "$conf_file"; then

            COMPLETED_TASKS=$((COMPLETED_TASKS + 1))
            TASK_END_TIME=$(date +%s)
            TASK_DURATION=$((TASK_END_TIME - TASK_START_TIME))

            log "[SUCCESS] Date: ${biz_date} | Table: ${table}"
            log "Task duration: ${TASK_DURATION}s"
            log "Progress: ${COMPLETED_TASKS}/${TOTAL_TASKS}"

        else
            EXIT_CODE=$?

            log "[FAILED] Date: ${biz_date} | Table: ${table}"
            log "DataX exit code: ${EXIT_CODE}"
            log "Completed tasks: ${COMPLETED_TASKS}/${TOTAL_TASKS}"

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