-- ============================================================
-- 0. 初始化核验会话
-- ============================================================

SET hive.execution.engine=spark;
SET hive.variable.substitute=true;
SET hivevar:biz_date=2026-11-03;

-- 确认核验日期
SELECT '${hivevar:biz_date}' AS biz_date;

-- 检查数据质量核验库
SHOW TABLES IN behavior_qa;


-- ============================================================
-- 1. 创建ADS单日数据基线
-- 基线来源：MapReduce执行引擎加工结果
-- 核验日期：2026-11-03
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
-- 4. 清理临时核验数据
-- ============================================================

-- 4.1 删除ADS幂等性验证基线表
DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_overview_1d;

DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_hour_1d;

DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_city_1d;

DROP TABLE IF EXISTS behavior_qa.baseline_ads_url_network_1d;

DROP TABLE IF EXISTS behavior_qa.baseline_ads_url_terminal_1d;

DROP TABLE IF EXISTS behavior_qa.baseline_ads_behavior_device_1d;

-- 4.2 检查核验库中的剩余表
SHOW TABLES IN behavior_qa;


-- ============================================================
-- 5. ADS层最终回归核验
-- ============================================================

-- 5.1 初始化核验会话
SET hive.execution.engine=spark;
SET hive.variable.substitute=true;
SET hivevar:start_date=2026-11-02;
SET hivevar:end_date=2026-11-08;

SELECT
    '${hivevar:start_date}' AS start_date,
    '${hivevar:end_date}' AS end_date;

-- 5.2 检查六张ADS表的分区完整性
SHOW PARTITIONS behavior.ads_behavior_overview_1d;

SHOW PARTITIONS behavior.ads_behavior_hour_1d;

SHOW PARTITIONS behavior.ads_behavior_city_1d;

SHOW PARTITIONS behavior.ads_url_network_1d;

SHOW PARTITIONS behavior.ads_url_terminal_1d;

SHOW PARTITIONS behavior.ads_behavior_device_1d;