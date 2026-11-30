-- ============================================================
-- 文件名称：01_create_dim_date.sql
-- 功能说明：创建日期维度中间文本表及正式维度表
-- 所属层级：DIM
-- 数据粒度：每个自然日一条记录
-- 自然键：date_id
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;

-- ============================================================
-- 1. 创建日期维度中间文本表
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS tmp_dim_date (
    date_id         STRING  COMMENT '日期，自然键，yyyy-MM-dd',
    `year`          INT     COMMENT '自然年',
    `quarter`       INT     COMMENT '自然季度，1-4',
    `month`         INT     COMMENT '月份，1-12',
    `day`           INT     COMMENT '月内日期',
    day_of_year     INT     COMMENT '年内日期序号',
    week_year       INT     COMMENT 'ISO周所属年份',
    week_of_year    INT     COMMENT 'ISO周序号，1-53',
    day_of_week     INT     COMMENT '星期，周一为1，周日为7',
    week_start_date STRING  COMMENT '所属周的周一起始日期',
    is_weekend      TINYINT COMMENT '是否为周末，0否，1是'
)
COMMENT '日期维度中间文本表'
ROW FORMAT DELIMITED
FIELDS TERMINATED BY '\t'
STORED AS TEXTFILE
LOCATION '/behavior/origin/dim/date/';


-- ============================================================
-- 2. 创建正式日期维度表
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS dim_date (
    date_id         STRING  COMMENT '日期，自然键，yyyy-MM-dd',
    `year`          INT     COMMENT '自然年',
    `quarter`       INT     COMMENT '自然季度，1-4',
    `month`         INT     COMMENT '月份，1-12',
    `day`           INT     COMMENT '月内日期',
    day_of_year     INT     COMMENT '年内日期序号',
    week_year       INT     COMMENT 'ISO周所属年份',
    week_of_year    INT     COMMENT 'ISO周序号，1-53',
    day_of_week     INT     COMMENT '星期，周一为1，周日为7',
    week_start_date STRING  COMMENT '所属周的周一起始日期',
    is_weekend      TINYINT COMMENT '是否为周末，0否，1是'
)
COMMENT '日期维度表，每个自然日一条记录'
STORED AS ORC
LOCATION '/behavior/dim/dim_date/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);

