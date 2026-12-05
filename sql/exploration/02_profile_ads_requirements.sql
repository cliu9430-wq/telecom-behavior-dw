-- 1.1 Descriptive statistics of daily device visit frequency
SELECT
    COUNT(*) AS device_day_count,
    SUM(visit_count) AS total_visits,
    MIN(visit_count) AS min_visits,
    MAX(visit_count) AS max_visits,
    ROUND(AVG(visit_count), 4) AS avg_visits,
    PERCENTILE_APPROX(visit_count, 0.50) AS p50_visits,
    PERCENTILE_APPROX(visit_count, 0.90) AS p90_visits,
    PERCENTILE_APPROX(visit_count, 0.95) AS p95_visits,
    PERCENTILE_APPROX(visit_count, 0.99) AS p99_visits
FROM behavior.dws_behavior_device_1d
WHERE dt BETWEEN '2026-11-02' AND '2026-11-08';


-- 1.2 Distribution of daily device visit frequency
WITH frequency_distribution AS (
    SELECT
        visit_count AS daily_visit_frequency,
        COUNT(*) AS device_day_count,
        SUM(visit_count) AS total_visits
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY visit_count
)
SELECT
    daily_visit_frequency,
    device_day_count,
    total_visits,
    ROUND(
        device_day_count * 100.0
        / SUM(device_day_count) OVER (),
        4
    ) AS device_day_pct,
    ROUND(
        total_visits * 100.0
        / SUM(total_visits) OVER (),
        4
    ) AS visit_pct
FROM frequency_distribution
ORDER BY daily_visit_frequency;


-- 1.3 Daily device activity classification profiling
WITH classified AS (
    SELECT
        dt,
        visit_count,
        CASE
            WHEN visit_count = 1 THEN 'single'
            WHEN visit_count = 2 THEN 'double'
            WHEN visit_count >= 3 THEN 'multiple'
            ELSE 'invalid'
        END AS activity_level
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
)
SELECT
    dt,
    activity_level,
    COUNT(*) AS device_count,
    SUM(visit_count) AS visit_count,
    ROUND(AVG(visit_count), 4) AS avg_visits_per_device
FROM classified
GROUP BY dt, activity_level
ORDER BY dt, activity_level;


-- 2.1 City-level aggregation profiling
SELECT
    dt,
    COUNT(*) AS row_count,
    SUM(visit_count) AS total_visits
FROM (
    SELECT
        dt,
        province,
        city,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt, province, city
) t
GROUP BY dt
ORDER BY dt;


-- 2.2 URL and network-level aggregation profiling
SELECT
    dt,
    COUNT(*) AS row_count,
    SUM(visit_count) AS total_visits
FROM (
    SELECT
        dt,
        url,
        type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt, url, type
) t
GROUP BY dt
ORDER BY dt;


-- 2.3 URL and terminal-level aggregation profiling
SELECT
    dt,
    COUNT(*) AS row_count,
    SUM(visit_count) AS total_visits
FROM (
    SELECT
        dt,
        url,
        device_type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt, url, device_type
) t
GROUP BY dt
ORDER BY dt;


-- 3. Dimension metadata verification

-- 3.1 Date dimension schema
DESC behavior.dim_date;

-- 3.2 Area dimension schema
DESC behavior.dim_area;

-- 3.3 URL dimension schema
DESC behavior.dim_url;