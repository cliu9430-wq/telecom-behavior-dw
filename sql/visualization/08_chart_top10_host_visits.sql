-- 1. 按主机名汇总指定日期范围内的访问次数
SELECT
    host,
    SUM(visit_count) AS total_visits
FROM ads_url_network_1d
WHERE 1 = 1
[[AND {{biz_date}}]]
GROUP BY host

-- 2. 按访问次数降序排列并提取前十名
ORDER BY
    total_visits DESC,
    host ASC
LIMIT 10;