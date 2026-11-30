-- ============================================================
-- 文件名称：08_etl_dim_url.sql
-- 功能说明：从DWD事实表提取URL并解析资源属性
-- 所属层级：DIM
-- 来源表：behavior.dwd_behavior_log
-- 目标表：behavior.dim_url
-- 数据粒度：每个标准化URL一条记录
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- 1. 提取不同的标准化URL
-- 2. 解析Host及Path属性
-- 3. 全量覆盖写入URL维度表
-- ============================================================

WITH distinct_urls AS (
    SELECT DISTINCT
        url
    FROM dwd_behavior_log
)

INSERT OVERWRITE TABLE dim_url
SELECT
    url,
    parse_url(url, 'HOST') AS host,
    parse_url(url, 'PATH') AS url_path
FROM distinct_urls;