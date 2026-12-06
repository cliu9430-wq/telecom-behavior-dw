-- ============================================================
-- 文件名称：16_validate_dws_cross_table.sql
-- 功能说明：DWS 层跨表指标一致性核验
-- 数据来源：DWD 明细表及五张 DWS 公共汇总表
-- 核验粒度：业务日期
-- 核验范围：固定实验日期2026-11-02至2026-11-08
-- ============================================================

-- V02及后续分项使用以下固定范围，须与V01的日期集合一致。
SET hive.variable.substitute=true;
SET hivevar:start_date=2026-11-02;
SET hivevar:end_date=2026-11-08;


-- ============================================================
-- V01：访问总量守恒核验
-- 核验目标：
--   DWD 每日访问记录数应与五张 DWS 表的每日访问总量一致
-- 预期结果：
--   每个业务日期各表访问总量一致，validate_result 为 PASS
--   日期缺失时保留该日，输出已观测来源及覆盖状态并标记为 FAIL
--   后续分项结果需结合本项的日期覆盖状态判断
-- ============================================================

-- 使用固定七天实验日期，V01可独立执行，无需设置日期变量。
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
daily_metrics AS (

    -- DWD：直接统计访问明细记录数
    SELECT
        dt,
        'dwd' AS source_table,
        COUNT(*) AS visit_count
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    -- DWS：整体概况表
    SELECT
        dt,
        'overview',
        SUM(visit_count)
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    -- DWS：小时汇总表
    SELECT
        dt,
        'hour',
        SUM(visit_count)
    FROM behavior.dws_behavior_hour_1d
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    -- DWS：设备汇总表
    SELECT
        dt,
        'device',
        SUM(visit_count)
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    -- DWS：地域网络汇总表
    SELECT
        dt,
        'area_network',
        SUM(visit_count)
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt

    UNION ALL

    -- DWS：URL 网络终端汇总表
    SELECT
        dt,
        'url_network_device',
        SUM(visit_count)
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '2026-11-02'
                 AND '2026-11-08'
    GROUP BY dt
),

-- 将不同来源的纵向统计结果转换为横向对比结果
daily_comparison AS (
    SELECT
        dt,
        MAX(CASE WHEN source_table = 'dwd'
                 THEN visit_count END) AS dwd_visits,
        MAX(CASE WHEN source_table = 'overview'
                 THEN visit_count END) AS overview_visits,
        MAX(CASE WHEN source_table = 'hour'
                 THEN visit_count END) AS hour_visits,
        MAX(CASE WHEN source_table = 'device'
                 THEN visit_count END) AS device_visits,
        MAX(CASE WHEN source_table = 'area_network'
                 THEN visit_count END) AS area_network_visits,
        MAX(CASE WHEN source_table = 'url_network_device'
                 THEN visit_count END) AS url_network_device_visits,
        SORT_ARRAY(COLLECT_SET(source_table)) AS observed_sources
    FROM daily_metrics
    GROUP BY dt
)

-- 以 DWD 为基准进行一致性判断
SELECT
    e.dt,
    dwd_visits,
    overview_visits,
    hour_visits,
    device_visits,
    area_network_visits,
    url_network_device_visits,
    CASE
        WHEN SIZE(c.observed_sources) = 6
         AND dwd_visits > 0
         AND dwd_visits = overview_visits
         AND dwd_visits = hour_visits
         AND dwd_visits = device_visits
         AND dwd_visits = area_network_visits
         AND dwd_visits = url_network_device_visits
        THEN 'PASS'
        ELSE 'FAIL'
    END AS validate_result,
    c.observed_sources,
    CASE
        WHEN c.dt IS NULL THEN 'ALL_MISSING'
        WHEN SIZE(c.observed_sources) < 6 THEN 'PARTIAL_MISSING'
        ELSE 'COMPLETE'
    END AS date_coverage
FROM expected_dates e
LEFT JOIN daily_comparison c ON e.dt = c.dt
ORDER BY e.dt;


