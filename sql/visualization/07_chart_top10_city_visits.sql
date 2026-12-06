-- 1. 汇总指定日期范围内各城市的访问次数
SELECT
    CONCAT(province, ' / ', city) AS city_name,
    SUM(visit_count) AS total_visits
FROM ads_behavior_city_1d
WHERE 1 = 1
[[AND {{biz_date}}]]
GROUP BY
    province,
    city

-- 2. 按访问次数降序排列并提取前十名
ORDER BY
    total_visits DESC,
    province ASC,
    city ASC
LIMIT 10;