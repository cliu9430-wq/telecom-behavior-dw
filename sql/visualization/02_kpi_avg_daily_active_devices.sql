-- 1. 统计指定日期范围内的日均活跃设备数
SELECT
    ROUND(AVG(active_device_count), 2) AS avg_daily_active_devices
FROM ads_behavior_overview_1d
WHERE 1 = 1
[[AND {{biz_date}}]];