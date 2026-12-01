-- ============================================================
-- 核验对象：dws_behavior_overview_1d
-- 核验范围：指定起止业务日期
-- 核验参数：start_date、end_date
-- ============================================================

USE behavior;
SET hive.execution.engine=spark;

-- DQ01：分区及数据规模核验
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT dt) AS distinct_dates,
    MIN(dt) AS min_date,
    MAX(dt) AS max_date,
    SUM(visit_count) AS total_visit_count
FROM dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- DQ02：业务日期粒度唯一性核验
SELECT
    dt,
    COUNT(*) AS row_count
FROM dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt
HAVING COUNT(*) <> 1;


-- DQ03：指标完整性及非负性核验
SELECT
    COUNT(*) AS invalid_row_count
FROM dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
  AND (
       visit_count IS NULL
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


-- DQ04：去重指标与总访问量的逻辑关系
SELECT
    dt,
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count
FROM dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
  AND (
       active_device_count > visit_count
       OR distinct_url_count > visit_count
       OR distinct_ip_count > visit_count
  );


-- DQ05：网络类型及设备类型访问量守恒核验
SELECT
    dt,
    visit_count,

    visit_4g_count
        + visit_5g_count
        + visit_wifi_count AS network_visit_count,

    visit_pc_count
        + visit_mobile_count AS device_type_visit_count,

    visit_count - (
        visit_4g_count
        + visit_5g_count
        + visit_wifi_count
    ) AS network_count_diff,

    visit_count - (
        visit_pc_count
        + visit_mobile_count
    ) AS device_type_count_diff

FROM dws_behavior_overview_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}';


-- DQ06：DWD与DWS全指标对账
WITH source_metrics AS (
    SELECT
        dt,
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

    FROM dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),

target_metrics AS (
    SELECT *
    FROM dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
)

SELECT
    COALESCE(s.dt, t.dt) AS dt,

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

ORDER BY dt;