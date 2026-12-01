-- ============================================================
-- DWD行为明细数据画像
-- 目的：为DIM维度建模及DWS公共汇总层设计提供数据依据
-- 数据来源：behavior.dwd_behavior_log
-- ============================================================

USE behavior;
SET hive.execution.engine=spark;

-- ============================================================
-- 1. 基础数据特征与字段基数
-- ============================================================

-- 1.1 全量数据规模及字段基数统计
SELECT
    COUNT(*) AS total_count,
    COUNT(DISTINCT dt) AS date_count,
    MIN(dt) AS start_date,
    MAX(dt) AS end_date,
    COUNT(DISTINCT client_ip) AS distinct_ip_count,
    COUNT(DISTINCT device) AS distinct_device_count,
    COUNT(DISTINCT device_type) AS device_type_count,
    COUNT(DISTINCT type) AS network_type_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT city) AS distinct_city_count,
    COUNT(DISTINCT province) AS distinct_province_count,
    COUNT(DISTINCT city, province) AS distinct_area_count
FROM behavior.dwd_behavior_log;

-- 1.2 每日数据规模及字段基数统计
SELECT
    dt,
    COUNT(*) AS total_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count,
    COUNT(DISTINCT device) AS distinct_device_count,
    COUNT(DISTINCT device_type) AS device_type_count,
    COUNT(DISTINCT type) AS network_type_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT city) AS distinct_city_count,
    COUNT(DISTINCT province) AS distinct_province_count,
    COUNT(DISTINCT city, province) AS distinct_area_count
FROM behavior.dwd_behavior_log
GROUP BY dt
ORDER BY dt;

-- ============================================================
-- 2. 设备实体与行为特征
-- ============================================================

-- 2.1 设备整体行为特征统计
WITH device_profile AS (
    SELECT
        device,
        COUNT(*) AS visit_count,
        COUNT(DISTINCT dt) AS active_days,
        COUNT(DISTINCT device_type) AS device_type_count,
        COUNT(DISTINCT type) AS network_type_count,
        COUNT(DISTINCT client_ip) AS ip_count,
        COUNT(DISTINCT province) AS province_count,
        COUNT(DISTINCT city, province) AS area_count,
        COUNT(DISTINCT url) AS url_count
    FROM behavior.dwd_behavior_log
    GROUP BY device
)
SELECT
    COUNT(*) AS total_devices,
    SUM(CASE WHEN visit_count = 1 THEN 1 ELSE 0 END)
        AS single_visit_devices,
    SUM(CASE WHEN visit_count > 1 THEN 1 ELSE 0 END)
        AS repeated_visit_devices,
    SUM(CASE WHEN active_days > 1 THEN 1 ELSE 0 END)
        AS cross_day_devices,
    SUM(CASE WHEN device_type_count > 1 THEN 1 ELSE 0 END)
        AS multi_device_type_devices,
    SUM(CASE WHEN network_type_count > 1 THEN 1 ELSE 0 END)
        AS multi_network_devices,
    SUM(CASE WHEN ip_count > 1 THEN 1 ELSE 0 END)
        AS multi_ip_devices,
    SUM(CASE WHEN province_count > 1 THEN 1 ELSE 0 END)
        AS cross_province_devices,
    SUM(CASE WHEN area_count > 1 THEN 1 ELSE 0 END)
        AS cross_area_devices,
    MAX(visit_count) AS max_visit_count,
    ROUND(AVG(visit_count), 2) AS avg_visit_count,
    ROUND(AVG(active_days), 2) AS avg_active_days
FROM device_profile;

-- 2.2 设备访问频次分布
WITH device_visits AS (
    SELECT
        device,
        COUNT(*) AS visit_count
    FROM behavior.dwd_behavior_log
    GROUP BY device
)
SELECT
    visit_count,
    COUNT(*) AS device_count,
    SUM(visit_count) AS total_visits,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)
        AS device_ratio_pct
FROM device_visits
GROUP BY visit_count
ORDER BY visit_count;

-- 2.3 设备活跃天数分布
WITH device_activity AS (
    SELECT
        device,
        COUNT(DISTINCT dt) AS active_days,
        COUNT(*) AS visit_count
    FROM behavior.dwd_behavior_log
    GROUP BY device
)
SELECT
    active_days,
    COUNT(*) AS device_count,
    SUM(visit_count) AS total_visits,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)
        AS device_ratio_pct,
    ROUND(AVG(visit_count), 2) AS avg_visit_count
FROM device_activity
GROUP BY active_days
ORDER BY active_days;

