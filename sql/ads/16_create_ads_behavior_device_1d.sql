-- 1. 创建设备日访问频次分布表，每个日期、每个频次类别一条记录
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ads_behavior_device_1d (
    activity_level        STRING        COMMENT '设备日访问频次类别',
    device_count          BIGINT        COMMENT '当日该类别的活跃设备数',
    visit_count           BIGINT        COMMENT '当日该类别贡献的访问次数',
    device_ratio          DECIMAL(12,6) COMMENT '该类别设备数占当日活跃设备数的比例',
    visit_ratio           DECIMAL(12,6) COMMENT '该类别访问量占当日总访问量的比例',
    avg_visits_per_device DECIMAL(18,4) COMMENT '该类别每台活跃设备平均访问次数'
)
COMMENT '设备日访问频次分布表'
PARTITIONED BY (dt STRING COMMENT '业务日期')
STORED AS ORC
LOCATION '/behavior/ads/ads_behavior_device_1d'
TBLPROPERTIES ('orc.compress' = 'SNAPPY');