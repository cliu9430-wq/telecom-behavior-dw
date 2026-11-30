-- ============================================================
-- 文件名称：04_create_dim_area.sql
-- 功能说明：创建地域维度中间文本表及正式维度表
-- 所属层级：DIM
-- 数据粒度：每个省份与地域名称组合一条记录
-- 复合自然键：province + city
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;


-- ============================================================
-- 1. 创建地域维度中间文本表
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS tmp_dim_area (
    city     STRING COMMENT '地域名称',
    province STRING COMMENT '所属省级行政区域',
    region   STRING COMMENT '所属大区'
)
COMMENT '地域维度中间文本表'
ROW FORMAT DELIMITED
FIELDS TERMINATED BY '\t'
STORED AS TEXTFILE
LOCATION '/behavior/origin/dim/area/';


-- ============================================================
-- 2. 创建正式地域维度表
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS dim_area (
    city     STRING COMMENT '地域名称',
    province STRING COMMENT '所属省级行政区域',
    region   STRING COMMENT '所属大区'
)
COMMENT '地域维度表，每个省份与地域名称组合一条记录'
STORED AS ORC
LOCATION '/behavior/dim/dim_area/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);