-- 2.4 设备日粒度下的多属性行为特征
WITH device_daily_profile AS (
    SELECT
        dt,
        device,
        COUNT(*) AS visit_count,
        COUNT(DISTINCT device_type) AS device_type_count,
        COUNT(DISTINCT type) AS network_type_count,
        COUNT(DISTINCT province) AS province_count,
        COUNT(DISTINCT city, province) AS area_count
    FROM behavior.dwd_behavior_log
    GROUP BY dt, device
)
SELECT
    COUNT(*) AS total_device_days,
    SUM(CASE WHEN visit_count > 1 THEN 1 ELSE 0 END)
        AS repeated_visit_device_days,
    SUM(CASE WHEN device_type_count > 1 THEN 1 ELSE 0 END)
        AS multi_device_type_days,
    SUM(CASE WHEN network_type_count > 1 THEN 1 ELSE 0 END)
        AS multi_network_days,
    SUM(CASE WHEN province_count > 1 THEN 1 ELSE 0 END)
        AS cross_province_days,
    SUM(CASE WHEN area_count > 1 THEN 1 ELSE 0 END)
        AS cross_area_days,
    MAX(visit_count) AS max_daily_visit_count,
    ROUND(AVG(visit_count), 2) AS avg_daily_visit_count
FROM device_daily_profile;

-- ============================================================
-- 3. 地域维度特征
-- ============================================================

-- 3.1 城市与省份对应关系核验
WITH city_profile AS (
    SELECT
        city,
        COUNT(DISTINCT province) AS province_count
    FROM behavior.dwd_behavior_log
    GROUP BY city
)
SELECT
    COUNT(*) AS total_cities,
    SUM(CASE WHEN province_count = 1 THEN 1 ELSE 0 END)
        AS single_province_cities,
    SUM(CASE WHEN province_count > 1 THEN 1 ELSE 0 END)
        AS multi_province_cities,
    MAX(province_count) AS max_province_count
FROM city_profile;

-- 3.2 省份地域结构及访问量统计
SELECT
    province,
    COUNT(DISTINCT city) AS city_count,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    ROUND(
        COUNT(*) * 1.0 / COUNT(DISTINCT city),
        2
    ) AS avg_visits_per_city,
    ROUND(
        COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (),
        2
    ) AS visit_ratio_pct,
    ROUND(
        COUNT(DISTINCT city) * 100.0
        / SUM(COUNT(DISTINCT city)) OVER (),
        2
    ) AS city_ratio_pct
FROM behavior.dwd_behavior_log
GROUP BY province
ORDER BY visit_count DESC;

-- 3.3 地域组合访问量整体分布
WITH area_profile AS (
    SELECT
        province,
        city,
        COUNT(*) AS visit_count,
        COUNT(DISTINCT device) AS active_device_count
    FROM behavior.dwd_behavior_log
    GROUP BY province, city
)
SELECT
    COUNT(*) AS total_areas,
    SUM(visit_count) AS total_visits,
    MIN(visit_count) AS min_visit_count,
    MAX(visit_count) AS max_visit_count,
    ROUND(AVG(visit_count), 2) AS avg_visit_count,
    ROUND(STDDEV_POP(visit_count), 2) AS std_visit_count,
    PERCENTILE_APPROX(visit_count, 0.25) AS p25_visit_count,
    PERCENTILE_APPROX(visit_count, 0.50) AS p50_visit_count,
    PERCENTILE_APPROX(visit_count, 0.75) AS p75_visit_count
FROM area_profile;

-- ============================================================
-- 4. URL与访问资源特征
-- ============================================================

-- 4.1 URL结构抽样及主机名提取验证
SELECT DISTINCT
    url,
    parse_url(url, 'HOST') AS host,
    parse_url(url, 'PATH') AS url_path
FROM behavior.dwd_behavior_log
ORDER BY url
LIMIT 30;

-- 4.2 URL与主机名整体特征统计
WITH url_profile AS (
    SELECT
        url,
        parse_url(url, 'HOST') AS host,
        parse_url(url, 'PATH') AS url_path
    FROM behavior.dwd_behavior_log
)
SELECT
    COUNT(*) AS total_visits,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT host) AS distinct_host_count,
    COUNT(DISTINCT url_path) AS distinct_path_count,
    SUM(
        CASE
            WHEN host IS NULL OR TRIM(host) = ''
            THEN 1 ELSE 0
        END
    ) AS invalid_host_count,
    SUM(
        CASE
            WHEN url_path IS NULL OR TRIM(url_path) = ''
            THEN 1 ELSE 0
        END
    ) AS empty_path_count
FROM url_profile;

-- 4.3 主机名层级结构及访问量统计
WITH url_profile AS (
    SELECT
        url,
        device,
        parse_url(url, 'HOST') AS host
    FROM behavior.dwd_behavior_log
)
SELECT
    host,
    COUNT(DISTINCT url) AS url_count,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    ROUND(
        COUNT(*) * 1.0 / COUNT(DISTINCT url),
        2
    ) AS avg_visits_per_url,
    ROUND(
        COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (),
        2
    ) AS visit_ratio_pct
