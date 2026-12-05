#!/usr/bin/env bash

set -euo pipefail

# ============================================================
# 脚本用途：批量加工ADS访问行为分析指标
# 数据来源：DWS公共汇总层及DIM维度层
# 执行方式：按业务日期循环，依次执行六个ETL任务
# 执行参数：start_date end_date
# ============================================================


# 1. 基础配置

SQL_DIR="/bigdata/sql/ads"

SOURCE_TABLES=(
    "behavior.dws_behavior_overview_1d"
    "behavior.dws_behavior_hour_1d"
    "behavior.dws_behavior_device_1d"
    "behavior.dws_behavior_area_network_1d"
    "behavior.dws_behavior_url_network_device_1d"
)

DIM_TABLES=(
    "behavior.dim_date"
    "behavior.dim_area"
    "behavior.dim_url"
)

ETL_FILES=(
    "02_etl_ads_behavior_overview_1d.sql"
    "05_etl_ads_behavior_hour_1d.sql"
    "08_etl_ads_behavior_city_1d.sql"
    "11_etl_ads_url_network_1d.sql"
    "14_etl_ads_url_terminal_1d.sql"
    "17_etl_ads_behavior_device_1d.sql"
)


# 2. 日志及参数校验函数

log() {
    printf '[%s] %s\n' "$(date '+%F %T')" "$*"
}

fail() {
    log "[ERROR] $*" >&2
    exit 1
}

validate_date() {
    local input_date="$1"
    local normalized_date

    [[ "$input_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1

    normalized_date=$(date -d "$input_date" +%F 2>/dev/null) || return 1

    [[ "$normalized_date" == "$input_date" ]]
}


# 3. 检查执行参数

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 start_date end_date" >&2
    echo "Example: $0 2026-11-03 2026-11-08" >&2
    exit 1
fi

START_DATE="$1"
END_DATE="$2"

validate_date "$START_DATE" || fail "Invalid start_date: $START_DATE"
validate_date "$END_DATE" || fail "Invalid end_date: $END_DATE"

if [[ "$START_DATE" > "$END_DATE" ]]; then
    fail "start_date must not be later than end_date"
fi


# 4. 检查Hive命令及ETL文件

command -v hive >/dev/null 2>&1 || fail "Hive command not found"

for sql_file in "${ETL_FILES[@]}"; do
    sql_path="${SQL_DIR}/${sql_file}"

    if [[ ! -f "$sql_path" || ! -r "$sql_path" || ! -s "$sql_path" ]]; then
        fail "SQL file missing, unreadable or empty: $sql_path"
    fi
done

log "[SUCCESS] All ETL SQL files are available"


# 5. 生成待加工日期列表

BIZ_DATES=()
current_date="$START_DATE"

while [[ "$current_date" < "$END_DATE" || "$current_date" == "$END_DATE" ]]; do
    BIZ_DATES+=("$current_date")
    current_date=$(date -d "$current_date + 1 day" +%F)
done

TOTAL_DAYS=${#BIZ_DATES[@]}
TASKS_PER_DAY=${#ETL_FILES[@]}
TOTAL_TASKS=$((TOTAL_DAYS * TASKS_PER_DAY))


# 6. 检查全部DWS上游分区
#    所有日期及所有来源表均通过检查后，才允许执行ETL

for source_table in "${SOURCE_TABLES[@]}"; do

    log "[CHECK] Checking source partitions: $source_table"

    if ! source_partitions=$(hive -S \
        --hiveconf hive.cli.errors.ignore=false \
        -e "SHOW PARTITIONS ${source_table};"); then

        fail "Failed to retrieve partitions: $source_table"
    fi

    for biz_date in "${BIZ_DATES[@]}"; do
        if ! grep -Fxq "dt=${biz_date}" <<< "$source_partitions"; then
            fail "Missing source partition: ${source_table}/dt=${biz_date}"
        fi
    done

    log "[SUCCESS] Source partitions available: $source_table"

done


# 7. 检查DIM维度表是否可读取且非空
#    只读取一条记录，不重复执行完整的维度质量核验

for dim_table in "${DIM_TABLES[@]}"; do

    log "[CHECK] Checking dimension table: $dim_table"

    if ! dim_sample=$(hive -S \
        --hiveconf hive.cli.errors.ignore=false \
        -e "SELECT 1 FROM ${dim_table} LIMIT 1;"); then

        fail "Failed to read dimension table: $dim_table"
    fi

    if ! grep -Fxq "1" <<< "$dim_sample"; then
        fail "Dimension table is empty: $dim_table"
    fi

    log "[SUCCESS] Dimension table available: $dim_table"

done


# 8. 初始化批量任务统计信息

COMPLETED_TASKS=0
BATCH_START_TIME=$(date +%s)

log "============================================================"
log "ADS batch ETL started"
log "Date range: $START_DATE to $END_DATE"
log "Total days: $TOTAL_DAYS"
log "Tasks per day: $TASKS_PER_DAY"
log "Total tasks: $TOTAL_TASKS"
log "============================================================"


# 9. 按日期循环，串行执行每日六个ETL任务

for biz_date in "${BIZ_DATES[@]}"; do

    DAY_START_TIME=$(date +%s)

    log "------------------------------------------------------------"
    log "Processing business date: $biz_date"
    log "------------------------------------------------------------"

    for sql_file in "${ETL_FILES[@]}"; do

        TASK_START_TIME=$(date +%s)
        sql_path="${SQL_DIR}/${sql_file}"

        log "[START] Date: $biz_date | SQL: $sql_file"

        # 9.1 执行ETL，并传入当前业务日期
        if hive \
            --hiveconf hive.variable.substitute=true \
            --hiveconf hive.cli.errors.ignore=false \
            --hivevar "biz_date=${biz_date}" \
            -f "$sql_path"; then

            # 9.2 记录成功任务及执行耗时
            TASK_END_TIME=$(date +%s)
            TASK_DURATION=$((TASK_END_TIME - TASK_START_TIME))
            COMPLETED_TASKS=$((COMPLETED_TASKS + 1))

            log "[SUCCESS] Date: $biz_date | SQL: $sql_file"
            log "Task duration: ${TASK_DURATION}s"
            log "Progress: ${COMPLETED_TASKS}/${TOTAL_TASKS}"

        else

            # 9.3 任务失败时立即终止，保留Hive原始退出码
            EXIT_CODE=$?

            log "[FAILED] Date: $biz_date | SQL: $sql_file" >&2
            log "Hive exit code: $EXIT_CODE" >&2
            log "Completed tasks: ${COMPLETED_TASKS}/${TOTAL_TASKS}" >&2

            exit "$EXIT_CODE"

        fi

    done

    DAY_END_TIME=$(date +%s)
    DAY_DURATION=$((DAY_END_TIME - DAY_START_TIME))

    log "Business date completed: $biz_date"
    log "Daily duration: ${DAY_DURATION}s"

done


# 10. 输出批量任务执行结果

BATCH_END_TIME=$(date +%s)
BATCH_DURATION=$((BATCH_END_TIME - BATCH_START_TIME))

log "============================================================"
log "ADS batch ETL completed successfully"
log "Date range: $START_DATE to $END_DATE"
log "Completed tasks: ${COMPLETED_TASKS}/${TOTAL_TASKS}"
log "Total duration: ${BATCH_DURATION}s"
log "============================================================"