-- ============================================================
-- 表名称：dws_behavior_url_network_device_1d
-- 所属层级：DWS公共汇总层
-- 业务主题：网络资源访问行为
-- 数据粒度：业务日期 + URL + 网络类型 + 终端类型
-- 数据来源：behavior.dwd_behavior_log
-- 存储格式：ORC + SNAPPY
-- 分区字段：dt
-- ============================================================

USE behavior;

CREATE EXTERNAL TABLE IF NOT EXISTS dws_behavior_url_network_device_1d (
    url                  STRING COMMENT '标准化URL',
    type                 STRING COMMENT '网络类型',
    device_type          STRING COMMENT '终端类型',
    visit_count          BIGINT COMMENT '访问记录总数',
    active_device_count  BIGINT COMMENT '活跃设备数',
    distinct_ip_count    BIGINT COMMENT '不同客户端IP数量'
)
COMMENT 'URL网络终端访问行为日级汇总表'
PARTITIONED BY (
    dt STRING COMMENT '业务日期，yyyy-MM-dd'
)
STORED AS ORC
LOCATION '/behavior/dws/dws_behavior_url_network_device_1d/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);