FROM url_profile
GROUP BY host
ORDER BY visit_count DESC
LIMIT 30;

-- 4.4 URL访问量整体分布
WITH url_visits AS (
    SELECT
        url,
        COUNT(*) AS visit_count
    FROM behavior.dwd_behavior_log
    GROUP BY url
)
SELECT
    COUNT(*) AS total_urls,
    SUM(visit_count) AS total_visits,
    MIN(visit_count) AS min_visit_count,
    MAX(visit_count) AS max_visit_count,
    ROUND(AVG(visit_count), 2) AS avg_visit_count,
    ROUND(STDDEV_POP(visit_count), 2) AS std_visit_count,
    PERCENTILE_APPROX(visit_count, 0.25) AS p25_visit_count,
    PERCENTILE_APPROX(visit_count, 0.50) AS p50_visit_count,
    PERCENTILE_APPROX(visit_count, 0.75) AS p75_visit_count
FROM url_visits;

-- 4.5 原始URL与标准化URL基数比较
WITH raw_urls AS (
    SELECT
        get_json_object(line, '$.url') AS raw_url
    FROM behavior.ods_behavior_log
),
normalized_urls AS (
    SELECT
        raw_url,
        behavior.url_trans_udf(raw_url) AS normalized_url
    FROM raw_urls
)
SELECT
    COUNT(*) AS total_visits,
    COUNT(DISTINCT raw_url) AS distinct_raw_url_count,
    COUNT(DISTINCT normalized_url) AS distinct_normalized_url_count,
    COUNT(DISTINCT raw_url)
        - COUNT(DISTINCT normalized_url) AS reduced_url_count,
    ROUND(
        (1 - COUNT(DISTINCT normalized_url) * 1.0
        / COUNT(DISTINCT raw_url)) * 100,
        2
    ) AS reduction_ratio_pct
FROM normalized_urls;

-- 4.6 标准化URL访问量及原始URL构成
WITH raw_urls AS (
    SELECT
        get_json_object(line, '$.url') AS raw_url
    FROM behavior.ods_behavior_log
),
normalized_urls AS (
    SELECT
        raw_url,
        behavior.url_trans_udf(raw_url) AS normalized_url
    FROM raw_urls
)
SELECT
    normalized_url,
    COUNT(DISTINCT raw_url) AS raw_url_count,
    COUNT(*) AS visit_count,
    ROUND(
        COUNT(*) * 1.0 / COUNT(DISTINCT raw_url),
        2
    ) AS avg_visits_per_raw_url
FROM normalized_urls
GROUP BY normalized_url
ORDER BY visit_count DESC
LIMIT 20;

-- ============================================================
-- 5. 时间维度特征
-- 业务时区：Asia/Shanghai
-- 原始ts字段为毫秒级Unix时间戳
-- ============================================================

-- 规避当前环境下时间函数与聚合计算的兼容性问题
SET hive.vectorized.execution.enabled=false;
SET hive.vectorized.execution.reduce.enabled=false;


-- 5.1 全周期小时访问量分布
WITH time_profile AS (
    SELECT
        device,
        CAST(
            HOUR(
                FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai')
            ) AS TINYINT
        ) AS event_hour
    FROM behavior.dwd_behavior_log
)
SELECT
    event_hour,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    ROUND(
        COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (),
        2
    ) AS visit_ratio_pct
FROM time_profile
GROUP BY event_hour
ORDER BY event_hour;


-- 5.2 每日小时级访问量统计
WITH time_profile AS (
    SELECT
        dt,
        CAST(
            HOUR(
                FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai')
            ) AS TINYINT
        ) AS event_hour
    FROM behavior.dwd_behavior_log
),
hourly_visits AS (
    SELECT
        dt,
        event_hour,
        COUNT(*) AS visit_count
    FROM time_profile
    GROUP BY dt, event_hour
)
SELECT
    dt,
    COUNT(*) AS covered_hours,
    SUM(visit_count) AS total_visits,
    MIN(visit_count) AS min_hourly_visits,
    MAX(visit_count) AS max_hourly_visits,
    ROUND(AVG(visit_count), 2) AS avg_hourly_visits,
    ROUND(STDDEV_POP(visit_count), 2) AS std_hourly_visits,
    ROUND(
        STDDEV_POP(visit_count) * 100.0
        / AVG(visit_count),
        2
    ) AS cv_pct
FROM hourly_visits
GROUP BY dt
ORDER BY dt;


