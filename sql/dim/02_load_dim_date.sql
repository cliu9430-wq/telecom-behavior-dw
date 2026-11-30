-- ============================================================
-- 文件名称：02_load_dim_date.sql
-- 功能说明：将日期维度原始TSV数据转换为ORC格式
-- 所属层级：DIM
-- 来源表：behavior.tmp_dim_date
-- 目标表：behavior.dim_date
-- 数据粒度：每个自然日一条记录
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- ============================================================
-- 日期维度全量加载
-- ============================================================

INSERT OVERWRITE TABLE dim_date
SELECT
    date_id,
    `year`,
    `quarter`,
    `month`,
    `day`,
    day_of_year,
    week_year,
    week_of_year,
    day_of_week,
    week_start_date,
    is_weekend
FROM tmp_dim_date;