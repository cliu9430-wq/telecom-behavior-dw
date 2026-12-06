-- 1. 按终端类型汇总指定日期范围内的访问次数
SELECT
    CASE device_type
        WHEN 'pc' THEN 'PC'
        WHEN 'mobile' THEN 'Mobile'
        ELSE device_type
    END AS terminal_type,
    SUM(visit_count) AS total_visits
FROM ads_url_terminal_1d
WHERE 1 = 1
[[AND {{biz_date}}]]
GROUP BY
    CASE device_type
        WHEN 'pc' THEN 'PC'
        WHEN 'mobile' THEN 'Mobile'
        ELSE device_type
    END
ORDER BY total_visits DESC;