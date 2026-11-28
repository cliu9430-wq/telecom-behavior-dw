#!/bin/bash

# ============================================================
# DWD层：用户访问行为明细批量加载脚本
# 数据来源：behavior.ods_behavior_log
# 目标表：behavior.dwd_behavior_log
# 参数：开始日期、结束日期（YYYY-MM-DD）
# 加载方式：逐日静态分区覆盖写入
# ============================================================

set -e

# 1. 检查参数数量
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <start_date> <end_date>"
    exit 1
fi

START_DATE="$1"
END_DATE="$2"

SOURCE_TABLE="behavior.ods_behavior_log"
SQL_FILE="/bigdata/sql/dwd/04_etl_dwd_behavior_log.sql"


# 2. 检查日期格式及合法性
validate_date() {
    local input_date="$1"

    if [[ ! "$input_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
        return 1
    fi

    if [[ "$(date -d "$input_date" +%F 2>/dev/null)" != "$input_date" ]]; then
        return 1
    fi
}

if ! validate_date "$START_DATE" || ! validate_date "$END_DATE"; then
    echo "ERROR: Invalid date. Expected YYYY-MM-DD."
    exit 1
fi

if [[ "$START_DATE" > "$END_DATE" ]]; then
    echo "ERROR: Start date must not be later than end date."
    exit 1
fi


# 3. 检查ETL SQL文件
if [ ! -s "$SQL_FILE" ] || [ ! -r "$SQL_FILE" ]; then
    echo "ERROR: SQL file is missing, empty or unreadable: $SQL_FILE"
    exit 1
fi


# 4. 获取ODS源表分区列表
echo "Checking source table partitions..."

if ! SOURCE_PARTITIONS=$(hive -S -e "SHOW PARTITIONS ${SOURCE_TABLE};"); then
    echo "ERROR: Failed to retrieve source partitions."
    exit 1
fi


# 5. 预检查全部待处理日期的源分区
i="$START_DATE"

while [[ "$i" < "$END_DATE" || "$i" == "$END_DATE" ]]; do

    if ! grep -Fxq "dt=${i}" <<< "$SOURCE_PARTITIONS"; then
        echo "ERROR: Source partition dt=${i} does not exist."
        exit 1
    fi

    i=$(date -d "$i +1 day" +%F)
done


# 6. 逐日执行ETL任务
echo "========================================"
echo "DWD batch loading started"
echo "Date range: $START_DATE to $END_DATE"
echo "========================================"

i="$START_DATE"
SUCCESS_COUNT=0

while [[ "$i" < "$END_DATE" || "$i" == "$END_DATE" ]]; do

    echo "[$(date '+%F %T')] Processing dt=${i}"

    if hive --hivevar biz_date="$i" -f "$SQL_FILE"; then

        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
        echo "[$(date '+%F %T')] SUCCESS: dt=${i}"

    else

        EXIT_CODE=$?
        echo "[$(date '+%F %T')] FAILED: dt=${i}"
        echo "Hive exit code: $EXIT_CODE"
        echo "Completed partitions: $SUCCESS_COUNT"
        exit "$EXIT_CODE"

    fi

    i=$(date -d "$i +1 day" +%F)

done


# 7. 输出批量加载结果
echo "========================================"
echo "DWD batch loading completed"
echo "Date range: $START_DATE to $END_DATE"
echo "Successful partitions: $SUCCESS_COUNT"
echo "========================================"
