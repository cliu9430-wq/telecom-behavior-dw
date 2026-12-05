-- 1. 检查目标日期分区
SHOW PARTITIONS behavior.ads_url_terminal_1d;

-- 2. 从DWS重新计算各终端的访问量，作为逐组对账基准
WITH source_terminal AS (
    SELECT
        dt,
        url,
        device_type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt, url, device_type
),

-- 3. 获取上游URL日访问总量及预期主机名
source_metrics AS (
    SELECT
        s.dt,
        s.url,
        s.device_type,
        s.visit_count,
        u.host,
        SUM(s.visit_count) OVER (PARTITION BY s.dt, s.url) AS url_daily_visit_count
    FROM source_terminal s
    LEFT JOIN behavior.dim_url u
        ON s.url = u.url
),

-- 4. 读取ADS结果，计算每个组合键的出现次数
ads_metrics AS (
    SELECT
        dt,
        url,
        host,
        device_type,
        visit_count,
        url_terminal_ratio,
        COUNT(*) OVER (PARTITION BY dt, url, device_type) AS key_rows
    FROM behavior.ads_url_terminal_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 5. 双向检查记录缺失、多余、重复及指标差异
compared AS (
    SELECT
        a.dt AS ads_dt,
        a.visit_count,
        CASE
            WHEN a.dt IS NOT NULL
             AND s.dt IS NOT NULL
             AND a.key_rows = 1
             AND a.device_type IN ('pc', 'mobile')
             AND TRIM(a.host) <> ''
             AND a.host = s.host
             AND a.visit_count = s.visit_count
             AND a.visit_count > 0
             AND a.url_terminal_ratio BETWEEN 0 AND 1
             AND ABS(a.url_terminal_ratio * s.url_daily_visit_count - s.visit_count)
                 <= s.url_daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads_metrics a
    FULL OUTER JOIN source_metrics s
        ON a.dt = s.dt
       AND a.url = s.url
       AND a.device_type = s.device_type
)

-- 6. 汇总行数、访问量及异常数量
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