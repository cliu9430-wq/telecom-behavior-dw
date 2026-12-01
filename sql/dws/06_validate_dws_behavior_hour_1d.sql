-- ============================================================
-- 核验对象：dws_behavior_hour_1d
-- 核验范围：指定起止业务日期
-- 核验参数：start_date、end_date
-- 业务时区：Asia/Shanghai
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;

-- 规避时间函数与聚合计算的兼容性问题
SET hive.vectorized.execution.enabled=false;
SET hive.vectorized.execution.reduce.enabled=false;

-- DQ01：每日数据规模及时间覆盖核验
SELECT
    dt,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT event_hour) AS distinct_hours,
    MIN(event_hour) AS min_hour,
    MAX(event_hour) AS max_hour,
    SUM(visit_count) AS total_visit_count
FROM dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt
ORDER BY dt;


-- DQ02：业务日期 + 小时粒度唯一性核验
SELECT
    dt,
    event_hour,
    COUNT(*) AS row_count
FROM dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt, event_hour
HAVING COUNT(*) <> 1;


-- DQ03：小时维度及指标有效性核验
SELECT
    COUNT(*) AS invalid_row_count
FROM dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
  AND (
       event_hour IS NULL
       OR event_hour NOT BETWEEN 0 AND 23

       OR visit_count IS NULL
       OR active_device_count IS NULL
       OR distinct_url_count IS NULL
       OR distinct_ip_count IS NULL
       OR visit_4g_count IS NULL
       OR visit_5g_count IS NULL
       OR visit_wifi_count IS NULL
       OR visit_pc_count IS NULL
       OR visit_mobile_count IS NULL

       OR visit_count <= 0
       OR active_device_count < 0
       OR distinct_url_count < 0
       OR distinct_ip_count < 0
       OR visit_4g_count < 0
       OR visit_5g_count < 0
       OR visit_wifi_count < 0
       OR visit_pc_count < 0
       OR visit_mobile_count < 0
  );


-- DQ04：小时内去重指标合理性核验
SELECT
    dt,
    event_hour,
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count
FROM dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
  AND (
       active_device_count > visit_count
       OR distinct_url_count > visit_count
       OR distinct_ip_count > visit_count
  );


-- DQ05：小时内分类访问量守恒核验
SELECT
    dt,
    event_hour,
    visit_count,

    visit_count - (
        visit_4g_count
        + visit_5g_count
        + visit_wifi_count
    ) AS network_count_diff,

    visit_count - (
        visit_pc_count
        + visit_mobile_count
    ) AS device_type_count_diff

FROM dws_behavior_hour_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
ORDER BY dt, event_hour;


-- DQ06：独立计算小时维度及源目标全指标对账
-- 当前业务日期采用固定UTC+8偏移
-- 使用整数运算避免与ETL共享时间函数计算逻辑
WITH source_base AS (
    SELECT
        dt,
        CAST(
            PMOD((ts DIV 3600000) + 8, 24)
            AS TINYINT
        ) AS event_hour,
        device,
        url,
        client_ip,
        type,
        device_type
    FROM dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),

source_metrics AS (
    SELECT
        dt,
        event_hour,
        COUNT(*) AS visit_count,
        COUNT(DISTINCT device) AS active_device_count,
        COUNT(DISTINCT url) AS distinct_url_count,
        COUNT(DISTINCT client_ip) AS distinct_ip_count,

        COUNT(CASE WHEN type = '4G' THEN 1 END)
            AS visit_4g_count,

        COUNT(CASE WHEN type = '5G' THEN 1 END)
            AS visit_5g_count,

        COUNT(CASE WHEN type = 'WIFI' THEN 1 END)
            AS visit_wifi_count,

        COUNT(CASE WHEN device_type = 'pc' THEN 1 END)
            AS visit_pc_count,

        COUNT(CASE WHEN device_type = 'mobile' THEN 1 END)
            AS visit_mobile_count

    FROM source_base
    GROUP BY dt, event_hour
),

target_metrics AS (
    SELECT *
    FROM dws_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
)

