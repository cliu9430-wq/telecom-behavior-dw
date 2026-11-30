-- ============================================================
-- 文件名称：06_validate_dim_area.sql
-- 功能说明：地域维度加载结果及关联质量核验
-- 所属层级：DIM
-- 核验对象：behavior.dim_area
-- 复合自然键：province + city
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- DQ01：数据规模及字段基数核验
-- 预期：497、497、34、5、497
-- ============================================================

SELECT
    COUNT(*) AS record_count,
    COUNT(DISTINCT city) AS city_count,
    COUNT(DISTINCT province) AS province_count,
    COUNT(DISTINCT region) AS region_count,
    COUNT(DISTINCT province, city) AS area_key_count
FROM dim_area;


-- ============================================================
-- DQ02：字段完整性及规范性核验
-- 预期：invalid_record_count = 0
-- ============================================================

SELECT
    COUNT(*) AS invalid_record_count
FROM dim_area
WHERE city IS NULL
   OR province IS NULL
   OR region IS NULL
   OR TRIM(city) = ''
   OR TRIM(province) = ''
   OR TRIM(region) = ''
   OR city RLIKE '^\\s|\\s$'
   OR province RLIKE '^\\s|\\s$'
   OR region RLIKE '^\\s|\\s$';


-- ============================================================
-- DQ03：复合自然键唯一性核验
-- 预期：无返回记录
-- ============================================================

SELECT
    province,
    city,
    COUNT(*) AS record_count
FROM dim_area
GROUP BY province, city
HAVING COUNT(*) > 1;


-- ============================================================
-- DQ04：省份与大区映射一致性核验
-- 函数依赖：province -> region
-- 预期：无返回记录
-- ============================================================

SELECT
    province,
    COUNT(DISTINCT region) AS region_count
FROM dim_area
GROUP BY province
HAVING COUNT(DISTINCT region) <> 1;


-- ============================================================
-- DQ05：来源表与目标表全字段内容一致性核验
-- 预期：全部差异指标为0
-- ============================================================

SELECT
    COUNT(
        CASE WHEN s.city IS NULL THEN 1 END
    ) AS target_only_count,

    COUNT(
        CASE WHEN t.city IS NULL THEN 1 END
    ) AS source_only_count,

    COUNT(
        CASE
            WHEN s.city IS NOT NULL
             AND t.city IS NOT NULL
             AND NOT (s.region <=> t.region)
            THEN 1
        END
    ) AS attribute_mismatch_count

FROM tmp_dim_area s
FULL OUTER JOIN dim_area t
    ON s.province = t.province
   AND s.city = t.city;


-- ============================================================
-- DQ06：事实表到维度表的关联覆盖率核验
-- 预期：497、497、0、100.00
-- ============================================================

WITH fact_areas AS (
    SELECT DISTINCT
        province,
        city
    FROM dwd_behavior_log
),
dim_areas AS (
    SELECT DISTINCT
        province,
        city
    FROM dim_area
)
SELECT
    COUNT(*) AS fact_area_count,
    COUNT(d.city) AS matched_area_count,
    COUNT(*) - COUNT(d.city) AS unmatched_area_count,
    ROUND(
        COUNT(d.city) * 100.0 / COUNT(*),
        2
    ) AS coverage_pct
FROM fact_areas f
LEFT JOIN dim_areas d
    ON f.province = d.province
   AND f.city = d.city;


-- ============================================================
-- DQ07：维度表到事实表的反向覆盖率核验
-- 预期：497、497、0、100.00
-- 未被事实使用的维度记录不一定属于质量异常
-- ============================================================

WITH fact_areas AS (
    SELECT DISTINCT
        province,
        city
    FROM dwd_behavior_log
),
dim_areas AS (
    SELECT DISTINCT
        province,
        city
    FROM dim_area
)
SELECT
    COUNT(*) AS dim_area_count,
    COUNT(f.city) AS used_area_count,
    COUNT(*) - COUNT(f.city) AS unused_area_count,
    ROUND(
        COUNT(f.city) * 100.0 / COUNT(*),
        2
    ) AS usage_pct
FROM dim_areas d
LEFT JOIN fact_areas f
    ON d.province = f.province
   AND d.city = f.city;


-- ============================================================
-- DQ08：关联前后事实记录数量一致性核验
-- 预期：35000、35000、0、0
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
            CASE WHEN d.city IS NULL THEN 1 END
        ) AS unmatched_count
    FROM dwd_behavior_log f
    LEFT JOIN dim_area d
        ON f.province = d.province
       AND f.city = d.city
)
SELECT
    b.fact_count,
    a.joined_count,
    a.joined_count - b.fact_count AS count_diff,
    a.unmatched_count
FROM before_join b
CROSS JOIN after_join a;
