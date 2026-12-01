-- ============================================================
-- 任务名称：设备活跃行为日级汇总表质量核验
-- 核验对象：behavior.dws_behavior_device_1d
-- 核验粒度：业务日期 + 设备ID
-- 核验参数：start_date、end_date
-- ============================================================

USE behavior;
SET hive.execution.engine=spark;


-- DQ01：数据规模及设备基数核验
SELECT
    dt,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT device) AS distinct_devices,
    SUM(visit_count) AS total_visits,
    MIN(visit_count) AS min_device_visits,
    MAX(visit_count) AS max_device_visits,
    ROUND(AVG(visit_count), 4) AS avg_device_visits
FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt
ORDER BY dt;


-- DQ02：业务粒度唯一性核验
SELECT
    dt,
    device,
    COUNT(*) AS duplicate_count
FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt, device
HAVING COUNT(*) > 1;


-- DQ03：字段完整性及指标合法性核验
SELECT
    COUNT(*) AS invalid_record_count
FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       device IS NULL
    OR TRIM(device) = ''

    OR visit_count IS NULL
    OR distinct_url_count IS NULL
    OR distinct_ip_count IS NULL
    OR visit_4g_count IS NULL
    OR visit_5g_count IS NULL
    OR visit_wifi_count IS NULL
    OR visit_pc_count IS NULL
    OR visit_mobile_count IS NULL
    OR first_visit_ts IS NULL
    OR last_visit_ts IS NULL

    OR visit_count <= 0
    OR distinct_url_count <= 0
    OR distinct_ip_count <= 0
    OR visit_4g_count < 0
    OR visit_5g_count < 0
    OR visit_wifi_count < 0
    OR visit_pc_count < 0
    OR visit_mobile_count < 0
    OR first_visit_ts <= 0
    OR last_visit_ts <= 0
);


-- DQ04：去重指标合理性核验
SELECT
    dt,
    device,
    visit_count,
    distinct_url_count,
    distinct_ip_count
FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       distinct_url_count > visit_count
    OR distinct_ip_count > visit_count
);


-- DQ05：分类访问量守恒核验
SELECT
    dt,
    device,
    visit_count,

    visit_count
        - visit_4g_count
        - visit_5g_count
        - visit_wifi_count AS network_diff,

    visit_count
        - visit_pc_count
        - visit_mobile_count AS device_type_diff

FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       visit_count <>
           visit_4g_count + visit_5g_count + visit_wifi_count

    OR visit_count <>
           visit_pc_count + visit_mobile_count
);


-- DQ06：访问时间边界合理性核验
SELECT
    dt,
    device,
    visit_count,
    first_visit_ts,
    last_visit_ts,
    last_visit_ts - first_visit_ts AS duration_ms
FROM dws_behavior_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       first_visit_ts > last_visit_ts

    OR (
        visit_count = 1
        AND first_visit_ts <> last_visit_ts
    )

    OR last_visit_ts - first_visit_ts >= 86400000
);


