-- 1. 创建URL终端类型分布表
--    每个业务日期、URL和终端类型组合对应一条记录
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_url_terminal_1d (
    url                STRING        COMMENT '标准化URL',
    host               STRING        COMMENT 'URL主机名',
    device_type        STRING        COMMENT '终端类型，取值为pc或mobile',
    visit_count        BIGINT        COMMENT '当日URL在当前终端类型下的访问次数',
    url_terminal_ratio DECIMAL(12,6) COMMENT '当前终端访问次数占该URL当日总访问次数的比例'
)
COMMENT 'URL终端类型分布日指标表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_url_terminal_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');