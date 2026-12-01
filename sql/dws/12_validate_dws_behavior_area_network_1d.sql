-- ============================================================
-- 任务名称：地域网络访问行为日级汇总表质量核验
-- 核验对象：behavior.dws_behavior_area_network_1d
-- 核验粒度：业务日期 + 省份 + 城市 + 网络类型
-- 核验参数：start_date、end_date
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;


-- DQ01：数据规模及维度基数核验
SELECT
    dt,
    COUNT(*) AS total_rows,

    COUNT(DISTINCT province, city, type)
        AS distinct_grain_count,

    COUNT(DISTINCT province) AS province_count,
    COUNT(DISTINCT province, city) AS area_count,
    COUNT(DISTINCT type) AS network_type_count,

    SUM(visit_count) AS total_visits,

    MIN(visit_count) AS min_grain_visits,
    MAX(visit_count) AS max_grain_visits,
    ROUND(AVG(visit_count), 4) AS avg_grain_visits

FROM dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt
ORDER BY dt;


-- DQ02：业务粒度唯一性核验
SELECT
    dt,
    province,
    city,
    type,
    COUNT(*) AS duplicate_count
FROM dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
GROUP BY dt, province, city, type
HAVING COUNT(*) > 1;


-- DQ03：字段完整性及指标合法性核验
SELECT
    COUNT(*) AS invalid_record_count
FROM dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       province IS NULL
    OR TRIM(province) = ''
    OR city IS NULL
    OR TRIM(city) = ''
    OR type IS NULL
    OR type NOT IN ('4G', '5G', 'WIFI')

    OR visit_count IS NULL
    OR active_device_count IS NULL
    OR distinct_url_count IS NULL
    OR distinct_ip_count IS NULL
    OR visit_pc_count IS NULL
    OR visit_mobile_count IS NULL

    OR visit_count <= 0
    OR active_device_count <= 0
    OR distinct_url_count <= 0
    OR distinct_ip_count <= 0
    OR visit_pc_count < 0
    OR visit_mobile_count < 0
);


-- DQ04：去重指标合理性核验
SELECT
    dt,
    province,
    city,
    type,
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count
FROM dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND (
       active_device_count > visit_count
    OR distinct_url_count > visit_count
    OR distinct_ip_count > visit_count
);


-- DQ05：终端分类访问量守恒核验
SELECT
    dt,
    province,
    city,
    type,
    visit_count,
    visit_pc_count,
    visit_mobile_count,

    visit_count
        - visit_pc_count
        - visit_mobile_count AS device_type_diff

FROM dws_behavior_area_network_1d
WHERE dt BETWEEN '${hivevar:start_date}'
             AND '${hivevar:end_date}'
AND visit_count <>
    visit_pc_count + visit_mobile_count;


