-- ============================================================
-- 文件名称：20_validate_ads_idempotency.sql
-- 功能说明：ADS单日跨引擎一致性及重复加工核验
-- 历史验证：2026-11-03，原MapReduce基线与Spark首次加工、Spark再次加工
-- 的六张表均完成1,913条记录全字段精确比较。
--
-- 按段执行，禁止将整文件执行结果作为跨引擎或幂等性验证结论：
--   1. 初始化会话并建立基线，核验基线规模。
--   2. 执行第3节，确认重跑前结果与基线一致。
--   3. 保留原基线，在本文件外执行同一日期的Spark ETL，重复第3节。
--   4. 若核验重复加工，再执行一次Spark ETL并重复第3节；全部结果
--      通过后执行第4节最终回归，最后手动清理基线。
-- 若另开会话，只重新设置会话参数，勿重建基线。
-- ============================================================

-- ============================================================
-- 0. 初始化核验会话
-- ============================================================

SET hive.execution.engine=spark;
SET hive.variable.substitute=true;
SET hivevar:biz_date=2026-11-03;

-- 确认核验日期
SELECT '${hivevar:biz_date}' AS biz_date;

-- 初始化并检查数据质量核验库，保留已有对象
CREATE DATABASE IF NOT EXISTS behavior_qa
COMMENT '电信用户行为分析数仓数据质量核验库';

SHOW TABLES IN behavior_qa;


-- ============================================================
-- 1. 创建ADS单日数据基线
-- 历史跨引擎基线来自正式切换Spark之前的MapReduce产出。
-- CTAS只复制源表中已有的结果，其会话引擎不能证明源数据的加工引擎。
-- 复现跨引擎实验时，先在隔离表中准备已确认的MapReduce产出，并用相同的
-- 日期、DWS与DIM输入和ETL逻辑生成对应Spark结果。当前正式ETL显式指定Spark；
-- 仅修改会话默认引擎无法生成MapReduce基线。只有Spark产出时可核验Spark重跑。
--
-- 创建前确认下列六张同名基线表均不存在。若已有基线，先确认所属批次，
-- 暂停建表；仅在确认日期、来源及完整性一致时，继续该批次的比较。
-- CTAS遇同名表应失败。遇任何错误立即停止，勿混用不同批次的基线。
-- ============================================================

-- 1.1 概况表基线
CREATE TABLE behavior_qa.baseline_ads_behavior_overview_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_behavior_overview_1d
WHERE dt = '${hivevar:biz_date}';


-- 1.2 小时表基线
CREATE TABLE behavior_qa.baseline_ads_behavior_hour_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_behavior_hour_1d
WHERE dt = '${hivevar:biz_date}';


-- 1.3 城市表基线
CREATE TABLE behavior_qa.baseline_ads_behavior_city_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_behavior_city_1d
WHERE dt = '${hivevar:biz_date}';


-- 1.4 URL网络表基线
CREATE TABLE behavior_qa.baseline_ads_url_network_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_url_network_1d
WHERE dt = '${hivevar:biz_date}';


-- 1.5 URL终端表基线
CREATE TABLE behavior_qa.baseline_ads_url_terminal_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_url_terminal_1d
WHERE dt = '${hivevar:biz_date}';


-- 1.6 设备频次表基线
CREATE TABLE behavior_qa.baseline_ads_behavior_device_1d
STORED AS ORC
AS
SELECT *
FROM behavior.ads_behavior_device_1d
WHERE dt = '${hivevar:biz_date}';


-- ============================================================
-- 2. 基线数据完整性核验
-- ============================================================

-- 2.1 检查基线表是否全部创建成功
SHOW TABLES IN behavior_qa;

-- 2.2 检查各基线表的记录数、日期范围及访问总量

SELECT
    'overview' AS table_name,
    COUNT(*) AS row_count,
    MIN(dt) AS min_dt,
    MAX(dt) AS max_dt,
    SUM(visit_count) AS total_visits
FROM behavior_qa.baseline_ads_behavior_overview_1d

UNION ALL

SELECT
    'hour',
    COUNT(*),
    MIN(dt),
    MAX(dt),
    SUM(visit_count)
FROM behavior_qa.baseline_ads_behavior_hour_1d

UNION ALL

SELECT
    'city',
    COUNT(*),
    MIN(dt),
    MAX(dt),
    SUM(visit_count)
FROM behavior_qa.baseline_ads_behavior_city_1d

UNION ALL

SELECT
    'url_network',
    COUNT(*),
    MIN(dt),
    MAX(dt),
    SUM(visit_count)
FROM behavior_qa.baseline_ads_url_network_1d

UNION ALL

SELECT
    'url_terminal',
    COUNT(*),
    MIN(dt),
    MAX(dt),
    SUM(visit_count)
FROM behavior_qa.baseline_ads_url_terminal_1d

UNION ALL

SELECT
    'device',
    COUNT(*),
    MIN(dt),
    MAX(dt),
    SUM(visit_count)
FROM behavior_qa.baseline_ads_behavior_device_1d;


-- ============================================================
-- 3. 基线与当前ADS数据全字段精确比较
-- 重跑前及每次Spark加工后都执行本节。六张表均须为PASS，且差异组、缺失及多余记录均为0。
-- 在本文件外执行同一业务日期的 scripts/ads/dws_to_ads_behavior.sh。
-- 若使用隔离表，先在SQL副本中替换相应源表及快照表引用，勿重建原基线。
-- ============================================================

