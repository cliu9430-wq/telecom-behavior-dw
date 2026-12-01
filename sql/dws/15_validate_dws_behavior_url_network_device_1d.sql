-- ============================================================
-- 任务名称：URL网络终端访问行为日级汇总表质量核验
-- 核验对象：behavior.dws_behavior_url_network_device_1d
-- 核验粒度：业务日期 + URL + 网络类型 + 终端类型
-- 核验参数：start_date、end_date
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- DQ01：数据规模及维度基数核验
SELECT
    dt,
    COUNT(*) AS total_rows,

    COUNT(DISTINCT url, type, device_type)
        AS distinct_grain_count,

    COUNT(DISTINCT url) AS url_count,
    COUNT(DISTINCT type) AS network_type_count,
    COUNT(DISTINCT device_type) AS device_type_count,

    SUM(visit_count) AS total_visits,

    MIN(visit_count) AS min_grain_visits,
    MAX(visit_count) AS max_grain_visits,
    ROUND(AVG(visit_count), 4) AS avg_grain_visits

FROM dws_behavior_url_network_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt
ORDER BY dt;


-- DQ02：业务粒度唯一性核验
SELECT
    dt,
    url,
    type,
    device_type,
    COUNT(*) AS duplicate_count
FROM dws_behavior_url_network_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt, url, type, device_type
HAVING COUNT(*) > 1;


-- DQ03：字段完整性及指标合法性核验
SELECT
    COUNT(*) AS invalid_record_count
FROM dws_behavior_url_network_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       url IS NULL
    OR TRIM(url) = ''

    OR type IS NULL
    OR type NOT IN ('4G', '5G', 'WIFI')

    OR device_type IS NULL
    OR device_type NOT IN ('pc', 'mobile')

    OR visit_count IS NULL
    OR active_device_count IS NULL
    OR distinct_ip_count IS NULL

    OR visit_count <= 0
    OR active_device_count <= 0
    OR distinct_ip_count <= 0
);


-- DQ04：去重指标合理性核验
SELECT
    dt,
    url,
    type,
    device_type,
    visit_count,
    active_device_count,
    distinct_ip_count
FROM dws_behavior_url_network_device_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       active_device_count > visit_count
    OR distinct_ip_count > visit_count
);


