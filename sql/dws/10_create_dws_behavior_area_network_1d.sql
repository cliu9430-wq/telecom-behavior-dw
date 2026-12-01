-- ============================================================
-- 表名称：dws_behavior_area_network_1d
-- 所属层级：DWS公共汇总层
-- 业务主题：地域网络访问行为
-- 数据粒度：业务日期 + 省份 + 城市 + 网络类型
-- 数据来源：behavior.dwd_behavior_log
-- 存储格式：ORC + SNAPPY
-- 分区字段：dt
-- ============================================================

USE behavior;

CREATE EXTERNAL TABLE IF NOT EXISTS dws_behavior_area_network_1d (
    province             STRING COMMENT '省份',
    city                 STRING COMMENT '城市',
    type                 STRING COMMENT '网络类型',
    visit_count          BIGINT COMMENT '访问记录总数',
    active_device_count  BIGINT COMMENT '活跃设备数',
    distinct_url_count   BIGINT COMMENT '不同标准化URL数量',
    distinct_ip_count    BIGINT COMMENT '不同客户端IP数量',
    visit_pc_count       BIGINT COMMENT 'PC端访问量',
    visit_mobile_count   BIGINT COMMENT '移动端访问量'
)
COMMENT '地域网络访问行为日级汇总表'
PARTITIONED BY (
    dt STRING COMMENT '业务日期，yyyy-MM-dd'
)
STORED AS ORC
LOCATION '/behavior/dws/dws_behavior_area_network_1d/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);