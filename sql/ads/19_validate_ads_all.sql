-- 0. 初始化执行引擎及核验日期范围
-- 按段核验时，先完成V01和V03，再执行V02.2、V04等分项。
-- V03须覆盖全部预期日期，且每个日期均为COMPLETE和PASS。
SET hive.execution.engine=spark;
SET hive.variable.substitute=true;

-- 分项使用以下固定范围，须与V03的日期集合一致。
SET hivevar:start_date=2026-11-02;
SET hivevar:end_date=2026-11-08;

-- 确认日期变量替换结果
SELECT
    '${hivevar:start_date}' AS start_date,
    '${hivevar:end_date}' AS end_date;


-- ============================================================
-- V01 分区完整性核验
-- 核验目标：六张ADS表均包含七个业务日期分区
-- ============================================================

SHOW PARTITIONS behavior.ads_behavior_overview_1d;

SHOW PARTITIONS behavior.ads_behavior_hour_1d;

SHOW PARTITIONS behavior.ads_behavior_city_1d;

SHOW PARTITIONS behavior.ads_url_network_1d;

SHOW PARTITIONS behavior.ads_url_terminal_1d;

SHOW PARTITIONS behavior.ads_behavior_device_1d;


-- ============================================================
-- V02.1 每日记录数核验
-- 核验目标：各表每日记录数符合前置粒度探索结果
-- ============================================================

-- 1. 分别统计六张ADS表的每日记录数
WITH table_counts AS (
    SELECT
        dt,
        'overview' AS table_name,
        COUNT(*) AS row_count
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'hour', COUNT(*)
    FROM behavior.ads_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'city', COUNT(*)
    FROM behavior.ads_behavior_city_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_network', COUNT(*)
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_terminal', COUNT(*)
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'device', COUNT(*)
    FROM behavior.ads_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt
)

-- 2. 将各表记录数转换为列，便于横向对照
SELECT
    dt,
    MAX(CASE WHEN table_name = 'overview' THEN row_count END) AS overview_rows,
    MAX(CASE WHEN table_name = 'hour' THEN row_count END) AS hour_rows,
    MAX(CASE WHEN table_name = 'city' THEN row_count END) AS city_rows,
    MAX(CASE WHEN table_name = 'url_network' THEN row_count END) AS url_network_rows,
    MAX(CASE WHEN table_name = 'url_terminal' THEN row_count END) AS url_terminal_rows,
    MAX(CASE WHEN table_name = 'device' THEN row_count END) AS device_rows
FROM table_counts
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V02.2 粒度唯一性核验
-- 核验目标：每张表的业务组合键唯一
-- 执行前置条件：V03日期覆盖核验通过；空表不会在本项产生结果行。
-- ============================================================

-- 1. 按各表业务粒度分组，统计每个组合键的记录数
WITH grain_counts AS (
    SELECT
        'overview' AS table_name,
        dt,
        COUNT(*) AS key_rows
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT 'hour', dt, COUNT(*)
    FROM behavior.ads_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, event_hour

    UNION ALL

    SELECT 'city', dt, COUNT(*)
    FROM behavior.ads_behavior_city_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, province, city

    UNION ALL

    SELECT 'url_network', dt, COUNT(*)
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, url, type

    UNION ALL

    SELECT 'url_terminal', dt, COUNT(*)
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, url, device_type

    UNION ALL

    SELECT 'device', dt, COUNT(*)
    FROM behavior.ads_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, activity_level
)

-- 2. 按表汇总重复组合键及多余记录数
SELECT
    table_name,
    COUNT(DISTINCT dt) AS date_count,
    SUM(key_rows) AS total_rows,
    COUNT(*) AS distinct_keys,
    SUM(CASE WHEN key_rows > 1 THEN 1 ELSE 0 END) AS duplicate_keys,
    SUM(key_rows - 1) AS extra_rows,
    CASE
        WHEN COUNT(DISTINCT dt) = DATEDIFF(
            '${hivevar:end_date}',
            '${hivevar:start_date}'
        ) + 1
         AND SUM(key_rows - 1) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM grain_counts
