-- ============================================================
-- 表名称：dws_behavior_hour_1d
-- 所属层级：DWS
-- 业务主题：访问时间趋势分析
-- 数据粒度：业务日期 + 访问小时
-- 数据来源：behavior.dwd_behavior_log
-- 存储格式：ORC + SNAPPY
-- 分区字段：dt
-- ============================================================

USE behavior;

CREATE EXTERNAL TABLE IF NOT EXISTS dws_behavior_hour_1d (
    event_hour           TINYINT COMMENT '访问小时，取值0-23',
    visit_count          BIGINT COMMENT '访问记录总数',
    active_device_count  BIGINT COMMENT '小时内活跃设备数，按设备ID去重',
    distinct_url_count   BIGINT COMMENT '小时内不同标准化URL数量',
    distinct_ip_count    BIGINT COMMENT '小时内不同客户端IP数量',
    visit_4g_count       BIGINT COMMENT '4G网络访问量',
    visit_5g_count       BIGINT COMMENT '5G网络访问量',
    visit_wifi_count     BIGINT COMMENT 'WIFI网络访问量',
    visit_pc_count       BIGINT COMMENT 'PC端访问量',
    visit_mobile_count   BIGINT COMMENT '移动端访问量'
)
COMMENT '用户行为小时级访问趋势汇总表'
PARTITIONED BY (
    dt STRING COMMENT '业务日期，yyyy-MM-dd'
)
STORED AS ORC
LOCATION '/behavior/dws/dws_behavior_hour_1d/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);