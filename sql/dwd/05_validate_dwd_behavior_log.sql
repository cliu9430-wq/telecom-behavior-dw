-- ============================================================
-- DWD层：用户访问行为明细全量数据质量核验
-- 核验范围：全量画像覆盖全部已加载分区，日级对账覆盖正式业务日期范围
-- 数据规模：7个日期分区，共35000条记录
-- ============================================================

-- 1. 初始化当前会话
USE behavior;
SET hive.execution.engine=spark;

-- 2. 检查目标表分区及数据规模
SHOW PARTITIONS behavior.dwd_behavior_log;

SELECT
    COUNT(DISTINCT dt) AS partition_count,
    COUNT(*) AS total_count
FROM behavior.dwd_behavior_log;

-- 3. 检查ODS与DWD各日期分区记录数的一致性
-- 使用固定七天实验日期，来源扫描范围与下方日期集合保持一致。
-- 缺失侧的计数和差值保留NULL；两侧均有记录时，差值仍为DWD减ODS。
WITH expected_dates AS (
    SELECT STACK(
        7,
        '2026-11-02',
        '2026-11-03',
        '2026-11-04',
        '2026-11-05',
        '2026-11-06',
        '2026-11-07',
        '2026-11-08'
    ) AS dt
),
ods_count AS (
    SELECT
        dt,
        COUNT(*) AS record_count
    FROM behavior.ods_behavior_log
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt
),
dwd_count AS (
    SELECT
        dt,
        COUNT(*) AS record_count
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt
)
SELECT
    e.dt,
    o.record_count AS ods_count,
    d.record_count AS dwd_count,
    d.record_count - o.record_count AS count_diff,
    CASE
        WHEN o.dt IS NOT NULL AND d.dt IS NOT NULL
         AND o.record_count = d.record_count THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result,
    CASE
        WHEN o.dt IS NULL AND d.dt IS NULL THEN 'ALL_MISSING'
        WHEN o.dt IS NULL OR d.dt IS NULL THEN 'PARTIAL_MISSING'
        ELSE 'COMPLETE'
    END AS date_coverage
FROM expected_dates e
LEFT JOIN ods_count o ON e.dt = o.dt
LEFT JOIN dwd_count d ON e.dt = d.dt
ORDER BY e.dt;

-- 4. 检查全部业务字段的NULL值及空字符串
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
FROM behavior.dwd_behavior_log;

-- 5. 检查URL标准化及地域映射结果
SELECT
    COUNT(*) AS total_count,
    SUM(CASE WHEN url LIKE 'https://%'
        THEN 1 ELSE 0 END) AS remaining_https,
    SUM(CASE WHEN INSTR(url, '?') > 0
        THEN 1 ELSE 0 END) AS remaining_query_params,
    COUNT(DISTINCT city, province) AS distinct_area_count,
    COUNT(DISTINCT province) AS distinct_province_count
FROM behavior.dwd_behavior_log;

-- 5.1 检查相同IP的地域映射一致性
WITH ip_area AS (
    SELECT
        client_ip,
        COUNT(*) AS record_count,
        COUNT(DISTINCT dt) AS date_count,
        COUNT(DISTINCT city, province) AS area_count
    FROM behavior.dwd_behavior_log
    GROUP BY client_ip
)
SELECT
    COUNT(*) AS distinct_ip_count,
    SUM(CASE WHEN record_count > 1
        THEN 1 ELSE 0 END) AS repeated_ip_count,
    SUM(CASE WHEN date_count > 1
        THEN 1 ELSE 0 END) AS cross_day_ip_count,
    SUM(CASE WHEN area_count > 1
        THEN 1 ELSE 0 END) AS inconsistent_ip_count
FROM ip_area;

-- 6. 检查时间戳长度及事件日期归属（业务时区：Asia/Shanghai）
-- BIGINT事件时间戳为Unix毫秒，与DWS小时ETL使用相同的转换及向量化设置。
SET hive.vectorized.execution.enabled=false;
SET hive.vectorized.execution.reduce.enabled=false;

WITH business_events AS (
    SELECT
        dt,
        ts,
        FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai') AS event_time
    FROM behavior.dwd_behavior_log
)
SELECT
    dt,
    COUNT(*) AS record_count,
    SUM(CASE WHEN ts IS NULL
                  OR LENGTH(CAST(ts AS STRING)) <> 13
        THEN 1 ELSE 0 END) AS invalid_ts_length,
    SUM(CASE WHEN event_time IS NULL
                  OR dt IS NULL
                  OR CAST(TO_DATE(event_time) AS STRING) <> dt
        THEN 1 ELSE 0 END) AS date_mismatch_count,
    MIN(event_time) AS min_event_time,
    MAX(event_time) AS max_event_time
FROM business_events
GROUP BY dt
ORDER BY dt;

RESET hive.vectorized.execution.reduce.enabled;
RESET hive.vectorized.execution.enabled;

-- 7.1 检查设备类型分布
SELECT
    device_type,
    COUNT(*) AS record_count
FROM behavior.dwd_behavior_log
GROUP BY device_type
ORDER BY record_count DESC;


-- 7.2 检查网络接入类型分布
SELECT
    type,
    COUNT(*) AS record_count
FROM behavior.dwd_behavior_log
GROUP BY type
ORDER BY record_count DESC;


-- 7.3 检查省级地域属性分布
SELECT
    province,
    COUNT(*) AS record_count
FROM behavior.dwd_behavior_log
GROUP BY province
ORDER BY record_count DESC;
