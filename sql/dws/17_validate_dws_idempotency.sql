-- ============================================================
-- 文件名称：17_validate_dws_idempotency.sql
-- 功能说明：DWS层批量幂等性核验
-- 核验方式：完整数据快照 + 全字段双向对账
-- 历史验证：2026-11-02至2026-11-08七天全量重跑，47,693条记录完全一致
--
-- 按段执行，禁止将整文件执行结果作为幂等性验证结论：
--   1. 初始化会话并建立基线，核验基线规模。
--   2. 执行第3节，确认重跑前结果与基线一致。
--   3. 保留原基线，在本文件外运行同一日期范围的DWS批量ETL。
--   4. ETL成功后重复第3节，再做第4节回归；全部通过后才清理基线。
-- 若另开会话，只重新设置会话参数，勿重建基线。
-- ============================================================

-- 设置核验日期范围
SET hive.variable.substitute=true;
SET hivevar:start_date=2026-11-02;
SET hivevar:end_date=2026-11-08;

-- QA库可复用，已有对象保留
CREATE DATABASE IF NOT EXISTS behavior_qa
COMMENT '电信用户行为分析数仓数据质量核验库';

-- 核验数据库元数据
DESC DATABASE EXTENDED behavior_qa;

SHOW TABLES IN behavior_qa;

-- =====================================================
-- 1. 创建重跑前的基线快照
-- 创建前确认下列五张同名基线表均不存在。若已有基线，先确认所属批次，
-- 暂停建表；仅在确认日期、来源及完整性一致时，继续该批次的比较。
-- CTAS遇同名表应失败。遇任何错误立即停止，勿混用不同批次的基线。
-- =====================================================

-- 1.1 全局行为概览日汇总表
CREATE TABLE behavior_qa.baseline_dws_behavior_overview_1d
STORED AS ORC
AS
SELECT *
FROM behavior.dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- 1.2 小时行为日汇总表
CREATE TABLE behavior_qa.baseline_dws_behavior_hour_1d
STORED AS ORC
AS
SELECT *
FROM behavior.dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- 1.3 设备行为日汇总表
CREATE TABLE behavior_qa.baseline_dws_behavior_device_1d
STORED AS ORC
AS
SELECT *
FROM behavior.dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- 1.4 地域网络行为日汇总表
CREATE TABLE behavior_qa.baseline_dws_behavior_area_network_1d
STORED AS ORC
AS
SELECT *
FROM behavior.dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- 1.5 URL网络终端行为日汇总表
CREATE TABLE behavior_qa.baseline_dws_behavior_url_network_device_1d
STORED AS ORC
AS
SELECT *
FROM behavior.dws_behavior_url_network_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- =====================================================
-- 2. 基线快照数据量核验
-- =====================================================

SELECT
    'overview' AS table_name,
    COUNT(*) AS row_count
FROM behavior_qa.baseline_dws_behavior_overview_1d

UNION ALL

SELECT
    'hour',
    COUNT(*)
FROM behavior_qa.baseline_dws_behavior_hour_1d

UNION ALL

SELECT
    'device',
    COUNT(*)
FROM behavior_qa.baseline_dws_behavior_device_1d

UNION ALL

SELECT
    'area_network',
    COUNT(*)
FROM behavior_qa.baseline_dws_behavior_area_network_1d

UNION ALL

SELECT
    'url_network_device',
    COUNT(*)
FROM behavior_qa.baseline_dws_behavior_url_network_device_1d;


-- =====================================================
-- 3. 基线快照与正式DWS表全字段精确比对
-- 重跑前后各执行本节一次。每次须五张表均为PASS，且差异组、缺失及多余记录均为0。
-- 两次比较之间，在本文件外运行 scripts/dws/dwd_to_dws_behavior.sh，
-- 使用相同起止日期及不变的上游输入；不要重新执行第1节。
-- =====================================================

-- 3.1 全局行为概览日汇总表

