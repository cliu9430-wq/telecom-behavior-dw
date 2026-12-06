-- 1. 统计指定日期范围内的设备日均访问次数
SELECT
    ROUND(
        SUM(visit_count) /
        NULLIF(SUM(active_device_count), 0),
        4
    ) AS avg_visits_per_device_day
FROM ads_behavior_overview_1d
WHERE 1 = 1
[[AND {{biz_date}}]];