-- DQ07：DWD与DWS逐设备指标一致性核验
WITH source_summary AS (
    SELECT
        dt,
        device,
        COUNT(*) AS visit_count,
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
            AS visit_mobile_count,

        MIN(ts) AS first_visit_ts,
        MAX(ts) AS last_visit_ts

    FROM dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt, device
),
target_summary AS (
    SELECT *
    FROM dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
comparison AS (
    SELECT
        COALESCE(s.dt, t.dt) AS dt,
        COALESCE(s.device, t.device) AS device,

        CASE
            WHEN s.dt IS NULL THEN 'TARGET_ONLY'
            WHEN t.dt IS NULL THEN 'SOURCE_ONLY'
            ELSE 'MATCHED'
        END AS match_status,

        s.visit_count - t.visit_count
            AS visit_diff,

        s.distinct_url_count - t.distinct_url_count
            AS url_diff,

        s.distinct_ip_count - t.distinct_ip_count
            AS ip_diff,

        s.visit_4g_count - t.visit_4g_count
            AS visit_4g_diff,

        s.visit_5g_count - t.visit_5g_count
            AS visit_5g_diff,

        s.visit_wifi_count - t.visit_wifi_count
            AS visit_wifi_diff,

        s.visit_pc_count - t.visit_pc_count
            AS visit_pc_diff,

        s.visit_mobile_count - t.visit_mobile_count
            AS visit_mobile_diff,

        s.first_visit_ts - t.first_visit_ts
            AS first_ts_diff,

        s.last_visit_ts - t.last_visit_ts
            AS last_ts_diff,

        CASE
            WHEN s.dt IS NOT NULL
             AND t.dt IS NOT NULL

             AND (s.visit_count <=> t.visit_count)
             AND (s.distinct_url_count <=> t.distinct_url_count)
             AND (s.distinct_ip_count <=> t.distinct_ip_count)
             AND (s.visit_4g_count <=> t.visit_4g_count)
             AND (s.visit_5g_count <=> t.visit_5g_count)
             AND (s.visit_wifi_count <=> t.visit_wifi_count)
             AND (s.visit_pc_count <=> t.visit_pc_count)
             AND (s.visit_mobile_count <=> t.visit_mobile_count)
             AND (s.first_visit_ts <=> t.first_visit_ts)
             AND (s.last_visit_ts <=> t.last_visit_ts)

            THEN 'PASS'
            ELSE 'FAIL'
        END AS check_status

    FROM source_summary s
    FULL OUTER JOIN target_summary t
        ON s.dt = t.dt
        AND s.device = t.device
)
SELECT
    dt,
    COUNT(*) AS checked_records,

    SUM(CASE WHEN match_status = 'MATCHED'
        THEN 1 ELSE 0 END) AS matched_records,

    SUM(CASE WHEN match_status = 'SOURCE_ONLY'
        THEN 1 ELSE 0 END) AS source_only_records,

    SUM(CASE WHEN match_status = 'TARGET_ONLY'
        THEN 1 ELSE 0 END) AS target_only_records,

    SUM(CASE WHEN check_status = 'PASS'
        THEN 1 ELSE 0 END) AS passed_records,

    SUM(CASE WHEN check_status = 'FAIL'
        THEN 1 ELSE 0 END) AS failed_records,

    CASE
        WHEN SUM(CASE WHEN check_status = 'FAIL'
            THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM comparison
GROUP BY dt
ORDER BY dt;


-- DQ08：与DWS整体概况表一致性核验
WITH device_summary AS (
    SELECT
        dt,
        COUNT(DISTINCT device) AS active_device_count,
        SUM(visit_count) AS visit_count,
        SUM(visit_4g_count) AS visit_4g_count,
        SUM(visit_5g_count) AS visit_5g_count,
        SUM(visit_wifi_count) AS visit_wifi_count,
        SUM(visit_pc_count) AS visit_pc_count,
        SUM(visit_mobile_count) AS visit_mobile_count
    FROM dws_behavior_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),
overview_summary AS (
    SELECT *
    FROM dws_behavior_overview_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
)
SELECT
    COALESCE(d.dt, o.dt) AS dt,

    d.active_device_count - o.active_device_count
        AS active_device_diff,

    d.visit_count - o.visit_count
        AS visit_diff,

    d.visit_4g_count - o.visit_4g_count
        AS visit_4g_diff,

    d.visit_5g_count - o.visit_5g_count
        AS visit_5g_diff,

    d.visit_wifi_count - o.visit_wifi_count
        AS visit_wifi_diff,

    d.visit_pc_count - o.visit_pc_count
        AS visit_pc_diff,

    d.visit_mobile_count - o.visit_mobile_count
        AS visit_mobile_diff,

    CASE
        WHEN d.dt IS NOT NULL
         AND o.dt IS NOT NULL

         AND (d.active_device_count <=> o.active_device_count)
         AND (d.visit_count <=> o.visit_count)
         AND (d.visit_4g_count <=> o.visit_4g_count)
         AND (d.visit_5g_count <=> o.visit_5g_count)
         AND (d.visit_wifi_count <=> o.visit_wifi_count)
         AND (d.visit_pc_count <=> o.visit_pc_count)
         AND (d.visit_mobile_count <=> o.visit_mobile_count)

        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM device_summary d
FULL OUTER JOIN overview_summary o
    ON d.dt = o.dt
ORDER BY dt;


