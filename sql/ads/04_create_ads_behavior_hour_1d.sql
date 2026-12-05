-- 1. 创建小时访问趋势表，每个业务日期、每个观测小时一条记录
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_behavior_hour_1d (
    event_hour            INT           COMMENT '访问小时，取值0至23',
    visit_count           BIGINT        COMMENT '小时访问次数',
    active_device_count   BIGINT        COMMENT '小时去重活跃设备数',
    avg_visits_per_device DECIMAL(18,4) COMMENT '小时内每台活跃设备平均访问次数',
    daily_visit_ratio     DECIMAL(12,6) COMMENT '小时访问次数占当日总访问次数的比例'
)
COMMENT '小时访问趋势日指标表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_behavior_hour_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');