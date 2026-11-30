-- ============================================================
-- 文件名称：07_create_dim_url.sql
-- 功能说明：创建URL资源维度表
-- 所属层级：DIM
-- 数据粒度：每个标准化URL一条记录
-- 自然键：url
-- 数据来源：behavior.dwd_behavior_log
-- 更新策略：全量覆盖
-- ============================================================

USE behavior;

-- ============================================================
-- 创建URL资源维度表
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS dim_url (
    url      STRING COMMENT '标准化URL，自然键',
    host     STRING COMMENT 'URL主机名',
    url_path STRING COMMENT 'URL资源路径'
)
COMMENT 'URL资源维度表，每个标准化URL一条记录'
STORED AS ORC
LOCATION '/behavior/dim/dim_url/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);