GROUP BY table_name
ORDER BY table_name;


-- ============================================================
-- V03 每日访问总量一致性核验
-- 核验目标：六张ADS表的每日访问量均与DWS概况表一致
-- 日期缺失时保留该日，输出已观测来源及覆盖状态并标记为 FAIL
-- 其他分项结果需结合本项的日期覆盖状态判断
-- ============================================================

-- 1. 使用固定七天实验日期，V03可独立执行，无需设置日期变量。
WITH expected_dates AS (
    SELECT STACK(
        7,
        '2026-11-02',
        '2026-11-03',
        '2026-11-04',
        '2026-11-05',
        '2026-11-06',
        '2026-11-07',
        '2026-11-08'
    ) AS dt
),

-- 2. 汇总DWS基准及六张ADS表的每日访问量
daily_visits AS (
    SELECT
        dt,
        'dws' AS table_name,
        SUM(visit_count) AS total_visits
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'overview', SUM(visit_count)
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'hour', SUM(visit_count)
    FROM behavior.ads_behavior_hour_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'city', SUM(visit_count)
    FROM behavior.ads_behavior_city_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_network', SUM(visit_count)
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'url_terminal', SUM(visit_count)
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    SELECT dt, 'device', SUM(visit_count)
    FROM behavior.ads_behavior_device_1d
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
    GROUP BY dt
),

-- 3. 将各表访问量转换为列
pivoted AS (
    SELECT
        dt,
        MAX(CASE WHEN table_name = 'dws' THEN total_visits END) AS dws_visits,
        MAX(CASE WHEN table_name = 'overview' THEN total_visits END) AS overview_visits,
        MAX(CASE WHEN table_name = 'hour' THEN total_visits END) AS hour_visits,
        MAX(CASE WHEN table_name = 'city' THEN total_visits END) AS city_visits,
        MAX(CASE WHEN table_name = 'url_network' THEN total_visits END) AS url_network_visits,
        MAX(CASE WHEN table_name = 'url_terminal' THEN total_visits END) AS url_terminal_visits,
        MAX(CASE WHEN table_name = 'device' THEN total_visits END) AS device_visits,
        SORT_ARRAY(COLLECT_SET(table_name)) AS observed_sources
    FROM daily_visits
    GROUP BY dt
)

-- 4. 以上游DWS访问量为基准进行一致性判断
SELECT
    e.dt,
    dws_visits,
    overview_visits,
    hour_visits,
    city_visits,
    url_network_visits,
    url_terminal_visits,
    device_visits,
    CASE
        WHEN SIZE(p.observed_sources) = 7
         AND dws_visits > 0
         AND overview_visits = dws_visits
         AND hour_visits = dws_visits
         AND city_visits = dws_visits
         AND url_network_visits = dws_visits
         AND url_terminal_visits = dws_visits
         AND device_visits = dws_visits
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result,
    p.observed_sources,
    CASE
        WHEN p.dt IS NULL THEN 'ALL_MISSING'
        WHEN SIZE(p.observed_sources) < 7 THEN 'PARTIAL_MISSING'
        ELSE 'COMPLETE'
    END AS date_coverage
FROM expected_dates e
LEFT JOIN pivoted p ON e.dt = p.dt
ORDER BY e.dt;


-- ============================================================
-- V04.1 网络类型访问量一致性核验
-- 核验目标：概况、城市、URL网络表的分类访问量与DWS一致
-- V04.1和V04.2均以V03日期覆盖核验通过为前置条件。
-- ============================================================

