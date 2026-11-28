-- ============================================================
-- DWD层：用户访问行为明细表建设
-- 数据来源：behavior.ods_behavior_log
-- 数据粒度：每条记录对应一次用户访问行为
-- 存储格式：ORC + Snappy
-- 分区方式：按日期分区
-- ============================================================


-- 1. 初始化当前会话
USE behavior;
SELECT CURRENT_DATABASE();


-- 2. 创建DWD用户访问行为明细表
CREATE EXTERNAL TABLE IF NOT EXISTS behavior.dwd_behavior_log
(
    client_ip   STRING COMMENT '客户端IP',
    device_type STRING COMMENT '设备类型',
    type        STRING COMMENT '网络接入类型',
    device      STRING COMMENT '设备ID',
    url         STRING COMMENT '标准化访问URL',
    city        STRING COMMENT '模拟城市属性',
    province    STRING COMMENT '模拟省份属性',
    ts          BIGINT COMMENT '毫秒级事件时间戳'
)
COMMENT '用户访问行为明细表'
PARTITIONED BY (
    dt STRING COMMENT '数据日期分区'
)
STORED AS ORC
LOCATION '/behavior/dwd/dwd_behavior_log'
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY'
);

-- 3. 检查DWD表是否创建成功
SHOW TABLES LIKE 'dwd_behavior_log';

-- 4. 检查表字段及分区结构
DESCRIBE behavior.dwd_behavior_log;

-- 5. 检查表的详细元数据信息
DESCRIBE FORMATTED behavior.dwd_behavior_log;

-- 6. 检查当前分区状态
SHOW PARTITIONS behavior.dwd_behavior_log;