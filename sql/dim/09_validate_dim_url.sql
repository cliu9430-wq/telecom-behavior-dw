-- ============================================================
-- 文件名称：09_validate_dim_url.sql
-- 功能说明：URL维度加载结果及关联质量核验
-- 所属层级：DIM
-- 核验对象：behavior.dim_url
-- 自然键：url
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- DQ01：数据规模及字段基数核验
-- 预期：282、282、227、87
-- ============================================================

SELECT
    COUNT(*) AS record_count,
    COUNT(DISTINCT url) AS url_count,
    COUNT(DISTINCT host) AS host_count,
    COUNT(DISTINCT url_path) AS path_count
FROM dim_url;


-- ============================================================
-- DQ02：字段完整性核验
-- 预期：invalid_record_count = 0
-- ============================================================

SELECT
    COUNT(*) AS invalid_record_count
FROM dim_url
WHERE url IS NULL
   OR TRIM(url) = ''
   OR host IS NULL
   OR TRIM(host) = ''
   OR url_path IS NULL
   OR TRIM(url_path) = '';


-- ============================================================
-- DQ03：自然键唯一性核验
-- 预期：无返回记录
-- ============================================================

SELECT
    url,
    COUNT(*) AS record_count
FROM dim_url
GROUP BY url
HAVING COUNT(*) > 1;


-- ============================================================
-- DQ04：URL标准化规则一致性核验
-- 预期：两个异常指标均为0
-- ============================================================

SELECT
    COUNT(
        CASE WHEN url LIKE 'https://%' THEN 1 END
    ) AS https_residual_count,

    COUNT(
        CASE WHEN INSTR(url, '?') > 0 THEN 1 END
    ) AS query_residual_count
FROM dim_url;


-- ============================================================
-- DQ05：派生属性一致性核验
-- 预期：两个属性差异指标均为0
-- ============================================================

SELECT
    COUNT(
        CASE
            WHEN NOT (
                host <=> parse_url(url, 'HOST')
            )
            THEN 1
        END
    ) AS host_mismatch_count,

    COUNT(
        CASE
            WHEN NOT (
                url_path <=> parse_url(url, 'PATH')
            )
            THEN 1
        END
    ) AS path_mismatch_count
FROM dim_url;


-- ============================================================
-- DQ06：事实表到维度表的关联覆盖率核验
-- 预期：282、282、0、100.00
-- ============================================================

WITH fact_urls AS (
    SELECT DISTINCT url
    FROM dwd_behavior_log
),
dim_urls AS (
    SELECT DISTINCT url
    FROM dim_url
)
SELECT
    COUNT(*) AS fact_url_count,
    COUNT(d.url) AS matched_url_count,
    COUNT(*) - COUNT(d.url) AS unmatched_url_count,
    ROUND(
        COUNT(d.url) * 100.0 / COUNT(*),
        2
    ) AS coverage_pct
FROM fact_urls f
LEFT JOIN dim_urls d
    ON f.url = d.url;


-- ============================================================
-- DQ07：维度表到事实表的反向覆盖率核验
-- 预期：282、282、0、100.00
-- ============================================================

WITH fact_urls AS (
    SELECT DISTINCT url
    FROM dwd_behavior_log
),
dim_urls AS (
    SELECT DISTINCT url
    FROM dim_url
)
SELECT
    COUNT(*) AS dim_url_count,
    COUNT(f.url) AS used_url_count,
    COUNT(*) - COUNT(f.url) AS unused_url_count,
    ROUND(
        COUNT(f.url) * 100.0 / COUNT(*),
        2
    ) AS usage_pct
FROM dim_urls d
LEFT JOIN fact_urls f
    ON d.url = f.url;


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
            CASE WHEN d.url IS NULL THEN 1 END
        ) AS unmatched_count
    FROM dwd_behavior_log f
    LEFT JOIN dim_url d
        ON f.url = d.url
)
SELECT
    b.fact_count,
    a.joined_count,
    a.joined_count - b.fact_count AS count_diff,
    a.unmatched_count
FROM before_join b
CROSS JOIN after_join a;
