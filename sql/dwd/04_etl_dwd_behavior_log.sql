-- ============================================================
-- DWD层：用户访问行为明细ETL
-- 数据来源：behavior.ods_behavior_log
-- 目标表：behavior.dwd_behavior_log
-- 运行参数：biz_date（YYYY-MM-DD）
-- 加载方式：单日静态分区覆盖写入
-- 调用方式：由Shell脚本传入业务日期
-- ============================================================

-- 1. 初始化会话
USE behavior;
SET hive.execution.engine=spark;

-- 2. 提取、转换并加载指定日期的数据
WITH parsed AS (
    SELECT
        get_json_object(line, '$.client_ip')   AS client_ip,
        get_json_object(line, '$.device_type') AS device_type,
        get_json_object(line, '$.type')        AS type,
        get_json_object(line, '$.device')      AS device,
        get_json_object(line, '$.url')         AS raw_url,
        get_json_object(line, '$.time')        AS raw_time
    FROM behavior.ods_behavior_log
    WHERE dt = '${hivevar:biz_date}'
),
transformed AS (
    SELECT
        client_ip,
        device_type,
        type,
        device,
        behavior.url_trans_udf(raw_url) AS url,
        behavior.get_city_by_ip(client_ip) AS area,
        CAST(raw_time AS BIGINT) AS ts
    FROM parsed
)
INSERT OVERWRITE TABLE behavior.dwd_behavior_log
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    client_ip,
    device_type,
    type,
    device,
    url,
    split(area, '_')[0] AS city,
    split(area, '_')[1] AS province,
    ts
FROM transformed;