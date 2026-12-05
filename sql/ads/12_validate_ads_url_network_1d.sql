-- 1. 检查目标日期分区
SHOW PARTITIONS behavior.ads_url_network_1d;

-- 2. 从DWS重新汇总各URL和网络组合的访问量，作为对账基准
WITH source_network AS (
    SELECT
        dt,
        url,
        type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt, url, type
),

-- 3. 计算上游URL当日总量，用于核验每组占比
source_metrics AS (
    SELECT
        dt,
        url,
        type,
        visit_count,
        SUM(visit_count) OVER (PARTITION BY dt, url) AS url_daily_visit_count
    FROM source_network
),

-- 4. 读取ADS结果，并标记同一日期下的重复组合键
ads_metrics AS (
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
        COUNT(*) OVER (PARTITION BY dt, url, type) AS key_rows
    FROM behavior.ads_url_network_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 5. 双向检查缺失、多余、重复及指标差异
compared AS (
    SELECT
        a.dt AS ads_dt,
        a.visit_count,
        CASE
            WHEN a.dt IS NOT NULL
             AND s.dt IS NOT NULL
             AND a.key_rows = 1
             AND TRIM(a.url) <> ''
             AND TRIM(a.host) <> ''
             AND a.type IN ('4G', '5G', 'WIFI')
             AND a.`year` = CAST(SUBSTR(a.dt, 1, 4) AS INT)
             AND a.`month` = CAST(SUBSTR(a.dt, 6, 2) AS INT)
             AND a.`quarter` = CAST(CEIL(a.`month` / 3.0) AS INT)
             AND a.visit_count = s.visit_count
             AND a.visit_count > 0
             AND a.url_network_ratio BETWEEN 0 AND 1
             AND ABS(a.url_network_ratio * s.url_daily_visit_count - s.visit_count)
                 <= s.url_daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads_metrics a
    FULL OUTER JOIN source_metrics s
        ON a.dt = s.dt
       AND a.url = s.url
       AND a.type = s.type
)

-- 6. 输出行数、访问总量及异常行数
SELECT
    COUNT(ads_dt) AS ads_rows,
    SUM(visit_count) AS total_visits,
    COALESCE(SUM(mismatch_flag), 0) AS mismatch_rows,
    CASE
        WHEN COUNT(ads_dt) > 0 AND SUM(mismatch_flag) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;