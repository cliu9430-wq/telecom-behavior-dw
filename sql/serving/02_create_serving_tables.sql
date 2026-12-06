-- ============================================================
-- 电信用户行为分析数仓项目
-- MySQL服务层业务表建设
-- 数据库：behavior_serving
-- ============================================================

USE behavior_serving;

-- ============================================================
-- 1. 每日行为总览表
-- 业务粒度：每日一条记录
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_behavior_overview_1d (
    visit_count            BIGINT NOT NULL COMMENT '访问次数',
    active_device_count    BIGINT NOT NULL COMMENT '活跃设备数',
    distinct_url_count     BIGINT NOT NULL COMMENT '独立URL数',
    distinct_ip_count      BIGINT NOT NULL COMMENT '独立IP数',
    visit_4g_count         BIGINT NOT NULL COMMENT '4G访问次数',
    visit_5g_count         BIGINT NOT NULL COMMENT '5G访问次数',
    visit_wifi_count       BIGINT NOT NULL COMMENT 'WIFI访问次数',
    visit_pc_count         BIGINT NOT NULL COMMENT 'PC端访问次数',
    visit_mobile_count     BIGINT NOT NULL COMMENT '移动端访问次数',
    avg_visits_per_device  DECIMAL(18,4) COMMENT '设备平均访问次数',
    visit_4g_ratio         DECIMAL(12,6) COMMENT '4G访问占比',
    visit_5g_ratio         DECIMAL(12,6) COMMENT '5G访问占比',
    visit_wifi_ratio       DECIMAL(12,6) COMMENT 'WIFI访问占比',
    visit_pc_ratio         DECIMAL(12,6) COMMENT 'PC端访问占比',
    visit_mobile_ratio     DECIMAL(12,6) COMMENT '移动端访问占比',
    dt                     DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日行为总览服务表';


-- ============================================================
-- 2. 每日小时行为分析表
-- 业务粒度：日期 + 小时
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_behavior_hour_1d (
    event_hour             TINYINT NOT NULL COMMENT '访问小时',
    visit_count            BIGINT NOT NULL COMMENT '访问次数',
    active_device_count    BIGINT NOT NULL COMMENT '小时活跃设备数',
    avg_visits_per_device  DECIMAL(18,4) COMMENT '设备平均访问次数',
    daily_visit_ratio      DECIMAL(12,6) COMMENT '占当日访问次数的比例',
    dt                     DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt, event_hour)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日小时行为分析服务表';


-- ============================================================
-- 3. 每日城市行为分析表
-- 业务粒度：日期 + 省份 + 城市
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_behavior_city_1d (
    province           VARCHAR(32) NOT NULL COMMENT '省份',
    city               VARCHAR(64) NOT NULL COMMENT '城市',
    region             VARCHAR(32) NOT NULL COMMENT '所属区域',
    visit_count        BIGINT NOT NULL COMMENT '访问次数',
    visit_4g_count     BIGINT NOT NULL COMMENT '4G访问次数',
    visit_5g_count     BIGINT NOT NULL COMMENT '5G访问次数',
    visit_wifi_count   BIGINT NOT NULL COMMENT 'WIFI访问次数',
    daily_visit_ratio  DECIMAL(12,6) COMMENT '占当日访问次数的比例',
    dt                 DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt, province, city)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日城市行为分析服务表';


-- ============================================================
-- 4. 每日URL网络分析表
-- 业务粒度：日期 + URL + 网络类型
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_url_network_1d (
    url                VARCHAR(512) NOT NULL COMMENT '标准化URL',
    host               VARCHAR(255) NOT NULL COMMENT 'URL主机名',
    type               VARCHAR(16) NOT NULL COMMENT '网络类型',
    `year`             INT NOT NULL COMMENT '年份',
    `month`            TINYINT NOT NULL COMMENT '月份',
    `quarter`          TINYINT NOT NULL COMMENT '季度',
    visit_count        BIGINT NOT NULL COMMENT '访问次数',
    url_network_ratio  DECIMAL(12,6) COMMENT '该网络类型占当日URL访问次数的比例',
    dt                 DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt, url, type)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日URL网络分析服务表';


-- ============================================================
-- 5. 每日URL终端分析表
-- 业务粒度：日期 + URL + 终端类型
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_url_terminal_1d (
    url                 VARCHAR(512) NOT NULL COMMENT '标准化URL',
    host                VARCHAR(255) NOT NULL COMMENT 'URL主机名',
    device_type         VARCHAR(16) NOT NULL COMMENT '终端类型',
    visit_count         BIGINT NOT NULL COMMENT '访问次数',
    url_terminal_ratio  DECIMAL(12,6) COMMENT '该终端类型占当日URL访问次数的比例',
    dt                  DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt, url, device_type)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日URL终端分析服务表';


-- ============================================================
-- 6. 每日设备活跃度分析表
-- 业务粒度：日期 + 设备活跃度分类
-- ============================================================

CREATE TABLE IF NOT EXISTS ads_behavior_device_1d (
    activity_level         VARCHAR(16) NOT NULL COMMENT '设备活跃度分类',
    device_count           BIGINT NOT NULL COMMENT '该分类设备数',
    visit_count            BIGINT NOT NULL COMMENT '该分类访问次数',
    device_ratio           DECIMAL(12,6) COMMENT '该分类设备数占当日活跃设备数的比例',
    visit_ratio            DECIMAL(12,6) COMMENT '该分类访问次数占当日访问次数的比例',
    avg_visits_per_device  DECIMAL(18,4) COMMENT '该分类设备平均访问次数',
    dt                     DATE NOT NULL COMMENT '业务日期',
    PRIMARY KEY (dt, activity_level)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_bin
  COMMENT='每日设备活跃度分析服务表';


-- ============================================================
-- 7. 核验服务层表数量及基本属性
-- ============================================================

SELECT
    table_name,
    engine,
    row_format,
    table_collation,
    table_comment
FROM information_schema.tables
WHERE table_schema = 'behavior_serving'
  AND table_type = 'BASE TABLE'
ORDER BY table_name;

-- ============================================================
-- 8. 核验字段数量及主键字段数量
-- ============================================================

SELECT
    table_name,
    COUNT(*) AS column_count,
    SUM(
        CASE WHEN column_key = 'PRI'
             THEN 1 ELSE 0 END
    ) AS primary_key_column_count
FROM information_schema.columns
WHERE table_schema = 'behavior_serving'
GROUP BY table_name
ORDER BY table_name;

-- ============================================================
-- 9. 核验联合主键字段及顺序
-- ============================================================

SELECT
    table_name,
    GROUP_CONCAT(
        column_name
        ORDER BY seq_in_index
        SEPARATOR ', '
    ) AS primary_key_columns
FROM information_schema.statistics
WHERE table_schema = 'behavior_serving'
  AND index_name = 'PRIMARY'
GROUP BY table_name
ORDER BY table_name;

-- ============================================================
-- 10. 核验各表初始记录数
-- ============================================================

SELECT 'ads_behavior_overview_1d' AS table_name,
       COUNT(*) AS row_count
FROM ads_behavior_overview_1d

UNION ALL

SELECT 'ads_behavior_hour_1d', COUNT(*)
FROM ads_behavior_hour_1d

UNION ALL

SELECT 'ads_behavior_city_1d', COUNT(*)
FROM ads_behavior_city_1d

UNION ALL

SELECT 'ads_url_network_1d', COUNT(*)
FROM ads_url_network_1d

UNION ALL

SELECT 'ads_url_terminal_1d', COUNT(*)
FROM ads_url_terminal_1d

UNION ALL

SELECT 'ads_behavior_device_1d', COUNT(*)
FROM ads_behavior_device_1d;