-- 5.3 小时与网络类型访问量分布
WITH time_profile AS (
    SELECT
        CAST(
            HOUR(
                FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai')
            ) AS TINYINT
        ) AS event_hour,
        type
    FROM behavior.dwd_behavior_log
)
SELECT
    event_hour,
    COUNT(*) AS visit_count,
    SUM(CASE WHEN type = '4G' THEN 1 ELSE 0 END)
        AS visit_4g_count,
    SUM(CASE WHEN type = '5G' THEN 1 ELSE 0 END)
        AS visit_5g_count,
    SUM(CASE WHEN type = 'WIFI' THEN 1 ELSE 0 END)
        AS visit_wifi_count
FROM time_profile
GROUP BY event_hour
ORDER BY event_hour;


-- 5.4 每日事件时间范围核验
SELECT
    dt,
    MIN(ts) AS min_ts,
    MAX(ts) AS max_ts,

    FROM_UTC_TIMESTAMP(
        MIN(ts), 'Asia/Shanghai'
    ) AS first_event_time,

    FROM_UTC_TIMESTAMP(
        MAX(ts), 'Asia/Shanghai'
    ) AS last_event_time,

    ROUND(
        (MAX(ts) - MIN(ts)) / 3600000.0,
        4
    ) AS covered_duration_hours

FROM behavior.dwd_behavior_log
GROUP BY dt
ORDER BY dt;


-- 恢复当前项目的原始向量化执行配置
SET hive.vectorized.execution.enabled=true;
SET hive.vectorized.execution.reduce.enabled=true;

-- ============================================================
-- 6. 多维组合与聚合效果评估
-- ============================================================

-- 6.1 每日候选聚合粒度基数统计
SELECT
    dt,
    COUNT(*) AS detail_count,

    -- 设备主题
    COUNT(DISTINCT device)
        AS device_grain_count,

    -- 地域主题
    COUNT(DISTINCT province, city)
        AS area_grain_count,
    COUNT(DISTINCT province, city, type)
        AS area_network_grain_count,
    COUNT(DISTINCT province, city, type, device_type)
        AS area_network_device_grain_count,

    -- 访问资源主题
    COUNT(DISTINCT url)
        AS url_grain_count,
    COUNT(DISTINCT url, type)
        AS url_network_grain_count,
    COUNT(DISTINCT url, device_type)
        AS url_device_grain_count,
    COUNT(DISTINCT url, type, device_type)
        AS url_network_device_grain_count,

    -- 跨主题组合
    COUNT(DISTINCT province, city, url)
        AS area_url_grain_count,
    COUNT(DISTINCT province, city, url, type, device_type)
        AS full_grain_count

FROM behavior.dwd_behavior_log
GROUP BY dt
ORDER BY dt;

-- 6.2 候选汇总粒度的全周期聚合效果
WITH grain_profile AS (
    SELECT
        dt,
        COUNT(*) AS detail_count,
        COUNT(DISTINCT device) AS device_count,
        COUNT(DISTINCT province, city) AS area_count,
        COUNT(DISTINCT province, city, type)
            AS area_network_count,
        COUNT(DISTINCT province, city, type, device_type)
            AS area_network_device_count,
        COUNT(DISTINCT url) AS url_count,
        COUNT(DISTINCT url, type) AS url_network_count,
        COUNT(DISTINCT url, device_type) AS url_device_count,
        COUNT(DISTINCT url, type, device_type)
            AS url_network_device_count,
        COUNT(DISTINCT province, city, url)
            AS area_url_count,
        COUNT(DISTINCT province, city, url, type, device_type)
            AS full_grain_count
    FROM behavior.dwd_behavior_log
    GROUP BY dt
),
grain_summary AS (
    SELECT
        SUM(detail_count) AS detail_count,
        SUM(device_count) AS device_count,
        SUM(area_count) AS area_count,
        SUM(area_network_count) AS area_network_count,
        SUM(area_network_device_count)
            AS area_network_device_count,
        SUM(url_count) AS url_count,
        SUM(url_network_count) AS url_network_count,
        SUM(url_device_count) AS url_device_count,
        SUM(url_network_device_count)
            AS url_network_device_count,
        SUM(area_url_count) AS area_url_count,
        SUM(full_grain_count) AS full_grain_count
    FROM grain_profile
)
SELECT
    grain_name,
    detail_count,
    aggregated_count,
    detail_count - aggregated_count AS reduced_count,
    ROUND(
        (1 - aggregated_count * 1.0 / detail_count) * 100,
        2
    ) AS reduction_ratio_pct,
    ROUND(
        detail_count * 1.0 / aggregated_count,
        2
    ) AS aggregation_ratio
FROM grain_summary
LATERAL VIEW STACK(
    10,
    'device', device_count,
    'area', area_count,
    'area_network', area_network_count,
    'area_network_device', area_network_device_count,
    'url', url_count,
    'url_network', url_network_count,
    'url_device', url_device_count,
    'url_network_device', url_network_device_count,
    'area_url', area_url_count,
    'full_grain', full_grain_count
) s AS grain_name, aggregated_count
ORDER BY aggregated_count;