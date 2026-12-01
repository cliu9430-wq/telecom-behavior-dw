-- ============================================================
-- 表名：dws_behavior_overview_1d
-- 所属层级：DWS
-- 业务主题：整体访问概况
-- 数据粒度：一个业务日期一条记录
-- 数据来源：behavior.dwd_behavior_log
-- 存储格式：ORC + Snappy
-- 分区字段：dt
-- ============================================================

USE behavior;

CREATE EXTERNAL TABLE IF NOT EXISTS dws_behavior_overview_1d (
    visit_count          BIGINT COMMENT '访问记录总数',
    active_device_count  BIGINT COMMENT '活跃设备数，按设备ID去重',
    distinct_url_count   BIGINT COMMENT '不同标准化URL数量',
    distinct_ip_count    BIGINT COMMENT '不同客户端IP数量',
    visit_4g_count       BIGINT COMMENT '4G网络访问量',
    visit_5g_count       BIGINT COMMENT '5G网络访问量',
    visit_wifi_count     BIGINT COMMENT 'WIFI网络访问量',
    visit_pc_count       BIGINT COMMENT 'PC端访问量',
    visit_mobile_count   BIGINT COMMENT '移动端访问量'
)
COMMENT '用户行为整体访问概况日级汇总表'
PARTITIONED BY (
    dt STRING COMMENT '业务日期，yyyy-MM-dd'
)
STORED AS ORC
LOCATION '/behavior/dws/dws_behavior_overview_1d/'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);