-- 1. 直接查询 DWD 明细层
SELECT
    dt,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count
FROM behavior.dwd_behavior_log
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
GROUP BY dt
ORDER BY dt;


-- 2. 查询 DWS 预聚合层
SELECT
    dt,
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count
FROM behavior.dws_behavior_overview_1d
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
ORDER BY dt;


-- ============================================================
-- 3. 执行计划对比
-- ============================================================

-- 3.1 T01-A：DWD每日整体访问概况执行计划

EXPLAIN
SELECT
    dt,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count
FROM behavior.dwd_behavior_log
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
GROUP BY dt
ORDER BY dt;

-- 3.2 T01-B：DWS每日整体访问概况执行计划

EXPLAIN
SELECT
    dt,
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count
FROM behavior.dws_behavior_overview_1d
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
ORDER BY dt;


-- ============================================================
-- T02：每小时访问趋势查询对比
-- ============================================================

-- T02-A：DWD明细层实时聚合

SET hive.vectorized.execution.enabled=false;

SELECT
    dt,
    HOUR(FROM_UNIXTIME(CAST(ts / 1000 AS BIGINT))) AS event_hour,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count
FROM behavior.dwd_behavior_log
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
GROUP BY
    dt,
    HOUR(FROM_UNIXTIME(CAST(ts / 1000 AS BIGINT)))
ORDER BY dt, event_hour;

-- T02-B：DWS预聚合层直接查询

SELECT
    dt,
    event_hour,
    visit_count,
    active_device_count
FROM behavior.dws_behavior_hour_1d
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
ORDER BY dt, event_hour;

SET hive.vectorized.execution.enabled=true;


-- ============================================================
-- T03：区域网络访问分布查询对比
-- ============================================================

-- T03-A：DWD明细层实时聚合

SELECT
    dt,
    province,
    city,
    type,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count
FROM behavior.dwd_behavior_log
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
GROUP BY dt, province, city, type
ORDER BY dt, province, city, type;

-- T03-B：DWS预聚合层直接查询

SELECT
    dt,
    province,
    city,
    type,
    visit_count,
    active_device_count
FROM behavior.dws_behavior_area_network_1d
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
ORDER BY dt, province, city, type;



