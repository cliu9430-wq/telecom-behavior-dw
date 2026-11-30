-- ============================================================
-- 文件名称：10_validate_dim_all.sql
-- 功能说明：DIM层联合质量验收及多维分析验证
-- 所属层级：DIM
-- 核验对象：
--   behavior.dim_date
--   behavior.dim_area
--   behavior.dim_url
-- 关联事实表：behavior.dwd_behavior_log
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- DQ01：DIM层整体规模核验
-- 预期：
--   dim_date：1826
--   dim_area：497
--   dim_url：282
-- ============================================================

SELECT
    'dim_date' AS table_name,
    COUNT(*) AS record_count,
    COUNT(DISTINCT date_id) AS distinct_key_count
FROM dim_date

UNION ALL

SELECT
    'dim_area' AS table_name,
    COUNT(*) AS record_count,
    COUNT(DISTINCT province, city) AS distinct_key_count
FROM dim_area

UNION ALL

SELECT
    'dim_url' AS table_name,
    COUNT(*) AS record_count,
    COUNT(DISTINCT url) AS distinct_key_count
FROM dim_url;


-- ============================================================
-- DQ02：多维联合关联完整性核验
-- 同时关联日期、地域及URL维度
-- 预期：35000、35000、0、0、0、0、0
-- ============================================================

WITH before_join AS (
    SELECT
        COUNT(*) AS fact_count
    FROM dwd_behavior_log
),
after_join AS (
    SELECT
        COUNT(*) AS joined_count,

        COUNT(
            CASE WHEN d.date_id IS NULL THEN 1 END
        ) AS unmatched_date_count,

        COUNT(
            CASE WHEN a.city IS NULL THEN 1 END
        ) AS unmatched_area_count,

        COUNT(
            CASE WHEN u.url IS NULL THEN 1 END
        ) AS unmatched_url_count,

        COUNT(
            CASE
                WHEN d.date_id IS NULL
                  OR a.city IS NULL
                  OR u.url IS NULL
                THEN 1
            END
        ) AS unmatched_any_count

    FROM dwd_behavior_log f

    LEFT JOIN dim_date d
        ON f.dt = d.date_id

    LEFT JOIN dim_area a
        ON f.province = a.province
       AND f.city = a.city

    LEFT JOIN dim_url u
        ON f.url = u.url
)
SELECT
    b.fact_count,
    a.joined_count,
    a.joined_count - b.fact_count AS count_diff,
    a.unmatched_date_count,
    a.unmatched_area_count,
    a.unmatched_url_count,
    a.unmatched_any_count
FROM before_join b
CROSS JOIN after_join a;


-- ============================================================
-- DQ03：按日联合关联一致性核验
-- 预期：7个日期，每日5000条，差异及未匹配数均为0
-- ============================================================

WITH before_join AS (
    SELECT
        dt,
        COUNT(*) AS fact_count
    FROM dwd_behavior_log
    GROUP BY dt
),
after_join AS (
    SELECT
        f.dt,
        COUNT(*) AS joined_count,

        COUNT(
            CASE
                WHEN d.date_id IS NULL
                  OR a.city IS NULL
                  OR u.url IS NULL
                THEN 1
            END
        ) AS unmatched_count

    FROM dwd_behavior_log f

    LEFT JOIN dim_date d
        ON f.dt = d.date_id

    LEFT JOIN dim_area a
        ON f.province = a.province
       AND f.city = a.city

    LEFT JOIN dim_url u
        ON f.url = u.url

    GROUP BY f.dt
)
SELECT
    b.dt,
    b.fact_count,
    a.joined_count,
    a.joined_count - b.fact_count AS count_diff,
    a.unmatched_count
FROM before_join b
LEFT JOIN after_join a
    ON b.dt = a.dt
ORDER BY b.dt;


-- ============================================================
-- DQ04：日期维度汇总分析验证
-- 按ISO周及工作日/周末属性汇总
-- 注意：is_weekend不代表法定工作日或节假日
-- ============================================================

SELECT
    d.week_year,
    d.week_of_year,
    d.week_start_date,
    d.is_weekend,

    COUNT(DISTINCT f.dt) AS observed_day_count,
    COUNT(*) AS visit_count,
    COUNT(DISTINCT f.device) AS active_device_count

FROM dwd_behavior_log f

JOIN dim_date d
    ON f.dt = d.date_id

GROUP BY
    d.week_year,
    d.week_of_year,
    d.week_start_date,
    d.is_weekend

ORDER BY
    d.week_year,
    d.week_of_year,
    d.is_weekend;


-- ============================================================
-- DQ05：地域维度汇总分析验证
-- 按大区汇总访问量及活跃设备数量
-- ============================================================

SELECT
    a.region,

    COUNT(DISTINCT a.province) AS province_count,
    COUNT(DISTINCT a.province, a.city) AS area_count,

    COUNT(*) AS visit_count,
    COUNT(DISTINCT f.device) AS active_device_count,

    ROUND(
        COUNT(*) * 1.0 /
        COUNT(DISTINCT a.province, a.city),
        2
    ) AS avg_visits_per_area

FROM dwd_behavior_log f

JOIN dim_area a
    ON f.province = a.province
   AND f.city = a.city

GROUP BY a.region

ORDER BY visit_count DESC;


-- ============================================================
-- DQ06：多维交叉汇总分析验证
-- 同时使用日期、地域及URL维度属性
-- 分析不同大区、周末属性下的Host访问情况
-- ============================================================

WITH multi_dim_summary AS (
    SELECT
        d.week_year,
        d.week_of_year,
        d.is_weekend,
        a.region,
        u.host,

        COUNT(*) AS visit_count,
        COUNT(DISTINCT f.device) AS active_device_count,
        COUNT(DISTINCT f.url) AS distinct_url_count

    FROM dwd_behavior_log f

    JOIN dim_date d
        ON f.dt = d.date_id

    JOIN dim_area a
        ON f.province = a.province
       AND f.city = a.city

    JOIN dim_url u
        ON f.url = u.url

    GROUP BY
        d.week_year,
        d.week_of_year,
        d.is_weekend,
        a.region,
        u.host
)

SELECT
    *,
    SUM(visit_count) OVER () AS total_visit_count
FROM multi_dim_summary
ORDER BY
    visit_count DESC,
    week_year,
    week_of_year,
    is_weekend,
    region,
    host
LIMIT 20;
