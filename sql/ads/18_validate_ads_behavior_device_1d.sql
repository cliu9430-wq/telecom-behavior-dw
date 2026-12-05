-- 1. 检查目标日期分区
SHOW PARTITIONS behavior.ads_behavior_device_1d;

-- 2. 查看各类别结果，与首日探索基线对照
SELECT
    activity_level,
    device_count,
    visit_count,
    device_ratio,
    visit_ratio,
    avg_visits_per_device
FROM behavior.ads_behavior_device_1d
WHERE dt = '${hivevar:biz_date}'
ORDER BY activity_level;

-- 3. 读取DWS概况表作为独立的日总量基准
WITH daily AS (
    SELECT
        dt,
        COUNT(*) AS daily_rows,
        MAX(active_device_count) AS daily_device_count,
        MAX(visit_count) AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt
),

-- 4. 检查分类是否有效，以及派生指标能否反算出原始计数
checks AS (
    SELECT
        a.activity_level,
        a.device_count,
        a.visit_count,
        d.daily_rows,
        d.daily_device_count,
        d.daily_visit_count,
        CASE
            WHEN a.device_count > 0
             AND (
                    (a.activity_level = 'single' AND a.visit_count = a.device_count)
                 OR (a.activity_level = 'double' AND a.visit_count = 2 * a.device_count)
                 OR (a.activity_level = 'multiple' AND a.visit_count >= 3 * a.device_count)
                 )
             AND d.daily_device_count > 0
             AND d.daily_visit_count > 0
             AND a.device_ratio BETWEEN 0 AND 1
             AND a.visit_ratio BETWEEN 0 AND 1
             AND ABS(a.device_ratio * d.daily_device_count - a.device_count)
                 <= d.daily_device_count * 0.0000005
             AND ABS(a.visit_ratio * d.daily_visit_count - a.visit_count)
                 <= d.daily_visit_count * 0.0000005
             AND ABS(a.avg_visits_per_device * a.device_count - a.visit_count)
                 <= a.device_count * 0.00005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM behavior.ads_behavior_device_1d a
    LEFT JOIN daily d
        ON a.dt = d.dt
    WHERE a.dt = '${hivevar:biz_date}'
)

-- 5. 汇总异常数量，检查类别唯一性及设备数、访问量守恒
SELECT
    COUNT(*) AS category_rows,
    SUM(device_count) AS total_devices,
    SUM(visit_count) AS total_visits,
    COALESCE(SUM(mismatch_flag), 0) AS mismatch_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(*) = COUNT(DISTINCT activity_level)
         AND MAX(daily_rows) = 1
         AND SUM(device_count) = MAX(daily_device_count)
         AND SUM(visit_count) = MAX(daily_visit_count)
         AND SUM(mismatch_flag) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks;