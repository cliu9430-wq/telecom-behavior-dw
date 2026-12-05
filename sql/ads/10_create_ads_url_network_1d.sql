-- 1. 创建URL网络类型分布表
--    每个业务日期、URL和网络类型组合对应一条记录
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_url_network_1d (
    url               STRING        COMMENT '标准化URL',
    host              STRING        COMMENT 'URL主机名',
    type              STRING        COMMENT '网络类型，取值为4G、5G或WIFI',
    `year`            INT           COMMENT '自然年',
    `month`           INT           COMMENT '自然月',
    `quarter`         INT           COMMENT '自然季度',
    visit_count       BIGINT        COMMENT '当日URL在当前网络类型下的访问次数',
    url_network_ratio DECIMAL(12,6) COMMENT '当前网络访问次数占该URL当日总访问次数的比例'
)
COMMENT 'URL网络类型分布日指标表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_url_network_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');