-- DQ06：DWD与DWS逐粒度指标一致性核验
WITH source_summary AS (
    SELECT
        dt,
        province,
        city,
        type,

        COUNT(*) AS visit_count,
        COUNT(DISTINCT device) AS active_device_count,
        COUNT(DISTINCT url) AS distinct_url_count,
        COUNT(DISTINCT client_ip) AS distinct_ip_count,

        COUNT(CASE WHEN device_type = 'pc' THEN 1 END)
            AS visit_pc_count,

        COUNT(CASE WHEN device_type = 'mobile' THEN 1 END)
            AS visit_mobile_count

    FROM dwd_behavior_log
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt, province, city, type
),
target_summary AS (
    SELECT *
    FROM dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
comparison AS (
    SELECT
        COALESCE(s.dt, t.dt) AS dt,
        COALESCE(s.province, t.province) AS province,
        COALESCE(s.city, t.city) AS city,
        COALESCE(s.type, t.type) AS type,

        CASE
            WHEN s.dt IS NULL THEN 'TARGET_ONLY'
            WHEN t.dt IS NULL THEN 'SOURCE_ONLY'
            ELSE 'MATCHED'
        END AS match_status,

        s.visit_count - t.visit_count
            AS visit_diff,

        s.active_device_count - t.active_device_count
            AS active_device_diff,

        s.distinct_url_count - t.distinct_url_count
            AS url_diff,

        s.distinct_ip_count - t.distinct_ip_count
            AS ip_diff,

        s.visit_pc_count - t.visit_pc_count
            AS visit_pc_diff,

        s.visit_mobile_count - t.visit_mobile_count
            AS visit_mobile_diff,

        CASE
            WHEN s.dt IS NOT NULL
             AND t.dt IS NOT NULL

             AND (s.visit_count <=> t.visit_count)
             AND (s.active_device_count <=> t.active_device_count)
             AND (s.distinct_url_count <=> t.distinct_url_count)
             AND (s.distinct_ip_count <=> t.distinct_ip_count)
             AND (s.visit_pc_count <=> t.visit_pc_count)
             AND (s.visit_mobile_count <=> t.visit_mobile_count)

            THEN 'PASS'
            ELSE 'FAIL'
        END AS check_status

    FROM source_summary s
    FULL OUTER JOIN target_summary t
        ON s.dt = t.dt
        AND s.province = t.province
        AND s.city = t.city
        AND s.type = t.type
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


-- DQ07：与DWS整体概况表一致性核验
WITH area_summary AS (
    SELECT
        dt,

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

        SUM(visit_pc_count) AS visit_pc_count,
        SUM(visit_mobile_count) AS visit_mobile_count

    FROM dws_behavior_area_network_1d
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
    COALESCE(a.dt, o.dt) AS dt,

    a.visit_count - o.visit_count
        AS visit_diff,

    a.visit_4g_count - o.visit_4g_count
        AS visit_4g_diff,

    a.visit_5g_count - o.visit_5g_count
        AS visit_5g_diff,

    a.visit_wifi_count - o.visit_wifi_count
        AS visit_wifi_diff,

    a.visit_pc_count - o.visit_pc_count
        AS visit_pc_diff,

    a.visit_mobile_count - o.visit_mobile_count
        AS visit_mobile_diff,

    CASE
        WHEN a.dt IS NOT NULL
         AND o.dt IS NOT NULL

         AND (a.visit_count <=> o.visit_count)
         AND (a.visit_4g_count <=> o.visit_4g_count)
         AND (a.visit_5g_count <=> o.visit_5g_count)
         AND (a.visit_wifi_count <=> o.visit_wifi_count)
         AND (a.visit_pc_count <=> o.visit_pc_count)
         AND (a.visit_mobile_count <=> o.visit_mobile_count)

        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM area_summary a
FULL OUTER JOIN overview_summary o
    ON a.dt = o.dt
ORDER BY dt;


-- DQ08：DIM地域维度关联覆盖率核验
WITH area_keys AS (
    SELECT DISTINCT
        dt,
        province,
        city
    FROM dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
),
dim_keys AS (
    SELECT DISTINCT
        province,
        city
    FROM dim_area
)
SELECT
    a.dt,
    COUNT(*) AS total_area_count,

    SUM(CASE WHEN d.province IS NOT NULL
        THEN 1 ELSE 0 END) AS matched_area_count,

    SUM(CASE WHEN d.province IS NULL
        THEN 1 ELSE 0 END) AS unmatched_area_count,

    ROUND(
        SUM(CASE WHEN d.province IS NOT NULL
            THEN 1 ELSE 0 END) * 100.0 / COUNT(*),
        2
    ) AS coverage_ratio_pct,

    CASE
        WHEN SUM(CASE WHEN d.province IS NULL
            THEN 1 ELSE 0 END) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM area_keys a
LEFT JOIN dim_keys d
    ON a.province = d.province
    AND a.city = d.city
GROUP BY a.dt
ORDER BY a.dt;


-- DQ09：DIM关联前后记录数及访问量守恒核验
WITH before_join AS (
    SELECT
        dt,
        COUNT(*) AS total_rows,
        SUM(visit_count) AS total_visits
    FROM dws_behavior_area_network_1d
    WHERE dt BETWEEN '${hivevar:start_date}'
                 AND '${hivevar:end_date}'
    GROUP BY dt
),
after_join AS (
    SELECT
        a.dt,
        COUNT(*) AS total_rows,
        SUM(a.visit_count) AS total_visits,

        SUM(CASE
            WHEN d.region IS NULL OR TRIM(d.region) = ''
            THEN 1 ELSE 0
        END) AS invalid_region_count

    FROM dws_behavior_area_network_1d a
    LEFT JOIN dim_area d
        ON a.province = d.province
        AND a.city = d.city
    WHERE a.dt BETWEEN '${hivevar:start_date}'
                   AND '${hivevar:end_date}'
    GROUP BY a.dt
)
SELECT
    COALESCE(b.dt, a.dt) AS dt,

    b.total_rows AS before_rows,
    a.total_rows AS after_rows,
    a.total_rows - b.total_rows AS row_diff,

    b.total_visits AS before_visits,
    a.total_visits AS after_visits,
    a.total_visits - b.total_visits AS visit_diff,

    a.invalid_region_count,

    CASE
        WHEN b.dt IS NOT NULL
         AND a.dt IS NOT NULL
         AND (b.total_rows <=> a.total_rows)
         AND (b.total_visits <=> a.total_visits)
         AND a.invalid_region_count = 0

        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status

FROM before_join b
FULL OUTER JOIN after_join a
    ON b.dt = a.dt
ORDER BY dt;