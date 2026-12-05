CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_behavior_overview_1d (
    visit_count           BIGINT        COMMENT '当日访问次数',
    active_device_count   BIGINT        COMMENT '当日去重活跃设备数',
    distinct_url_count    BIGINT        COMMENT '当日去重URL数',
    distinct_ip_count     BIGINT        COMMENT '当日去重客户端IP数',
    visit_4g_count        BIGINT        COMMENT '当日4G访问次数',
    visit_5g_count        BIGINT        COMMENT '当日5G访问次数',
    visit_wifi_count      BIGINT        COMMENT '当日WIFI访问次数',
    visit_pc_count        BIGINT        COMMENT '当日PC访问次数',
    visit_mobile_count    BIGINT        COMMENT '当日移动端访问次数',
    avg_visits_per_device DECIMAL(18,4) COMMENT '当日每台活跃设备平均访问次数',
    visit_4g_ratio        DECIMAL(12,6) COMMENT '当日4G访问占比',
    visit_5g_ratio        DECIMAL(12,6) COMMENT '当日5G访问占比',
    visit_wifi_ratio      DECIMAL(12,6) COMMENT '当日WIFI访问占比',
    visit_pc_ratio        DECIMAL(12,6) COMMENT '当日PC访问占比',
    visit_mobile_ratio    DECIMAL(12,6) COMMENT '当日移动端访问占比'
)
COMMENT '整体访问概况日指标表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_behavior_overview_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');