SELECT
    COALESCE(s.dt, t.dt) AS dt,
    COALESCE(s.event_hour, t.event_hour) AS event_hour,

    CASE
        WHEN s.dt IS NULL THEN 'TARGET_ONLY'
        WHEN t.dt IS NULL THEN 'SOURCE_ONLY'
        ELSE 'MATCHED'
    END AS match_status,

    s.visit_count - t.visit_count
        AS visit_count_diff,

    s.active_device_count - t.active_device_count
        AS active_device_count_diff,

    s.distinct_url_count - t.distinct_url_count
        AS distinct_url_count_diff,

    s.distinct_ip_count - t.distinct_ip_count
        AS distinct_ip_count_diff,

    s.visit_4g_count - t.visit_4g_count
        AS visit_4g_count_diff,

    s.visit_5g_count - t.visit_5g_count
        AS visit_5g_count_diff,

    s.visit_wifi_count - t.visit_wifi_count
        AS visit_wifi_count_diff,

    s.visit_pc_count - t.visit_pc_count
        AS visit_pc_count_diff,

    s.visit_mobile_count - t.visit_mobile_count
        AS visit_mobile_count_diff,

    CASE
        WHEN s.dt IS NULL OR t.dt IS NULL THEN 'FAIL'

        WHEN (s.visit_count <=> t.visit_count)
         AND (s.active_device_count <=> t.active_device_count)
         AND (s.distinct_url_count <=> t.distinct_url_count)
         AND (s.distinct_ip_count <=> t.distinct_ip_count)
         AND (s.visit_4g_count <=> t.visit_4g_count)
         AND (s.visit_5g_count <=> t.visit_5g_count)
         AND (s.visit_wifi_count <=> t.visit_wifi_count)
         AND (s.visit_pc_count <=> t.visit_pc_count)
         AND (s.visit_mobile_count <=> t.visit_mobile_count)
        THEN 'PASS'

        ELSE 'FAIL'
    END AS validation_status

FROM source_metrics s
FULL OUTER JOIN target_metrics t
    ON s.dt = t.dt
   AND s.event_hour = t.event_hour

ORDER BY dt, event_hour;


-- DQ07：DWS小时趋势表与整体概况表一致性核验
-- 仅比较具有可加性的6项基础度量
WITH hour_metrics AS (
    SELECT
        dt,
        SUM(visit_count) AS visit_count,
        SUM(visit_4g_count) AS visit_4g_count,
        SUM(visit_5g_count) AS visit_5g_count,
        SUM(visit_wifi_count) AS visit_wifi_count,
        SUM(visit_pc_count) AS visit_pc_count,
        SUM(visit_mobile_count) AS visit_mobile_count
    FROM dws_behavior_hour_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

overview_metrics AS (
    SELECT *
    FROM dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
)

SELECT
    COALESCE(h.dt, o.dt) AS dt,

    h.visit_count - o.visit_count
        AS visit_count_diff,

    h.visit_4g_count - o.visit_4g_count
        AS visit_4g_count_diff,

    h.visit_5g_count - o.visit_5g_count
        AS visit_5g_count_diff,

    h.visit_wifi_count - o.visit_wifi_count
        AS visit_wifi_count_diff,

    h.visit_pc_count - o.visit_pc_count
        AS visit_pc_count_diff,

    h.visit_mobile_count - o.visit_mobile_count
        AS visit_mobile_count_diff,

    CASE
        WHEN h.dt IS NULL OR o.dt IS NULL THEN 'FAIL'

        WHEN (h.visit_count <=> o.visit_count)
         AND (h.visit_4g_count <=> o.visit_4g_count)
         AND (h.visit_5g_count <=> o.visit_5g_count)
         AND (h.visit_wifi_count <=> o.visit_wifi_count)
         AND (h.visit_pc_count <=> o.visit_pc_count)
         AND (h.visit_mobile_count <=> o.visit_mobile_count)
        THEN 'PASS'

        ELSE 'FAIL'
    END AS validation_status

FROM hour_metrics h
FULL OUTER JOIN overview_metrics o
    ON h.dt = o.dt

ORDER BY dt;