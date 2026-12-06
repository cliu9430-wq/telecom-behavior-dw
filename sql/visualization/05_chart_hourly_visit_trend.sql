-- 1. 按小时汇总指定日期范围内的访问次数
SELECT
    event_hour,
    SUM(visit_count) AS total_visits
FROM ads_behavior_hour_1d
WHERE 1 = 1
[[AND {{biz_date}}]]
GROUP BY event_hour
ORDER BY event_hour;