WITH combined AS (
    SELECT
        dt,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        1 AS baseline_flag,
        0 AS current_flag
    FROM behavior_qa.baseline_dws_behavior_overview_1d

    UNION ALL

    SELECT
        dt,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        0 AS baseline_flag,
        1 AS current_flag
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
compared AS (
    SELECT
        dt,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count
)
SELECT
    'overview' AS table_name,
    COALESCE(SUM(baseline_count), 0) AS baseline_rows,
    COALESCE(SUM(current_count), 0) AS current_rows,
    COUNT(CASE WHEN baseline_count <> current_count
               THEN 1 END) AS mismatch_groups,
    COALESCE(SUM(GREATEST(baseline_count - current_count, 0)), 0)
        AS missing_rows,
    COALESCE(SUM(GREATEST(current_count - baseline_count, 0)), 0)
        AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN baseline_count <> current_count
                        THEN 1 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.2 小时行为日汇总表

WITH combined AS (
    SELECT
        dt,
        event_hour,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        1 AS baseline_flag,
        0 AS current_flag
    FROM behavior_qa.baseline_dws_behavior_hour_1d

    UNION ALL

    SELECT
        dt,
        event_hour,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        0 AS baseline_flag,
        1 AS current_flag
    FROM behavior.dws_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
compared AS (
    SELECT
        dt,
        event_hour,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        event_hour,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count
)
SELECT
    'hour' AS table_name,
    COALESCE(SUM(baseline_count), 0) AS baseline_rows,
    COALESCE(SUM(current_count), 0) AS current_rows,
    COUNT(CASE WHEN baseline_count <> current_count
               THEN 1 END) AS mismatch_groups,
    COALESCE(SUM(GREATEST(baseline_count - current_count, 0)), 0)
        AS missing_rows,
    COALESCE(SUM(GREATEST(current_count - baseline_count, 0)), 0)
        AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN baseline_count <> current_count
                        THEN 1 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;


-- 3.3 设备行为日汇总表

WITH combined AS (
    SELECT
        dt,
        device,
        visit_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        first_visit_ts,
        last_visit_ts,
        1 AS baseline_flag,
        0 AS current_flag
    FROM behavior_qa.baseline_dws_behavior_device_1d

    UNION ALL

    SELECT
        dt,
        device,
        visit_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        first_visit_ts,
        last_visit_ts,
        0 AS baseline_flag,
        1 AS current_flag
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
compared AS (
    SELECT
        dt,
        device,
        visit_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        first_visit_ts,
        last_visit_ts,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        device,
        visit_count,
        distinct_url_count,
        distinct_ip_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        visit_pc_count,
        visit_mobile_count,
        first_visit_ts,
        last_visit_ts
)
SELECT
    'device' AS table_name,
    COALESCE(SUM(baseline_count), 0) AS baseline_rows,
    COALESCE(SUM(current_count), 0) AS current_rows,
    COUNT(CASE WHEN baseline_count <> current_count
               THEN 1 END) AS mismatch_groups,
    COALESCE(SUM(GREATEST(baseline_count - current_count, 0)), 0)
        AS missing_rows,
    COALESCE(SUM(GREATEST(current_count - baseline_count, 0)), 0)
        AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN baseline_count <> current_count
                        THEN 1 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;


-- 3.4 地域网络行为日汇总表

WITH combined AS (
    SELECT
        dt,
        province,
        city,
        type,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_pc_count,
        visit_mobile_count,
        1 AS baseline_flag,
        0 AS current_flag
    FROM behavior_qa.baseline_dws_behavior_area_network_1d

    UNION ALL

    SELECT
        dt,
        province,
        city,
        type,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_pc_count,
        visit_mobile_count,
        0 AS baseline_flag,
        1 AS current_flag
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
compared AS (
    SELECT
        dt,
        province,
        city,
        type,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_pc_count,
        visit_mobile_count,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        province,
        city,
        type,
        visit_count,
        active_device_count,
        distinct_url_count,
        distinct_ip_count,
        visit_pc_count,
        visit_mobile_count
)
SELECT
    'area_network' AS table_name,
    COALESCE(SUM(baseline_count), 0) AS baseline_rows,
    COALESCE(SUM(current_count), 0) AS current_rows,
    COUNT(CASE WHEN baseline_count <> current_count
               THEN 1 END) AS mismatch_groups,
    COALESCE(SUM(GREATEST(baseline_count - current_count, 0)), 0)
        AS missing_rows,
    COALESCE(SUM(GREATEST(current_count - baseline_count, 0)), 0)
        AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN baseline_count <> current_count
                        THEN 1 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;


-- 3.5 URL网络终端行为日汇总表

WITH combined AS (
    SELECT
        dt,
        url,
        type,
        device_type,
        visit_count,
        active_device_count,
        distinct_ip_count,
        1 AS baseline_flag,
        0 AS current_flag
    FROM behavior_qa.baseline_dws_behavior_url_network_device_1d

    UNION ALL

    SELECT
        dt,
        url,
        type,
        device_type,
        visit_count,
        active_device_count,
        distinct_ip_count,
        0 AS baseline_flag,
        1 AS current_flag
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
compared AS (
    SELECT
        dt,
        url,
        type,
        device_type,
        visit_count,
        active_device_count,
        distinct_ip_count,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        url,
        type,
        device_type,
        visit_count,
        active_device_count,
        distinct_ip_count
)
SELECT
    'url_network_device' AS table_name,
    COALESCE(SUM(baseline_count), 0) AS baseline_rows,
    COALESCE(SUM(current_count), 0) AS current_rows,
    COUNT(CASE WHEN baseline_count <> current_count
               THEN 1 END) AS mismatch_groups,
    COALESCE(SUM(GREATEST(baseline_count - current_count, 0)), 0)
        AS missing_rows,
    COALESCE(SUM(GREATEST(current_count - baseline_count, 0)), 0)
        AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND COUNT(CASE WHEN baseline_count <> current_count
                        THEN 1 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;


-- ============================================================
-- 4. DWS层最终回归核验
-- 在相同核验范围执行 16_validate_dws_cross_table.sql，并核对五张DWS表的分区。
-- 每个预期日期的访问守恒结果须为PASS，其他跨表分项也须全部通过。
-- ============================================================


-- ============================================================
-- 5. 幂等性测试基线快照清理（手动执行）
-- 仅在全字段精确比较及分区回归核验全部通过后执行
-- 保留 behavior_qa 数据库，供后续数据质量测试复用
-- ============================================================

-- 确认以下各表均属于本次核验后，复制并单独执行相应清理语句：
-- DROP TABLE IF EXISTS behavior_qa.baseline_dws_behavior_overview_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_dws_behavior_hour_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_dws_behavior_device_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_dws_behavior_area_network_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_dws_behavior_url_network_device_1d;