-- DQ05：DWD与DWS逐粒度指标一致性核验
WITH source_summary AS (
    SELECT
        dt,
        url,
        type,
        device_type,

        COUNT(*) AS visit_count,
        COUNT(DISTINCT device) AS active_device_count,
        COUNT(DISTINCT client_ip) AS distinct_ip_count

    FROM dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt, url, type, device_type
),
target_summary AS (
    SELECT *
    FROM dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
comparison AS (
    SELECT
        COALESCE(s.dt, t.dt) AS dt,
        COALESCE(s.url, t.url) AS url,
        COALESCE(s.type, t.type) AS type,
        COALESCE(s.device_type, t.device_type) AS device_type,

        CASE
            WHEN s.dt IS NULL THEN 'TARGET_ONLY'
            WHEN t.dt IS NULL THEN 'SOURCE_ONLY'
            ELSE 'MATCHED'
        END AS match_status,

        s.visit_count - t.visit_count
            AS visit_diff,

        s.active_device_count - t.active_device_count
            AS active_device_diff,

        s.distinct_ip_count - t.distinct_ip_count
            AS ip_diff,

        CASE
            WHEN s.dt IS NOT NULL
             AND t.dt IS NOT NULL

             AND (s.visit_count <=> t.visit_count)
             AND (s.active_device_count <=> t.active_device_count)
             AND (s.distinct_ip_count <=> t.distinct_ip_count)

            THEN 'PASS'
            ELSE 'FAIL'
        END AS check_status

    FROM source_summary s
    FULL OUTER JOIN target_summary t
        ON s.dt = t.dt
        AND s.url = t.url
        AND s.type = t.type
        AND s.device_type = t.device_type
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


-- DQ06：与DWS整体概况表一致性核验
WITH url_summary AS (
    SELECT
        dt,

        COUNT(DISTINCT url) AS distinct_url_count,

        SUM(visit_count) AS visit_count,

        SUM(CASE WHEN type = '4G'
            THEN visit_count ELSE 0 END)
            AS visit_4g_count,

        SUM(CASE WHEN type = '5G'
            THEN visit_count ELSE 0 END)
            AS visit_5g_count,

        SUM(CASE WHEN type = 'WIFI'
            THEN visit_count ELSE 0 END)
            AS visit_wifi_count,

        SUM(CASE WHEN device_type = 'pc'
            THEN visit_count ELSE 0 END)
            AS visit_pc_count,

        SUM(CASE WHEN device_type = 'mobile'
            THEN visit_count ELSE 0 END)
            AS visit_mobile_count

    FROM dws_behavior_url_network_device_1d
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
    COALESCE(u.dt, o.dt) AS dt,

    u.distinct_url_count - o.distinct_url_count
        AS distinct_url_diff,

    u.visit_count - o.visit_count
        AS visit_diff,

    u.visit_4g_count - o.visit_4g_count
        AS visit_4g_diff,

    u.visit_5g_count - o.visit_5g_count
        AS visit_5g_diff,

    u.visit_wifi_count - o.visit_wifi_count
        AS visit_wifi_diff,

    u.visit_pc_count - o.visit_pc_count
        AS visit_pc_diff,

    u.visit_mobile_count - o.visit_mobile_count
        AS visit_mobile_diff,

    CASE
        WHEN u.dt IS NOT NULL
         AND o.dt IS NOT NULL

         AND (u.distinct_url_count <=> o.distinct_url_count)
         AND (u.visit_count <=> o.visit_count)
         AND (u.visit_4g_count <=> o.visit_4g_count)
         AND (u.visit_5g_count <=> o.visit_5g_count)
         AND (u.visit_wifi_count <=> o.visit_wifi_count)
         AND (u.visit_pc_count <=> o.visit_pc_count)
         AND (u.visit_mobile_count <=> o.visit_mobile_count)

        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM url_summary u
FULL OUTER JOIN overview_summary o
    ON u.dt = o.dt
ORDER BY dt;


-- DQ07：DIM URL维度关联覆盖率核验
WITH url_keys AS (
    SELECT DISTINCT
        dt,
        url
    FROM dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
dim_keys AS (
    SELECT DISTINCT
        url
    FROM dim_url
)
SELECT
    u.dt,
    COUNT(*) AS total_url_count,

    SUM(CASE WHEN d.url IS NOT NULL
        THEN 1 ELSE 0 END) AS matched_url_count,

    SUM(CASE WHEN d.url IS NULL
        THEN 1 ELSE 0 END) AS unmatched_url_count,

    ROUND(
        SUM(CASE WHEN d.url IS NOT NULL
            THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    ) AS coverage_ratio_pct,

    CASE
        WHEN SUM(CASE WHEN d.url IS NULL
            THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM url_keys u
LEFT JOIN dim_keys d
    ON u.url = d.url
GROUP BY u.dt
ORDER BY u.dt;


-- DQ08：DIM关联前后记录数及访问量守恒核验
WITH before_join AS (
    SELECT
        dt,
        COUNT(*) AS total_rows,
        SUM(visit_count) AS total_visits
    FROM dws_behavior_url_network_device_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),
after_join AS (
    SELECT
        u.dt,
        COUNT(*) AS total_rows,
        SUM(u.visit_count) AS total_visits,

        SUM(CASE
            WHEN d.host IS NULL OR TRIM(d.host) = ''
            THEN 1 ELSE 0
        END) AS invalid_host_count,

        SUM(CASE
            WHEN d.url_path IS NULL OR TRIM(d.url_path) = ''
            THEN 1 ELSE 0
        END) AS invalid_path_count

    FROM dws_behavior_url_network_device_1d u
    LEFT JOIN dim_url d
        ON u.url = d.url
    WHERE u.dt BETWEEN '${hivevar:start_date}'
                   AND '${hivevar:end_date}'
    GROUP BY u.dt
)
SELECT
    COALESCE(b.dt, a.dt) AS dt,

    b.total_rows AS before_rows,
    a.total_rows AS after_rows,
    a.total_rows - b.total_rows AS row_diff,

    b.total_visits AS before_visits,
    a.total_visits AS after_visits,
    a.total_visits - b.total_visits AS visit_diff,

    a.invalid_host_count,
    a.invalid_path_count,

    CASE
        WHEN b.dt IS NOT NULL
         AND a.dt IS NOT NULL

         AND (b.total_rows <=> a.total_rows)
         AND (b.total_visits <=> a.total_visits)

         AND a.invalid_host_count = 0
         AND a.invalid_path_count = 0

        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM before_join b
FULL OUTER JOIN after_join a
    ON b.dt = a.dt
ORDER BY dt;




