-- 1. 检查目标日期分区
SHOW PARTITIONS behavior.ads_behavior_hour_1d;

-- 2. 读取 ADS 结果和 DWS 小时基准
WITH ads_hourly AS (
    SELECT event_hour, visit_count, active_device_count,
           avg_visits_per_device, daily_visit_ratio
    FROM behavior.ads_behavior_hour_1d
    WHERE dt = '${hivevar:biz_date}'
),
dws_hourly AS (
    SELECT event_hour, visit_count, active_device_count
    FROM behavior.dws_behavior_hour_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 3. 检查日概况来源行数，并取出唯一日访问总量
dws_daily AS (
    SELECT COUNT(*) AS daily_rows, MAX(visit_count) AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 4. 双向核对小时键和指标，检查缺失、多余及数值差异
compared AS (
    SELECT
        a.event_hour AS ads_hour,
        h.event_hour AS dws_hour,
        a.visit_count,
        a.daily_visit_ratio,
        d.daily_rows,
        d.daily_visit_count,
        CASE
            WHEN a.event_hour BETWEEN 0 AND 23
             AND h.event_hour IS NOT NULL
             AND a.visit_count = h.visit_count
             AND a.active_device_count = h.active_device_count
             AND h.active_device_count BETWEEN 1 AND h.visit_count
             AND a.avg_visits_per_device = CAST(
                    CAST(h.visit_count AS DOUBLE) / h.active_device_count
                    AS DECIMAL(18,4)
                 )
             AND a.daily_visit_ratio BETWEEN 0 AND 1
             AND a.daily_visit_ratio = CAST(
                    CAST(h.visit_count AS DOUBLE) / d.daily_visit_count
                    AS DECIMAL(12,6)
                 )
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads_hourly a
    FULL OUTER JOIN dws_hourly h
        ON a.event_hour = h.event_hour
    CROSS JOIN dws_daily d
)

-- 5. 核验小时粒度、逐小时指标及全天访问量守恒
SELECT
    COUNT(ads_hour) AS ads_rows,
    COUNT(dws_hour) AS dws_rows,
    COUNT(DISTINCT ads_hour) AS distinct_ads_hours,
    SUM(visit_count) AS total_visits,
    SUM(daily_visit_ratio) AS total_visit_ratio,
    COALESCE(SUM(mismatch_flag), 0) AS mismatch_rows,
    CASE
        WHEN COUNT(ads_hour) > 0
         AND COUNT(ads_hour) = COUNT(dws_hour)
         AND COUNT(ads_hour) = COUNT(DISTINCT ads_hour)
         AND MAX(daily_rows) = 1
         AND MAX(daily_visit_count) > 0
         AND SUM(visit_count) = MAX(daily_visit_count)
         AND SUM(mismatch_flag) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;