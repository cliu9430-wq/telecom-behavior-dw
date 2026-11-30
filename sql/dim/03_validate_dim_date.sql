
-- ============================================================
-- 文件名称：03_validate_dim_date.sql
-- 功能说明：日期维度加载结果及关联质量核验
-- 所属层级：DIM
-- 核验对象：behavior.dim_date
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- DQ01：记录数量及日期范围核验
-- 预期：1826条，2026-01-01至2030-12-31
-- ============================================================

SELECT
    COUNT(*) AS record_count,
    COUNT(DISTINCT date_id) AS distinct_date_count,
    MIN(date_id) AS min_date,
    MAX(date_id) AS max_date
FROM dim_date;


-- ============================================================
-- DQ02：字段完整性核验
-- 预期：invalid_record_count = 0
-- ============================================================

SELECT
    COUNT(*) AS invalid_record_count
FROM dim_date
WHERE date_id IS NULL
   OR TRIM(date_id) = ''
   OR `year` IS NULL
   OR `quarter` IS NULL
   OR `month` IS NULL
   OR `day` IS NULL
   OR day_of_year IS NULL
   OR week_year IS NULL
   OR week_of_year IS NULL
   OR day_of_week IS NULL
   OR week_start_date IS NULL
   OR TRIM(week_start_date) = ''
   OR is_weekend IS NULL;


-- ============================================================
-- DQ03：自然键唯一性核验
-- 预期：无返回记录
-- ============================================================

SELECT
    date_id,
    COUNT(*) AS record_count
FROM dim_date
GROUP BY date_id
HAVING COUNT(*) > 1;


-- ============================================================
-- DQ04：来源表与目标表全字段内容一致性核验
-- 预期：全部差异指标为0
-- ============================================================

SELECT
    COUNT(
        CASE WHEN s.date_id IS NULL THEN 1 END
    ) AS target_only_count,

    COUNT(
        CASE WHEN t.date_id IS NULL THEN 1 END
    ) AS source_only_count,

    COUNT(
        CASE
            WHEN s.date_id IS NOT NULL
             AND t.date_id IS NOT NULL
             AND NOT (
                    s.`year`          <=> t.`year`
                AND s.`quarter`       <=> t.`quarter`
                AND s.`month`         <=> t.`month`
                AND s.`day`           <=> t.`day`
                AND s.day_of_year     <=> t.day_of_year
                AND s.week_year       <=> t.week_year
                AND s.week_of_year    <=> t.week_of_year
                AND s.day_of_week     <=> t.day_of_week
                AND s.week_start_date <=> t.week_start_date
                AND s.is_weekend      <=> t.is_weekend
             )
            THEN 1
        END
    ) AS attribute_mismatch_count

FROM tmp_dim_date s
FULL OUTER JOIN dim_date t
    ON s.date_id = t.date_id;


-- ============================================================
-- DQ05：DWD日期维度关联覆盖率核验
-- 预期：7个事实日期全部匹配，覆盖率100%
-- ============================================================

WITH fact_dates AS (
    SELECT DISTINCT dt
    FROM dwd_behavior_log
),
dim_dates AS (
    SELECT DISTINCT date_id
    FROM dim_date
)
SELECT
    COUNT(*) AS fact_date_count,
    COUNT(d.date_id) AS matched_date_count,
    COUNT(*) - COUNT(d.date_id) AS unmatched_date_count,
    ROUND(
        COUNT(d.date_id) * 100.0 / COUNT(*),
        2
    ) AS coverage_pct
FROM fact_dates f
LEFT JOIN dim_dates d
    ON f.dt = d.date_id;


-- ============================================================
-- DQ06：关联前后事实记录数量一致性核验
-- 预期：关联前后均为35000条，无未匹配记录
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
        ) AS unmatched_count
    FROM dwd_behavior_log f
    LEFT JOIN dim_date d
        ON f.dt = d.date_id
)
SELECT
    b.fact_count,
    a.joined_count,
    a.joined_count - b.fact_count AS count_diff,
    a.unmatched_count
FROM before_join b
CROSS JOIN after_join a;