-- 3.1 概况表精确比较

-- 合并基线数据与当前数据，并添加来源计数标记
WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_behavior_overview_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 按全部字段分组，统计相同记录在两份数据中的出现次数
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
        avg_visits_per_device,
        visit_4g_ratio,
        visit_5g_ratio,
        visit_wifi_ratio,
        visit_pc_ratio,
        visit_mobile_ratio,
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
        visit_mobile_count,
        avg_visits_per_device,
        visit_4g_ratio,
        visit_5g_ratio,
        visit_wifi_ratio,
        visit_pc_ratio,
        visit_mobile_ratio
)

-- 汇总记录数量及差异情况
SELECT
    'overview' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.2 小时表精确比较

WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_behavior_hour_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_behavior_hour_1d
    WHERE dt = '${hivevar:biz_date}'
),

compared AS (
    SELECT
        dt,
        event_hour,
        visit_count,
        active_device_count,
        avg_visits_per_device,
        daily_visit_ratio,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        event_hour,
        visit_count,
        active_device_count,
        avg_visits_per_device,
        daily_visit_ratio
)

SELECT
    'hour' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.3 城市表精确比较

WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_behavior_city_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_behavior_city_1d
    WHERE dt = '${hivevar:biz_date}'
),

compared AS (
    SELECT
        dt,
        province,
        city,
        region,
        visit_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        daily_visit_ratio,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        province,
        city,
        region,
        visit_count,
        visit_4g_count,
        visit_5g_count,
        visit_wifi_count,
        daily_visit_ratio
)

SELECT
    'city' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.4 URL网络表精确比较

WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_url_network_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_url_network_1d
    WHERE dt = '${hivevar:biz_date}'
),

compared AS (
    SELECT
        dt,
        url,
        host,
        type,
        `year`,
        `month`,
        `quarter`,
        visit_count,
        url_network_ratio,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        url,
        host,
        type,
        `year`,
        `month`,
        `quarter`,
        visit_count,
        url_network_ratio
)

SELECT
    'url_network' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.5 URL终端表精确比较

WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_url_terminal_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_url_terminal_1d
    WHERE dt = '${hivevar:biz_date}'
),

compared AS (
    SELECT
        dt,
        url,
        host,
        device_type,
        visit_count,
        url_terminal_ratio,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        url,
        host,
        device_type,
        visit_count,
        url_terminal_ratio
)

SELECT
    'url_terminal' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;

-- 3.6 设备频次表精确比较

WITH combined AS (
    SELECT *, 1 AS baseline_flag, 0 AS current_flag
    FROM behavior_qa.baseline_ads_behavior_device_1d

    UNION ALL

    SELECT *, 0 AS baseline_flag, 1 AS current_flag
    FROM behavior.ads_behavior_device_1d
    WHERE dt = '${hivevar:biz_date}'
),

compared AS (
    SELECT
        dt,
        activity_level,
        device_count,
        visit_count,
        device_ratio,
        visit_ratio,
        avg_visits_per_device,
        SUM(baseline_flag) AS baseline_count,
        SUM(current_flag) AS current_count
    FROM combined
    GROUP BY
        dt,
        activity_level,
        device_count,
        visit_count,
        device_ratio,
        visit_ratio,
        avg_visits_per_device
)

SELECT
    'device' AS table_name,
    SUM(baseline_count) AS baseline_rows,
    SUM(current_count) AS current_rows,
    SUM(CASE WHEN baseline_count <> current_count
        THEN 1 ELSE 0 END) AS mismatch_groups,
    SUM(GREATEST(baseline_count - current_count, 0)) AS missing_rows,
    SUM(GREATEST(current_count - baseline_count, 0)) AS extra_rows,
    CASE
        WHEN COUNT(*) > 0
         AND SUM(CASE WHEN baseline_count <> current_count
             THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;


-- ============================================================
-- 4. ADS层最终回归核验
-- ============================================================

-- 4.1 初始化核验会话
SET hive.execution.engine=spark;
SET hive.variable.substitute=true;
SET hivevar:start_date=2026-11-02;
SET hivevar:end_date=2026-11-08;

SELECT
    '${hivevar:start_date}' AS start_date,
    '${hivevar:end_date}' AS end_date;

-- 4.2 检查六张ADS表的分区完整性
SHOW PARTITIONS behavior.ads_behavior_overview_1d;

SHOW PARTITIONS behavior.ads_behavior_hour_1d;

SHOW PARTITIONS behavior.ads_behavior_city_1d;

SHOW PARTITIONS behavior.ads_url_network_1d;

SHOW PARTITIONS behavior.ads_url_terminal_1d;

SHOW PARTITIONS behavior.ads_behavior_device_1d;

-- 4.3 执行同一范围的 19_validate_ads_all.sql，确认分区及各项质量核验通过。


-- ============================================================
-- 5. 清理临时核验数据（手动执行）
-- 仅在全字段精确比较及最终回归全部通过，且确认各表属于本次核验后执行。
-- ============================================================

-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_overview_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_hour_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_city_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_url_network_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_url_terminal_1d;
-- DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_device_1d;
-- SHOW TABLES IN behavior_qa;
