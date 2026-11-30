-- ============================================================
-- 文件名称：05_load_dim_area.sql
-- 功能说明：将地域维度原始TSV数据转换为ORC格式
-- 所属层级：DIM
-- 来源表：behavior.tmp_dim_area
-- 目标表：behavior.dim_area
-- 数据粒度：每个省份与地域名称组合一条记录
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- 地域维度全量加载
-- ============================================================

INSERT OVERWRITE TABLE dim_area
SELECT
    city,
    province,
    region
FROM tmp_dim_area;