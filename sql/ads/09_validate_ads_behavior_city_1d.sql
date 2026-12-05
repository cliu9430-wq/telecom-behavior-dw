-- 1. 检查目标日期分区是否已生成
SHOW PARTITIONS behavior.ads_behavior_city_1d;

-- 2. 在城市粒度检查重复、缺失属性和派生指标
WITH ads_city AS (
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
        COUNT(*) OVER (PARTITION BY dt, province, city) AS key_rows
    FROM behavior.ads_behavior_city_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 3. 获取当日访问总量，并确认上游日概况只有一条记录
daily AS (
    SELECT dt, COUNT(*) AS daily_rows, MAX(visit_count) AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt
),

-- 4. 逐行标记粒度、属性、网络计数和占比异常
checks AS (
    SELECT
        c.visit_count,
        c.daily_visit_ratio,
        d.daily_rows,
        d.daily_visit_count,
        CASE
            WHEN c.key_rows = 1
             AND TRIM(c.province) <> ''
             AND TRIM(c.city) <> ''
             AND TRIM(c.region) <> ''
             AND c.visit_count > 0
             AND c.visit_4g_count >= 0
             AND c.visit_5g_count >= 0
             AND c.visit_wifi_count >= 0
             AND c.visit_4g_count + c.visit_5g_count + c.visit_wifi_count
                 = c.visit_count
             AND d.daily_visit_count > 0
             AND c.daily_visit_ratio BETWEEN 0 AND 1
             AND ABS(c.daily_visit_ratio * d.daily_visit_count - c.visit_count)
                 <= d.daily_visit_count * 0.0000005
            THEN 0 ELSE 1
        END AS mismatch_flag
    FROM ads_city c
    LEFT JOIN daily d
        ON c.dt = d.dt
)

-- 5. 汇总核验结果，检查全天访问量守恒
SELECT
    COUNT(*) AS city_rows,
    SUM(visit_count) AS total_visits,
    SUM(daily_visit_ratio) AS total_visit_ratio,
    COALESCE(SUM(mismatch_flag), 0) AS mismatch_rows,
    CASE
        WHEN COUNT(*) > 0
         AND MAX(daily_rows) = 1
         AND SUM(visit_count) = MAX(daily_visit_count)
         AND SUM(mismatch_flag) = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM checks;