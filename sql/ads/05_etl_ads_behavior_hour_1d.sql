-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 读取指定日期的小时指标
WITH hourly AS (
    SELECT dt, event_hour, visit_count, active_device_count
    FROM behavior.dws_behavior_hour_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 2. 获取同一天的总访问次数，作为小时访问占比的分母
daily AS (
    SELECT dt, visit_count AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
)

-- 3. 计算两个派生指标，覆盖写入指定日期分区
INSERT OVERWRITE TABLE behavior.ads_behavior_hour_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    h.event_hour,
    h.visit_count,
    h.active_device_count,

    -- 3.1 小时访问次数除以小时活跃设备数
    CAST(
        CASE WHEN h.active_device_count > 0
             THEN CAST(h.visit_count AS DOUBLE) / h.active_device_count
        END AS DECIMAL(18,4)
    ) AS avg_visits_per_device,

    -- 3.2 小时访问次数除以当日总访问次数
    CAST(
        CASE WHEN d.daily_visit_count > 0
             THEN CAST(h.visit_count AS DOUBLE) / d.daily_visit_count
        END AS DECIMAL(12,6)
    ) AS daily_visit_ratio
FROM hourly h

-- 4. 保留已观测的小时记录，日概况缺失时由核验发现
LEFT JOIN daily d
    ON h.dt = d.dt;