-- 1. 将各表统一为日期、来源及三类网络访问量结构
WITH network_counts AS (
    SELECT
        dt,
        'dws' AS table_name,
        SUM(visit_4g_count) AS visit_4g_count,
        SUM(visit_5g_count) AS visit_5g_count,
        SUM(visit_wifi_count) AS visit_wifi_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT
        dt,
        'overview',
        SUM(visit_4g_count),
        SUM(visit_5g_count),
        SUM(visit_wifi_count)
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT
        dt,
        'city',
        SUM(visit_4g_count),
        SUM(visit_5g_count),
        SUM(visit_wifi_count)
    FROM behavior.ads_behavior_city_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT
        dt,
        'url_network',
        SUM(CASE WHEN type = '4G' THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = '5G' THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = 'WIFI' THEN visit_count ELSE 0 END)
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt
),

-- 2. 将三类网络指标由宽表转换为长表
network_long AS (
    SELECT
        dt,
        table_name,
        network_type,
        metric_value
    FROM network_counts
    LATERAL VIEW STACK(
        3,
        '4G', visit_4g_count,
        '5G', visit_5g_count,
        'WIFI', visit_wifi_count
    ) s AS network_type, metric_value
),

-- 3. 将不同来源的同类指标转换为列
pivoted AS (
    SELECT
        dt,
        network_type,
        MAX(CASE WHEN table_name = 'dws' THEN metric_value END) AS dws_count,
        MAX(CASE WHEN table_name = 'overview' THEN metric_value END) AS overview_count,
        MAX(CASE WHEN table_name = 'city' THEN metric_value END) AS city_count,
        MAX(CASE WHEN table_name = 'url_network' THEN metric_value END) AS url_network_count
    FROM network_long
    GROUP BY dt, network_type
)

-- 4. 检查三张ADS表的分类指标是否与DWS一致
SELECT
    *,
    CASE
        WHEN dws_count >= 0
         AND overview_count = dws_count
         AND city_count = dws_count
         AND url_network_count = dws_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM pivoted
ORDER BY dt, network_type;


-- ============================================================
-- V04.2 终端类型访问量一致性核验
-- 核验目标：概况表、URL终端表的分类访问量与DWS一致
-- ============================================================

-- 1. 统一各表的PC及移动端访问量结构
WITH terminal_counts AS (
    SELECT
        dt,
        'dws' AS table_name,
        SUM(visit_pc_count) AS visit_pc_count,
        SUM(visit_mobile_count) AS visit_mobile_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT
        dt,
        'overview',
        SUM(visit_pc_count),
        SUM(visit_mobile_count)
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    SELECT
        dt,
        'url_terminal',
        SUM(CASE WHEN device_type = 'pc' THEN visit_count ELSE 0 END),
        SUM(CASE WHEN device_type = 'mobile' THEN visit_count ELSE 0 END)
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt
),

-- 2. 将终端分类指标由宽表转换为长表
terminal_long AS (
    SELECT
        dt,
        table_name,
        terminal_type,
        metric_value
    FROM terminal_counts
    LATERAL VIEW STACK(
        2,
        'pc', visit_pc_count,
        'mobile', visit_mobile_count
    ) s AS terminal_type, metric_value
),

-- 3. 将各来源的同类指标转换为列
pivoted AS (
    SELECT
        dt,
        terminal_type,
        MAX(CASE WHEN table_name = 'dws' THEN metric_value END) AS dws_count,
        MAX(CASE WHEN table_name = 'overview' THEN metric_value END) AS overview_count,
        MAX(CASE WHEN table_name = 'url_terminal' THEN metric_value END) AS url_terminal_count
    FROM terminal_long
    GROUP BY dt, terminal_type
)

-- 4. 检查终端分类指标是否一致
SELECT
    *,
    CASE
        WHEN dws_count >= 0
         AND overview_count = dws_count
         AND url_terminal_count = dws_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM pivoted
ORDER BY dt, terminal_type;


-- ============================================================
-- V05.1 概况表基础指标核验
-- ============================================================

-- 1. 提取核验范围内的ADS和DWS数据
WITH ads AS (
    SELECT *
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),
dws AS (
    SELECT *
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
)

