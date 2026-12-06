-- 1. 统计指定日期范围内的累计活跃设备日数
SELECT
    SUM(active_device_count) AS active_device_days
FROM ads_behavior_overview_1d
WHERE 1 = 1
[[AND {{biz_date}}]];