#!/usr/bin/env bash

# ============================================================
# 任务名称：DWD -> DWS 用户访问行为批量汇总
# 运行节点：hadoop03
# 输入参数：start_date end_date
# 执行方式：按日期循环，五张DWS表串行加载
# 加载策略：静态分区覆盖写入
# ============================================================

set -euo pipefail


# ------------------------------------------------------------
# 1. 基础配置
# ------------------------------------------------------------

SQL_DIR="/bigdata/sql/dws"

SOURCE_TABLE="behavior.dwd_behavior_log"

SCRIPT_START_TIME=$(date +%s)

SUCCESS_TASKS=0


# DWS任务列表，按照数组中的顺序执行
ETL_FILES=(
    "02_etl_dws_behavior_overview_1d.sql"
    "05_etl_dws_behavior_hour_1d.sql"
    "08_etl_dws_behavior_device_1d.sql"
    "11_etl_dws_behavior_area_network_1d.sql"
    "14_etl_dws_behavior_url_network_device_1d.sql"
)


# ------------------------------------------------------------
# 2. 公共函数
# ------------------------------------------------------------

# 输出带时间戳的日志
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# 输出错误信息并终止脚本
fail() {
    log "[ERROR] $*" >&2
    exit 1
}

# 校验日期格式及实际日期合法性
validate_date() {
    local input_date="$1"
    local normalized_date

    # 检查日期格式
    if [[ ! "$input_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
        return 1
    fi

    # 检查实际日期是否合法
    if ! normalized_date=$(date -d "$input_date" '+%F' 2>/dev/null); then
        return 1
    fi

    [[ "$normalized_date" == "$input_date" ]]
}


# ------------------------------------------------------------
# 3. 输入参数校验
# ------------------------------------------------------------

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <start_date> <end_date>" >&2
    echo "Example: $0 2026-11-03 2026-11-08" >&2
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

log "DWS batch task started"
log "Date range: $START_DATE ~ $END_DATE"


# ------------------------------------------------------------
# 4. 运行环境及SQL文件校验
# ------------------------------------------------------------

command -v hive >/dev/null 2>&1 \
    || fail "Hive command not found"

for sql_file in "${ETL_FILES[@]}"; do

    sql_path="${SQL_DIR}/${sql_file}"

    if [[ ! -f "$sql_path" || ! -r "$sql_path" || ! -s "$sql_path" ]]; then
        fail "SQL file missing, unreadable or empty: $sql_path"
    fi

done

log "All ${#ETL_FILES[@]} ETL SQL files validated"


# ------------------------------------------------------------
# 5. DWD源分区预检
# ------------------------------------------------------------

log "Checking source partitions: $SOURCE_TABLE"

if ! SOURCE_PARTITIONS=$(hive -S -e \
    "SHOW PARTITIONS ${SOURCE_TABLE};"); then

    fail "Failed to retrieve DWD source partitions"

fi

current_date="$START_DATE"
TOTAL_DAYS=0

while [[ "$current_date" < "$END_DATE" || "$current_date" == "$END_DATE" ]]; do

    if ! grep -Fxq "dt=${current_date}" <<< "$SOURCE_PARTITIONS"; then
        fail "Missing DWD source partition: dt=${current_date}"
    fi

    TOTAL_DAYS=$((TOTAL_DAYS + 1))

    current_date=$(date -d "$current_date + 1 day" '+%F')

done

TOTAL_TASKS=$((TOTAL_DAYS * ${#ETL_FILES[@]}))

log "All required DWD partitions exist"
log "Total business days: $TOTAL_DAYS"
log "Total ETL tasks: $TOTAL_TASKS"


# ------------------------------------------------------------
# 6. 按日期执行DWS批量ETL
# ------------------------------------------------------------

current_date="$START_DATE"

while [[ "$current_date" < "$END_DATE" || "$current_date" == "$END_DATE" ]]; do

    DAY_START_TIME=$(date +%s)

    log "=================================================="
    log "Processing business date: $current_date"
    log "=================================================="

    # 内层循环：依次执行五张DWS表的ETL
    for sql_file in "${ETL_FILES[@]}"; do

        sql_path="${SQL_DIR}/${sql_file}"

        TASK_START_TIME=$(date +%s)

        log "[START] dt=$current_date, task=$sql_file"

        if hive \
            --hiveconf hive.variable.substitute=true \
            --hiveconf hive.cli.errors.ignore=false \
            --hivevar "biz_date=${current_date}" \
            -f "$sql_path"; then

            TASK_END_TIME=$(date +%s)
            TASK_DURATION=$((TASK_END_TIME - TASK_START_TIME))

            SUCCESS_TASKS=$((SUCCESS_TASKS + 1))

            log "[SUCCESS] dt=$current_date, task=$sql_file"
            log "Task duration: ${TASK_DURATION}s"
            log "Progress: ${SUCCESS_TASKS}/${TOTAL_TASKS}"

        else

            EXIT_CODE=$?

            log "[FAILED] dt=$current_date, task=$sql_file" >&2
            log "Hive exit code: $EXIT_CODE" >&2
            log "Completed tasks: ${SUCCESS_TASKS}/${TOTAL_TASKS}" >&2

            exit "$EXIT_CODE"

        fi

    done

    DAY_END_TIME=$(date +%s)
    DAY_DURATION=$((DAY_END_TIME - DAY_START_TIME))

    log "Business date completed: $current_date"
    log "Daily duration: ${DAY_DURATION}s"

    current_date=$(date -d "$current_date + 1 day" '+%F')

done


# ------------------------------------------------------------
# 7. 输出批量任务执行摘要
# ------------------------------------------------------------

SCRIPT_END_TIME=$(date +%s)
TOTAL_DURATION=$((SCRIPT_END_TIME - SCRIPT_START_TIME))

log "=================================================="
log "DWS batch task completed successfully"
log "Date range: $START_DATE ~ $END_DATE"
log "Business days: $TOTAL_DAYS"
log "Successful tasks: ${SUCCESS_TASKS}/${TOTAL_TASKS}"
log "Total duration: ${TOTAL_DURATION}s"
log "=================================================="