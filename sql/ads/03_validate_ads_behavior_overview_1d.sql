-- ============================================================
-- 文件用途：核验 ADS 整体访问概况日指标
-- 核验范围：biz_date 指定的单个业务日期
-- 核验基准：同一业务日期的 DWS 整体访问概况
-- ============================================================

-- 1. 检查 Hive 分区列表，确认指定业务日期已写入
SHOW PARTITIONS behavior.ads_behavior_overview_1d;

WITH compared AS (
    SELECT
        a.dt AS ads_dt,
        d.dt AS dws_dt,
        a.visit_count,
        a.active_device_count,
        a.avg_visits_per_device,

        -- 2. 逐项核对基础指标，使用 NULL 安全等值运算符
        CASE
            WHEN (a.visit_count <=> d.visit_count)
             AND (a.active_device_count <=> d.active_device_count)
             AND (a.distinct_url_count <=> d.distinct_url_count)
             AND (a.distinct_ip_count <=> d.distinct_ip_count)
             AND (a.visit_4g_count <=> d.visit_4g_count)
             AND (a.visit_5g_count <=> d.visit_5g_count)
             AND (a.visit_wifi_count <=> d.visit_wifi_count)
             AND (a.visit_pc_count <=> d.visit_pc_count)
             AND (a.visit_mobile_count <=> d.visit_mobile_count)
            THEN 1 ELSE 0
        END AS counts_match,

        -- 3. 将派生指标乘回上游分母，逐项核对上游分子
        --    四位小数允许 0.00005 的舍入误差
        --    六位小数允许 0.0000005 的舍入误差
        --    由于比较的是乘回分母后的值，误差上限也乘以分母
        CASE
            WHEN ABS(a.avg_visits_per_device * d.active_device_count
                     - d.visit_count) <= d.active_device_count * 0.00005
             AND ABS(a.visit_4g_ratio * d.visit_count
                     - d.visit_4g_count) <= d.visit_count * 0.0000005
             AND ABS(a.visit_5g_ratio * d.visit_count
                     - d.visit_5g_count) <= d.visit_count * 0.0000005
             AND ABS(a.visit_wifi_ratio * d.visit_count
                     - d.visit_wifi_count) <= d.visit_count * 0.0000005
             AND ABS(a.visit_pc_ratio * d.visit_count
                     - d.visit_pc_count) <= d.visit_count * 0.0000005
             AND ABS(a.visit_mobile_ratio * d.visit_count
                     - d.visit_mobile_count) <= d.visit_count * 0.0000005
            THEN 1 ELSE 0
        END AS derived_match

    -- 4. 分别筛选两侧日期，再全外连接，使任一侧缺失时仍能被检查
    FROM (
        SELECT *
        FROM behavior.ads_behavior_overview_1d
        WHERE dt = '${hivevar:biz_date}'
    ) a
    FULL OUTER JOIN (
        SELECT *
        FROM behavior.dws_behavior_overview_1d
        WHERE dt = '${hivevar:biz_date}'
    ) d ON a.dt = d.dt
)

-- 5. 输出核验结果
--    两侧各有一条记录，且基础指标和派生指标全部匹配，才判定通过
SELECT
    COUNT(ads_dt) AS ads_rows,
    COUNT(dws_dt) AS dws_rows,
    MAX(visit_count) AS visit_count,
    MAX(active_device_count) AS active_device_count,
    MAX(avg_visits_per_device) AS avg_visits_per_device,
    CASE
        WHEN COUNT(ads_dt) = 1
         AND COUNT(dws_dt) = 1
         AND MIN(counts_match) = 1
         AND MIN(derived_match) = 1
        THEN 'PASS'
        ELSE 'FAIL'
    END AS check_result
FROM compared;