-- 2. 按日期逐项比较九项基础指标
SELECT
    COALESCE(a.dt, d.dt) AS dt,
    CASE
        WHEN a.dt IS NOT NULL
         AND d.dt IS NOT NULL
         AND a.visit_count = d.visit_count
         AND a.active_device_count = d.active_device_count
         AND a.distinct_url_count = d.distinct_url_count
         AND a.distinct_ip_count = d.distinct_ip_count
         AND a.visit_4g_count = d.visit_4g_count
         AND a.visit_5g_count = d.visit_5g_count
         AND a.visit_wifi_count = d.visit_wifi_count
         AND a.visit_pc_count = d.visit_pc_count
         AND a.visit_mobile_count = d.visit_mobile_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM ads a
FULL OUTER JOIN dws d
    ON a.dt = d.dt
ORDER BY dt;


-- ============================================================
-- V05.2 小时粒度指标核验
-- ============================================================

-- 1. 提取核验范围内的ADS和DWS数据
WITH ads AS (
    SELECT dt, event_hour, visit_count, active_device_count
    FROM behavior.ads_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),
dws AS (
    SELECT dt, event_hour, visit_count, active_device_count
    FROM behavior.dws_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 2. 按日期和小时进行双向对账
compared AS (
    SELECT
        COALESCE(a.dt, d.dt) AS dt,
        CASE
            WHEN a.dt IS NOT NULL
             AND d.dt IS NOT NULL
             AND a.event_hour BETWEEN 0 AND 23
             AND a.visit_count = d.visit_count
             AND a.active_device_count = d.active_device_count
             AND a.active_device_count > 0
             AND a.active_device_count <= a.visit_count
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads a
    FULL OUTER JOIN dws d
        ON a.dt = d.dt
       AND a.event_hour = d.event_hour
)

-- 3. 按日期汇总对账结果
SELECT
    dt,
    COUNT(*) AS compared_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V05.3 城市粒度指标及地域维度核验
-- ============================================================

-- 1. 从DWS重新计算城市粒度的访问指标
WITH source_city AS (
    SELECT
        dt,
        province,
        city,
        SUM(visit_count) AS visit_count,
        SUM(CASE WHEN type = '4G'
            THEN visit_count ELSE 0 END) AS visit_4g_count,
        SUM(CASE WHEN type = '5G'
            THEN visit_count ELSE 0 END) AS visit_5g_count,
        SUM(CASE WHEN type = 'WIFI'
            THEN visit_count ELSE 0 END) AS visit_wifi_count
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, province, city
),

-- 2. 关联地域维度，获取预期的大区属性
expected AS (
    SELECT
        s.*,
        d.region
    FROM source_city s
    LEFT JOIN behavior.dim_area d
        ON s.province = d.province
       AND s.city = d.city
),

-- 3. 读取ADS实际加工结果
ads AS (
    SELECT *
    FROM behavior.ads_behavior_city_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 4. 按日期、省份和城市逐组对账
compared AS (
    SELECT
        COALESCE(a.dt, e.dt) AS dt,
        CASE
            WHEN a.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND TRIM(a.province) <> ''
             AND TRIM(a.city) <> ''
             AND TRIM(a.region) <> ''
             AND a.region = e.region
             AND a.visit_count = e.visit_count
             AND a.visit_4g_count = e.visit_4g_count
             AND a.visit_5g_count = e.visit_5g_count
             AND a.visit_wifi_count = e.visit_wifi_count
             AND a.visit_count > 0
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads a
    FULL OUTER JOIN expected e
        ON a.dt = e.dt
       AND a.province = e.province
       AND a.city = e.city
)

-- 5. 按日期汇总核验结果
SELECT
    dt,
    COUNT(*) AS compared_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V05.4 URL网络粒度指标及维度核验
-- ============================================================

-- 1. 从DWS重新计算URL网络粒度访问量
WITH source_network AS (
    SELECT
        dt,
        url,
        type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, url, type
),

-- 2. 关联URL及日期维度，获取预期维度属性
expected AS (
    SELECT
        s.*,
        u.host,
        d.`year`,
        d.`month`,
        d.`quarter`
    FROM source_network s
    LEFT JOIN behavior.dim_url u
        ON s.url = u.url
    LEFT JOIN behavior.dim_date d
        ON s.dt = d.date_id
),

-- 3. 读取ADS实际结果
ads AS (
    SELECT *
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 4. 按日期、URL和网络类型逐组对账
compared AS (
    SELECT
        COALESCE(a.dt, e.dt) AS dt,
        CASE
            WHEN a.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND TRIM(a.url) <> ''
             AND TRIM(a.host) <> ''
             AND a.type IN ('4G', '5G', 'WIFI')
             AND a.host = e.host
             AND a.`year` = e.`year`
             AND a.`month` = e.`month`
             AND a.`quarter` = e.`quarter`
             AND a.visit_count = e.visit_count
             AND a.visit_count > 0
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads a
    FULL OUTER JOIN expected e
        ON a.dt = e.dt
       AND a.url = e.url
       AND a.type = e.type
)

-- 5. 按日期汇总核验结果
SELECT
    dt,
    COUNT(*) AS compared_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V05.5 URL终端粒度指标及维度核验
-- ============================================================

-- 1. 从DWS重新计算URL终端粒度访问量
WITH source_terminal AS (
    SELECT
        dt,
        url,
        device_type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, url, device_type
),

-- 2. 关联URL维度，获取预期主机名
expected AS (
    SELECT
        s.*,
        u.host
    FROM source_terminal s
    LEFT JOIN behavior.dim_url u
        ON s.url = u.url
),

-- 3. 读取ADS实际结果
ads AS (
    SELECT *
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 4. 按日期、URL和终端类型逐组对账
compared AS (
    SELECT
        COALESCE(a.dt, e.dt) AS dt,
        CASE
            WHEN a.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND TRIM(a.url) <> ''
             AND TRIM(a.host) <> ''
             AND a.device_type IN ('pc', 'mobile')
             AND a.host = e.host
             AND a.visit_count = e.visit_count
             AND a.visit_count > 0
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads a
    FULL OUTER JOIN expected e
        ON a.dt = e.dt
       AND a.url = e.url
       AND a.device_type = e.device_type
)

-- 5. 按日期汇总核验结果
SELECT
    dt,
    COUNT(*) AS compared_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V06.1 概况表派生指标核验
-- ============================================================

-- 1. 检查平均访问次数及五种访问量占比
WITH checks AS (
    SELECT
        dt,
        CASE
            WHEN visit_count > 0
             AND active_device_count > 0
             AND ABS(avg_visits_per_device * active_device_count
                     - visit_count)
                 <= active_device_count * 0.00005

             AND visit_4g_ratio BETWEEN 0 AND 1
             AND ABS(visit_4g_ratio * visit_count - visit_4g_count)
                 <= visit_count * 0.0000005

             AND visit_5g_ratio BETWEEN 0 AND 1
             AND ABS(visit_5g_ratio * visit_count - visit_5g_count)
                 <= visit_count * 0.0000005

             AND visit_wifi_ratio BETWEEN 0 AND 1
             AND ABS(visit_wifi_ratio * visit_count - visit_wifi_count)
                 <= visit_count * 0.0000005

             AND visit_pc_ratio BETWEEN 0 AND 1
             AND ABS(visit_pc_ratio * visit_count - visit_pc_count)
                 <= visit_count * 0.0000005

             AND visit_mobile_ratio BETWEEN 0 AND 1
             AND ABS(visit_mobile_ratio * visit_count - visit_mobile_count)
                 <= visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM behavior.ads_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
)

-- 2. 输出每日核验结果
SELECT
    dt,
    COUNT(*) AS checked_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN COUNT(*) = 1 AND SUM(mismatch_flag) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V06.2 小时表派生指标核验
-- ============================================================

-- 1. 获取上游每日访问总量
WITH daily AS (
    SELECT
        dt,
        visit_count AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 2. 检查小时平均访问次数及日内访问占比
checks AS (
    SELECT
        a.dt,
        CASE
            WHEN a.active_device_count > 0
             AND d.daily_visit_count > 0

             AND ABS(a.avg_visits_per_device * a.active_device_count
                     - a.visit_count)
                 <= a.active_device_count * 0.00005

             AND a.daily_visit_ratio BETWEEN 0 AND 1
             AND ABS(a.daily_visit_ratio * d.daily_visit_count
                     - a.visit_count)
                 <= d.daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM behavior.ads_behavior_hour_1d a
    LEFT JOIN daily d
        ON a.dt = d.dt
    WHERE a.dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
)

-- 3. 按日期汇总核验结果
SELECT
    dt,
    COUNT(*) AS checked_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V06.3 城市表派生指标核验
-- ============================================================

-- 1. 获取上游每日访问总量
WITH daily AS (
    SELECT
        dt,
        visit_count AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 2. 检查各城市访问量占比
checks AS (
    SELECT
        a.dt,
        CASE
            WHEN d.daily_visit_count > 0
             AND a.daily_visit_ratio BETWEEN 0 AND 1
             AND ABS(a.daily_visit_ratio * d.daily_visit_count
                     - a.visit_count)
                 <= d.daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM behavior.ads_behavior_city_1d a
    LEFT JOIN daily d
        ON a.dt = d.dt
    WHERE a.dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
)

-- 3. 按日期汇总核验结果
SELECT
    dt,
    COUNT(*) AS checked_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks
GROUP BY dt
ORDER BY dt;


-- ============================================================
-- V06.4 URL网络及终端占比核验
-- ============================================================

-- 1. 从DWS计算每个URL当天的访问总量
WITH url_daily AS (
    SELECT
        dt,
        url,
        SUM(visit_count) AS url_daily_visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY dt, url
),

-- 2. 统一两张ADS表的待核验指标结构
ads_metrics AS (
    SELECT
        dt,
        url,
        'url_network' AS table_name,
        visit_count,
        url_network_ratio AS visit_ratio
    FROM behavior.ads_url_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'

    UNION ALL

    SELECT
        dt,
        url,
        'url_terminal',
        visit_count,
        url_terminal_ratio
    FROM behavior.ads_url_terminal_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 3. 使用统一的上游分母核验占比
checks AS (
    SELECT
        a.dt,
        a.table_name,
        CASE
            WHEN d.url_daily_visit_count > 0
             AND a.visit_ratio BETWEEN 0 AND 1
             AND ABS(a.visit_ratio * d.url_daily_visit_count
                     - a.visit_count)
                 <= d.url_daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads_metrics a
    LEFT JOIN url_daily d
        ON a.dt = d.dt
       AND a.url = d.url
)

-- 4. 按日期及来源表汇总核验结果
SELECT
    dt,
    table_name,
    COUNT(*) AS checked_rows,
    SUM(mismatch_flag) AS mismatch_rows,
    CASE
        WHEN SUM(mismatch_flag) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks
GROUP BY dt, table_name
ORDER BY dt, table_name;


-- ============================================================
-- V07 设备频次分类及派生指标核验
-- ============================================================

-- 1. 根据DWS设备日访问次数重新进行分类
WITH classified AS (
    SELECT
        dt,
        visit_count,
        CASE
            WHEN visit_count = 1 THEN 'single'
            WHEN visit_count = 2 THEN 'double'
            WHEN visit_count >= 3 THEN 'multiple'
            ELSE 'invalid'
        END AS activity_level
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 2. 计算各日期、各频次类别的预期设备数及访问量
expected AS (
    SELECT
        dt,
        activity_level,
        COUNT(*) AS device_count,
        SUM(visit_count) AS visit_count
    FROM classified
    GROUP BY dt, activity_level
),

-- 3. 获取独立的每日设备总数及访问总量
daily AS (
    SELECT
        dt,
        active_device_count AS daily_device_count,
        visit_count AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 4. 读取ADS实际结果
ads AS (
    SELECT *
    FROM behavior.ads_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
),

-- 5. 按日期和频次类别进行双向对账
compared AS (
    SELECT
        COALESCE(a.dt, e.dt) AS dt,
        COALESCE(a.activity_level, e.activity_level) AS activity_level,
        a.device_count,
        a.visit_count,
        a.device_ratio,
        a.visit_ratio,
        a.avg_visits_per_device,
        e.device_count AS expected_device_count,
        e.visit_count AS expected_visit_count,
        CASE
            WHEN a.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND a.activity_level IN ('single', 'double', 'multiple')
             AND a.device_count = e.device_count
             AND a.visit_count = e.visit_count
             AND a.device_count > 0
             AND a.visit_count > 0
            THEN 0 ELSE 1
        END AS base_mismatch
    FROM ads a
    FULL OUTER JOIN expected e
        ON a.dt = e.dt
       AND a.activity_level = e.activity_level
),

-- 6. 核验三个派生指标
checks AS (
    SELECT
        c.*,
        CASE
            WHEN d.daily_device_count > 0
             AND d.daily_visit_count > 0
             AND c.device_count > 0

             AND c.device_ratio BETWEEN 0 AND 1
             AND ABS(c.device_ratio * d.daily_device_count
                     - c.device_count)
                 <= d.daily_device_count * 0.0000005

             AND c.visit_ratio BETWEEN 0 AND 1
             AND ABS(c.visit_ratio * d.daily_visit_count
                     - c.visit_count)
                 <= d.daily_visit_count * 0.0000005

             AND ABS(c.avg_visits_per_device * c.device_count
                     - c.visit_count)
                 <= c.device_count * 0.00005
            THEN 0 ELSE 1
        END AS derived_mismatch
    FROM compared c
    LEFT JOIN daily d
        ON c.dt = d.dt
)

-- 7. 输出每个日期及频次类别的核验结果
SELECT
    dt,
    activity_level,
    device_count,
    expected_device_count,
    visit_count,
    expected_visit_count,
    base_mismatch,
    derived_mismatch,
    CASE
        WHEN base_mismatch = 0 AND derived_mismatch = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks
ORDER BY dt, activity_level;


-- ============================================================
-- V07.2 七天设备日访问频次分布汇总
-- ============================================================

-- 1. 汇总七天各频次类别的设备日数量及访问量
WITH category_totals AS (
    SELECT
        activity_level,
        SUM(device_count) AS device_days,
        SUM(visit_count) AS total_visits
    FROM behavior.ads_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}' AND '${hivevar:end_date}'
    GROUP BY activity_level
)

-- 2. 基于汇总后的基础指标重新计算占比及平均值
SELECT
    activity_level,
    device_days,
    total_visits,
    CAST(
        CAST(device_days AS DOUBLE)
        / SUM(device_days) OVER ()
        AS DECIMAL(12,6)
    ) AS device_day_ratio,
    CAST(
        CAST(total_visits AS DOUBLE)
        / SUM(total_visits) OVER ()
        AS DECIMAL(12,6)
    ) AS visit_ratio,
    CAST(
        CAST(total_visits AS DOUBLE) / device_days
        AS DECIMAL(18,4)
    ) AS avg_visits_per_device_day
FROM category_totals
ORDER BY
    CASE activity_level
        WHEN 'single' THEN 1
        WHEN 'double' THEN 2
        WHEN 'multiple' THEN 3
        ELSE 4
    END;
