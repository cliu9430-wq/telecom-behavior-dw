-- 1. 创建城市访问分布表，每个业务日期、每个省份与城市组合一条记录
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_behavior_city_1d (
    province         STRING        COMMENT '所属省级行政区域',
    city             STRING        COMMENT '地域名称',
    region           STRING        COMMENT '所属大区',
    visit_count      BIGINT        COMMENT '当日城市访问次数',
    visit_4g_count   BIGINT        COMMENT '当日城市4G访问次数',
    visit_5g_count   BIGINT        COMMENT '当日城市5G访问次数',
    visit_wifi_count BIGINT        COMMENT '当日城市WIFI访问次数',
    daily_visit_ratio DECIMAL(12,6) COMMENT '城市访问次数占当日总访问次数的比例'
)
COMMENT '城市访问分布日指标表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_behavior_city_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');