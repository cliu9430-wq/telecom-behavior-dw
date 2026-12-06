USE behavior_serving;

-- ============================================================
-- V01：核验各表记录总数及日期覆盖范围
-- ============================================================

WITH table_summary AS (
    SELECT
        'ads_behavior_overview_1d' AS table_name,
        COUNT(*) AS row_count,
        COUNT(DISTINCT dt) AS date_count,
        MIN(dt) AS min_date,
        MAX(dt) AS max_date,
        7 AS expected_rows
    FROM ads_behavior_overview_1d

    UNION ALL

    SELECT
        'ads_behavior_hour_1d',
        COUNT(*),
        COUNT(DISTINCT dt),
        MIN(dt),
        MAX(dt),
        112
    FROM ads_behavior_hour_1d

    UNION ALL

    SELECT
        'ads_behavior_city_1d',
        COUNT(*),
        COUNT(DISTINCT dt),
        MIN(dt),
        MAX(dt),
        3479
    FROM ads_behavior_city_1d

    UNION ALL

    SELECT
        'ads_url_network_1d',
        COUNT(*),
        COUNT(DISTINCT dt),
        MIN(dt),
        MAX(dt),
        5793
    FROM ads_url_network_1d

    UNION ALL

    SELECT
        'ads_url_terminal_1d',
        COUNT(*),
        COUNT(DISTINCT dt),
        MIN(dt),
        MAX(dt),
        3933
    FROM ads_url_terminal_1d

    UNION ALL

    SELECT
        'ads_behavior_device_1d',
        COUNT(*),
        COUNT(DISTINCT dt),
        MIN(dt),
        MAX(dt),
        21
    FROM ads_behavior_device_1d
)

SELECT
    table_name,
    row_count,
    expected_rows,
    date_count,
    min_date,
    max_date,
    CASE
        WHEN row_count = expected_rows
         AND date_count = 7
         AND min_date = '2026-11-02'
         AND max_date = '2026-11-08'
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM table_summary
ORDER BY table_name;


-- ============================================================
-- V02：核验各表每日记录数
-- ============================================================

WITH daily_counts AS (
    SELECT
        dt,
        'overview' AS table_type,
        COUNT(*) AS row_count
    FROM ads_behavior_overview_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'hour', COUNT(*)
    FROM ads_behavior_hour_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'city', COUNT(*)
    FROM ads_behavior_city_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_network', COUNT(*)
    FROM ads_url_network_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_terminal', COUNT(*)
    FROM ads_url_terminal_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'device', COUNT(*)
    FROM ads_behavior_device_1d
    GROUP BY dt
)

SELECT
    dt,
    SUM(CASE WHEN table_type = 'overview'
             THEN row_count ELSE 0 END) AS overview_rows,
    SUM(CASE WHEN table_type = 'hour'
             THEN row_count ELSE 0 END) AS hour_rows,
    SUM(CASE WHEN table_type = 'city'
             THEN row_count ELSE 0 END) AS city_rows,
    SUM(CASE WHEN table_type = 'url_network'
             THEN row_count ELSE 0 END) AS url_network_rows,
    SUM(CASE WHEN table_type = 'url_terminal'
             THEN row_count ELSE 0 END) AS url_terminal_rows,
    SUM(CASE WHEN table_type = 'device'
             THEN row_count ELSE 0 END) AS device_rows,
    SUM(row_count) AS total_rows
FROM daily_counts
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V03：核验六张服务表每日访问总量一致性
-- 执行前置条件：V01已确认六张表的业务日期覆盖且全部为PASS。
-- ============================================================

WITH daily_visits AS (
    SELECT
        dt,
        'overview' AS table_type,
        SUM(visit_count) AS total_visits
    FROM ads_behavior_overview_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'hour', SUM(visit_count)
    FROM ads_behavior_hour_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'city', SUM(visit_count)
    FROM ads_behavior_city_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_network', SUM(visit_count)
    FROM ads_url_network_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_terminal', SUM(visit_count)
    FROM ads_url_terminal_1d
    GROUP BY dt

    UNION ALL

    SELECT dt, 'device', SUM(visit_count)
    FROM ads_behavior_device_1d
    GROUP BY dt
),

daily_summary AS (
    SELECT
        dt,
        SUM(CASE WHEN table_type = 'overview'
                 THEN total_visits ELSE 0 END) AS overview_visits,
        SUM(CASE WHEN table_type = 'hour'
                 THEN total_visits ELSE 0 END) AS hour_visits,
        SUM(CASE WHEN table_type = 'city'
                 THEN total_visits ELSE 0 END) AS city_visits,
        SUM(CASE WHEN table_type = 'url_network'
                 THEN total_visits ELSE 0 END) AS url_network_visits,
        SUM(CASE WHEN table_type = 'url_terminal'
                 THEN total_visits ELSE 0 END) AS url_terminal_visits,
        SUM(CASE WHEN table_type = 'device'
                 THEN total_visits ELSE 0 END) AS device_visits
    FROM daily_visits
    GROUP BY dt
)

SELECT
    *,
    CASE
        WHEN overview_visits = 5000
         AND hour_visits = overview_visits
         AND city_visits = overview_visits
         AND url_network_visits = overview_visits
         AND url_terminal_visits = overview_visits
         AND device_visits = overview_visits
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM daily_summary
ORDER BY dt;


