-- 1. 汇总指定日期范围内各网络类型的访问次数
WITH network_summary AS (
    SELECT
        SUM(visit_4g_count) AS visits_4g,
        SUM(visit_5g_count) AS visits_5g,
        SUM(visit_wifi_count) AS visits_wifi
    FROM ads_behavior_overview_1d
    WHERE 1 = 1
    [[AND {{biz_date}}]]
)

-- 2. 将网络类型指标由宽表转换为长表
SELECT
    '4G' AS network_type,
    visits_4g AS total_visits
FROM network_summary

UNION ALL

SELECT
    '5G' AS network_type,
    visits_5g AS total_visits
FROM network_summary

UNION ALL

SELECT
    'WIFI' AS network_type,
    visits_wifi AS total_visits
FROM network_summary;