-- ============================================================
-- V02：网络类型访问量守恒核验
-- V03：终端类型访问量守恒核验
-- 执行前置条件：V01覆盖全部预期日期，且每个日期均为COMPLETE和PASS。
--
-- 核验目标：
--   验证不同聚合粒度及指标存储方式下，
--   4G、5G、WIFI、PC、移动端访问量是否一致
--
-- 核验粒度：业务日期 + 指标名称
-- 核验基准：DWD 明细表
-- 预期结果：所有 validate_result 均为 PASS
-- ============================================================

WITH daily_metrics AS (

    -- DWD：根据原始维度字段重新计算指标
    SELECT
        dt,
        'dwd' AS source_table,
        SUM(CASE WHEN type = '4G'
                 THEN 1 ELSE 0 END) AS visit_4g_count,
        SUM(CASE WHEN type = '5G'
                 THEN 1 ELSE 0 END) AS visit_5g_count,
        SUM(CASE WHEN type = 'WIFI'
                 THEN 1 ELSE 0 END) AS visit_wifi_count,
        SUM(CASE WHEN device_type = 'pc'
                 THEN 1 ELSE 0 END) AS visit_pc_count,
        SUM(CASE WHEN device_type = 'mobile'
                 THEN 1 ELSE 0 END) AS visit_mobile_count
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    -- DWS 整体概况表：汇总已存储指标
    SELECT
        dt,
        'overview',
        SUM(visit_4g_count),
        SUM(visit_5g_count),
        SUM(visit_wifi_count),
        SUM(visit_pc_count),
        SUM(visit_mobile_count)
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    -- DWS 小时表：跨小时累加可加性指标
    SELECT
        dt,
        'hour',
        SUM(visit_4g_count),
        SUM(visit_5g_count),
        SUM(visit_wifi_count),
        SUM(visit_pc_count),
        SUM(visit_mobile_count)
    FROM behavior.dws_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    -- DWS 设备表：跨设备累加可加性指标
    SELECT
        dt,
        'device',
        SUM(visit_4g_count),
        SUM(visit_5g_count),
        SUM(visit_wifi_count),
        SUM(visit_pc_count),
        SUM(visit_mobile_count)
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    -- DWS 地域网络表：
    -- 网络指标通过维度重建，终端指标直接累加
    SELECT
        dt,
        'area_network',
        SUM(CASE WHEN type = '4G'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = '5G'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = 'WIFI'
                 THEN visit_count ELSE 0 END),
        SUM(visit_pc_count),
        SUM(visit_mobile_count)
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt

    UNION ALL

    -- DWS URL 网络终端表：
    -- 网络及终端指标均通过维度重建
    SELECT
        dt,
        'url_network_device',
        SUM(CASE WHEN type = '4G'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = '5G'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN type = 'WIFI'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN device_type = 'pc'
                 THEN visit_count ELSE 0 END),
        SUM(CASE WHEN device_type = 'mobile'
                 THEN visit_count ELSE 0 END)
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

-- 将五个指标字段转换为五条指标记录
metric_long AS (
    SELECT
        dt,
        source_table,
        metric_name,
        metric_value
    FROM daily_metrics
    LATERAL VIEW STACK(
        5,
        'visit_4g_count',     visit_4g_count,
        'visit_5g_count',     visit_5g_count,
        'visit_wifi_count',   visit_wifi_count,
        'visit_pc_count',     visit_pc_count,
        'visit_mobile_count', visit_mobile_count
    ) s AS metric_name, metric_value
),

-- 将六个数据来源转换为横向对比字段
daily_comparison AS (
    SELECT
        dt,
        metric_name,
        MAX(CASE WHEN source_table = 'dwd'
                 THEN metric_value END) AS dwd_value,
        MAX(CASE WHEN source_table = 'overview'
                 THEN metric_value END) AS overview_value,
        MAX(CASE WHEN source_table = 'hour'
                 THEN metric_value END) AS hour_value,
        MAX(CASE WHEN source_table = 'device'
                 THEN metric_value END) AS device_value,
        MAX(CASE WHEN source_table = 'area_network'
                 THEN metric_value END) AS area_network_value,
        MAX(CASE WHEN source_table = 'url_network_device'
                 THEN metric_value END) AS url_network_device_value
    FROM metric_long
    GROUP BY dt, metric_name
)

-- 逐日、逐指标进行一致性判断
SELECT
    dt,
    CASE
        WHEN metric_name IN (
            'visit_4g_count',
            'visit_5g_count',
            'visit_wifi_count'
        ) THEN 'V02'
        ELSE 'V03'
    END AS validate_id,
    metric_name,
    dwd_value,
    overview_value,
    hour_value,
    device_value,
    area_network_value,
    url_network_device_value,
    CASE
        WHEN dwd_value >= 0
         AND dwd_value = overview_value
         AND dwd_value = hour_value
         AND dwd_value = device_value
         AND dwd_value = area_network_value
         AND dwd_value = url_network_device_value
        THEN 'PASS'
        ELSE 'FAIL'
    END AS validate_result
FROM daily_comparison
ORDER BY dt, validate_id, metric_name;


-- ============================================================
-- V04：日级去重指标一致性核验
--
-- 核验目标：
--   1. 验证日活跃设备数一致性
--   2. 验证日去重URL数一致性
--   3. 验证日去重IP数一致性
--
-- 设计原则：
--   非可加性指标不能直接跨分组累加
--   应基于原始维度键重新计算去重数量
--
-- 核验粒度：业务日期
-- 核验基准：DWD 明细表
-- ============================================================

WITH dwd_daily AS (

    -- DWD：直接从明细记录重新计算日级去重指标
    SELECT
        dt,
        COUNT(DISTINCT device) AS active_device_count,
        COUNT(DISTINCT url) AS distinct_url_count,
        COUNT(DISTINCT client_ip) AS distinct_ip_count
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

overview_daily AS (

    -- DWS 概况表：直接读取日级去重指标
    SELECT
        dt,
        active_device_count,
        distinct_url_count,
        distinct_ip_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),

device_daily AS (

    -- DWS 设备表：基于设备ID重新计算活跃设备数
    SELECT
        dt,
        COUNT(DISTINCT device) AS active_device_count
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

url_daily AS (

    -- DWS URL网络终端表：
    -- 消除不同网络、终端分组之间的URL重复
    SELECT
        dt,
        COUNT(DISTINCT url) AS distinct_url_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
)

SELECT
    d.dt,

    -- V04-01、V04-02：活跃设备数
    d.active_device_count AS dwd_device_count,
    o.active_device_count AS overview_device_count,
    e.active_device_count AS dws_device_count,

    CASE
        WHEN d.active_device_count = o.active_device_count
         AND d.active_device_count = e.active_device_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS device_validate_result,

    -- V04-03、V04-04：去重URL数
    d.distinct_url_count AS dwd_url_count,
    o.distinct_url_count AS overview_url_count,
    u.distinct_url_count AS dws_url_count,

    CASE
        WHEN d.distinct_url_count = o.distinct_url_count
         AND d.distinct_url_count = u.distinct_url_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS url_validate_result,

    -- V04-05：去重IP数
    d.distinct_ip_count AS dwd_ip_count,
    o.distinct_ip_count AS overview_ip_count,

    CASE
        WHEN d.distinct_ip_count = o.distinct_ip_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS ip_validate_result

FROM dwd_daily d

LEFT JOIN overview_daily o
    ON d.dt = o.dt

LEFT JOIN device_daily e
    ON d.dt = e.dt

LEFT JOIN url_daily u
    ON d.dt = u.dt

ORDER BY d.dt;


-- ============================================================
-- V05-01、V05-02：日级访问时间边界一致性核验
--
-- 核验目标：
--   DWD每日最早、最晚事件时间
--   与DWS设备表重新聚合后的时间边界一致
--
-- 核验粒度：业务日期
-- 预期结果：全部PASS
-- ============================================================

WITH dwd_daily AS (
    SELECT
        dt,
        MIN(ts) AS first_visit_ts,
        MAX(ts) AS last_visit_ts
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

device_daily AS (
    SELECT
        dt,
        MIN(first_visit_ts) AS first_visit_ts,
        MAX(last_visit_ts) AS last_visit_ts
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
)

SELECT
    d.dt,

    -- V05-01：首次访问时间
    d.first_visit_ts AS dwd_first_visit_ts,
    e.first_visit_ts AS dws_first_visit_ts,

    CASE
        WHEN d.first_visit_ts = e.first_visit_ts
        THEN 'PASS'
        ELSE 'FAIL'
    END AS first_ts_validate_result,

    -- V05-02：末次访问时间
    d.last_visit_ts AS dwd_last_visit_ts,
    e.last_visit_ts AS dws_last_visit_ts,

    CASE
        WHEN d.last_visit_ts = e.last_visit_ts
        THEN 'PASS'
        ELSE 'FAIL'
    END AS last_ts_validate_result

FROM dwd_daily d

LEFT JOIN device_daily e
    ON d.dt = e.dt

ORDER BY d.dt;


-- ============================================================
-- V05-03、V05-04：设备粒度访问时间边界一致性核验
--
-- 核验目标：
--   逐一验证每个设备每日首次、末次访问时间
--   同时检查DWD与DWS之间的设备聚合键覆盖情况
--
-- 核验粒度：业务日期 + 设备ID
-- 输出粒度：业务日期
-- 预期结果：异常数量全部为0，核验结果全部PASS
-- ============================================================

WITH dwd_device AS (

    -- 从DWD重新计算设备日级时间边界
    SELECT
        dt,
        device,
        MIN(ts) AS first_visit_ts,
        MAX(ts) AS last_visit_ts
    FROM behavior.dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt, device
),

dws_device AS (

    -- 读取DWS已经计算好的时间指标
    SELECT
        dt,
        device,
        first_visit_ts,
        last_visit_ts
    FROM behavior.dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),

device_comparison AS (

    -- 双向检查设备聚合键及时间指标
    SELECT
        COALESCE(d.dt, e.dt) AS dt,

        CASE
            WHEN d.dt IS NULL THEN 1
            ELSE 0
        END AS extra_device_flag,

        CASE
            WHEN e.dt IS NULL THEN 1
            ELSE 0
        END AS missing_device_flag,

        CASE
            WHEN d.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND (
                 d.first_visit_ts IS NULL
                 OR e.first_visit_ts IS NULL
                 OR d.first_visit_ts <> e.first_visit_ts
             )
            THEN 1
            ELSE 0
        END AS first_ts_error_flag,

        CASE
            WHEN d.dt IS NOT NULL
             AND e.dt IS NOT NULL
             AND (
                 d.last_visit_ts IS NULL
                 OR e.last_visit_ts IS NULL
                 OR d.last_visit_ts <> e.last_visit_ts
             )
            THEN 1
            ELSE 0
        END AS last_ts_error_flag

    FROM dwd_device d

    FULL OUTER JOIN dws_device e
        ON d.dt = e.dt
       AND d.device = e.device
),

daily_validation AS (

    -- 按日期汇总异常数量
    SELECT
        dt,
        COUNT(*) AS checked_device_count,
        SUM(extra_device_flag) AS extra_device_count,
        SUM(missing_device_flag) AS missing_device_count,
        SUM(first_ts_error_flag) AS first_ts_error_count,
        SUM(last_ts_error_flag) AS last_ts_error_count
    FROM device_comparison
    GROUP BY dt
)

SELECT
    dt,
    checked_device_count,
    extra_device_count,
    missing_device_count,
    first_ts_error_count,
    last_ts_error_count,

    CASE
        WHEN checked_device_count > 0
         AND extra_device_count = 0
         AND missing_device_count = 0
         AND first_ts_error_count = 0
         AND last_ts_error_count = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS validate_result

FROM daily_validation
ORDER BY dt;
