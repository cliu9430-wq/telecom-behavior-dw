-- ============================================================
-- 表名称：dws_behavior_device_1d
-- 所属层级：DWS公共汇总层
-- 业务主题：设备活跃行为
-- 数据粒度：业务日期 + 设备ID
-- 数据来源：behavior.dwd_behavior_log
-- 存储格式：ORC + SNAPPY
-- 分区字段：dt
-- ============================================================

USE behavior;

CREATE EXTERNAL TABLE IF NOT EXISTS dws_behavior_device_1d (
    device               STRING COMMENT '设备ID',
    visit_count          BIGINT COMMENT '访问记录总数',
    distinct_url_count   BIGINT COMMENT '不同标准化URL数量',
    distinct_ip_count    BIGINT COMMENT '不同客户端IP数量',
    visit_4g_count       BIGINT COMMENT '4G网络访问量',
    visit_5g_count       BIGINT COMMENT '5G网络访问量',
    visit_wifi_count     BIGINT COMMENT 'WIFI网络访问量',
    visit_pc_count       BIGINT COMMENT 'PC端访问量',
    visit_mobile_count   BIGINT COMMENT '移动端访问量',
    first_visit_ts       BIGINT COMMENT '首次观测访问时间戳，毫秒级',
    last_visit_ts        BIGINT COMMENT '末次观测访问时间戳，毫秒级'
)
COMMENT '设备活跃行为日级汇总表'
PARTITIONED BY (
    dt STRING COMMENT '业务日期，yyyy-MM-dd'
)
STORED AS ORC
LOCATION '/behavior/dws/dws_behavior_device_1d/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);