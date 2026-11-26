#!/bin/bash

# 任意命令执行失败时停止脚本
set -e

# 1. 校验参数数量
if [ $# -ne 2 ]; then
    echo "Usage: $0 start_date end_date"
    exit 1
fi

START_DATE=$1
END_DATE=$2

# 2. 校验日期格式及日期范围
if [[ ! "$START_DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] ||
   [[ ! "$END_DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo "ERROR: Date format must be YYYY-MM-DD"
    exit 1
fi

if ! date -d "$START_DATE" +%F >/dev/null 2>&1 ||
   ! date -d "$END_DATE" +%F >/dev/null 2>&1; then
    echo "ERROR: Invalid date"
    exit 1
fi

if [[ "$START_DATE" > "$END_DATE" ]]; then
    echo "ERROR: Start date must not be after end date"
    exit 1
fi

# 3. 定义基础路径及目标表
ORIGIN_PATH="/behavior/origin/log"
STAGING_PATH="/behavior/staging/log"
TARGET_TABLE="behavior.ods_behavior_log"

# 4. 初始化当前日期
i="$START_DATE"

# 5. 按日期循环加载数据
while [[ "$i" < "$END_DATE" || "$i" == "$END_DATE" ]]
do
    echo "========== Processing $i =========="

    # 检查原始数据目录及数据是否存在
    if ! hdfs dfs -test -d "${ORIGIN_PATH}/${i}" ||
       ! hdfs dfs -test -s "${ORIGIN_PATH}/${i}/"*; then
        echo "ERROR: Missing or empty source data for $i"
        exit 1
    fi

    # 清理上次执行可能遗留的临时数据
    if hdfs dfs -test -e "${STAGING_PATH}/${i}"; then
        hdfs dfs -rm -r "${STAGING_PATH}/${i}"
    fi

    # 复制原始数据至临时目录
    hdfs dfs -mkdir -p "$STAGING_PATH"
    hdfs dfs -cp "${ORIGIN_PATH}/${i}" "$STAGING_PATH/"

    # 生成分区覆盖加载SQL
    SQL="
    LOAD DATA INPATH '${STAGING_PATH}/${i}'
    OVERWRITE INTO TABLE ${TARGET_TABLE}
    PARTITION (dt = '${i}');
    "

    # 执行Hive SQL
    hive -e "$SQL"

    echo "SUCCESS: $i loaded successfully"

    # 日期递增一天
    i=$(date -d "$i +1 day" +%F)
done

echo "========== All data loaded successfully =========="
