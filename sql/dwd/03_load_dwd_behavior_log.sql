-- ============================================================
-- DWD层：用户访问行为明细数据转换与加载
-- 数据来源：behavior.ods_behavior_log
-- 目标表：behavior.dwd_behavior_log
-- 加载方式：单日静态分区覆盖写入
-- ============================================================

-- 1. 初始化当前会话
USE behavior;
SET hive.execution.engine=spark;

-- 2. 检查源数据分区及记录数量
SELECT
    dt,
    COUNT(*) AS record_count
FROM behavior.ods_behavior_log
WHERE dt = '2026-11-02'
GROUP BY dt;

-- 3. 单日ETL转换与加载
WITH parsed AS (
    SELECT
        get_json_object(line, '$.client_ip')   AS client_ip,
        get_json_object(line, '$.device_type') AS device_type,
        get_json_object(line, '$.type')        AS type,
        get_json_object(line, '$.device')      AS device,
        get_json_object(line, '$.url')         AS raw_url,
        get_json_object(line, '$.time')        AS raw_time
    FROM behavior.ods_behavior_log
    WHERE dt = '2026-11-02'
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
PARTITION (dt = '2026-11-02')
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

-- 4. 检查目标分区及记录数量
SHOW PARTITIONS behavior.dwd_behavior_log;

SELECT
    dt,
    COUNT(*) AS record_count
FROM behavior.dwd_behavior_log
GROUP BY dt
ORDER BY dt;

-- 5. 抽样检查DWD明细数据
SELECT *
FROM behavior.dwd_behavior_log
WHERE dt = '2026-11-02'
LIMIT 20;

-- 6. 检查各字段的NULL值及空字符串
SELECT
    COUNT(*) AS total_count,
    SUM(CASE WHEN client_ip IS NULL OR TRIM(client_ip) = ''
        THEN 1 ELSE 0 END) AS invalid_ip,
    SUM(CASE WHEN device_type IS NULL OR TRIM(device_type) = ''
        THEN 1 ELSE 0 END) AS invalid_device_type,
    SUM(CASE WHEN type IS NULL OR TRIM(type) = ''
        THEN 1 ELSE 0 END) AS invalid_network_type,
    SUM(CASE WHEN device IS NULL OR TRIM(device) = ''
        THEN 1 ELSE 0 END) AS invalid_device,
    SUM(CASE WHEN url IS NULL OR TRIM(url) = ''
        THEN 1 ELSE 0 END) AS invalid_url,
    SUM(CASE WHEN city IS NULL OR TRIM(city) = ''
        THEN 1 ELSE 0 END) AS invalid_city,
    SUM(CASE WHEN province IS NULL OR TRIM(province) = ''
        THEN 1 ELSE 0 END) AS invalid_province,
    SUM(CASE WHEN ts IS NULL
        THEN 1 ELSE 0 END) AS invalid_ts
FROM behavior.dwd_behavior_log
WHERE dt = '2026-11-02';

-- 7. 检查URL标准化及地域映射结果
SELECT
    COUNT(*) AS total_count,
    SUM(CASE WHEN url LIKE 'https://%'
        THEN 1 ELSE 0 END) AS remaining_https,
    SUM(CASE WHEN INSTR(url, '?') > 0
        THEN 1 ELSE 0 END) AS remaining_query_params,
    COUNT(DISTINCT city, province) AS distinct_area_count,
    COUNT(DISTINCT province) AS distinct_province_count
FROM behavior.dwd_behavior_log
WHERE dt = '2026-11-02';

-- 8. 检查时间戳长度及事件时间范围（业务时区：Asia/Shanghai）
-- 直接转换Unix毫秒，与正式DWS小时ETL及DWD质量核验的时区口径一致。
SELECT
    COUNT(*) AS total_count,
    SUM(CASE WHEN ts IS NULL
                  OR LENGTH(CAST(ts AS STRING)) <> 13
        THEN 1 ELSE 0 END) AS invalid_ts_length,
    MIN(ts) AS min_ts,
    MAX(ts) AS max_ts,
    FROM_UTC_TIMESTAMP(MIN(ts), 'Asia/Shanghai') AS min_event_time,
    FROM_UTC_TIMESTAMP(MAX(ts), 'Asia/Shanghai') AS max_event_time
FROM behavior.dwd_behavior_log
WHERE dt = '2026-11-02';

SELECT
    dt,
    TO_DATE(FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai')) AS event_date,
    COUNT(*) AS record_count
FROM behavior.dwd_behavior_log
WHERE dt = '2026-11-02'
GROUP BY
    dt,
    TO_DATE(FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai'));




