-- 1. 统计指定日期范围内的累计访问次数
SELECT
    SUM(visit_count) AS total_visits
FROM ads_behavior_overview_1d
WHERE 1 = 1
[[AND {{biz_date}}]];