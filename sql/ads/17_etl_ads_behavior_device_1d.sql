-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 按单台设备当日访问次数分类
--    将空值、零和负值归入异常类别，供后续核验发现
WITH classified AS (
    SELECT
        dt,
        visit_count,
        CASE
            WHEN visit_count = 1 THEN 'single'
            WHEN visit_count = 2 THEN 'double'
            WHEN visit_count >= 3 THEN 'multiple'
            ELSE 'invalid'
        END AS activity_level
    FROM behavior.dws_behavior_device_1d
    WHERE dt = '${hivevar:biz_date}'
),

-- 2. 统计每个类别的设备数和访问次数
category_daily AS (
    SELECT
        dt,
        activity_level,
        COUNT(*) AS device_count,
        SUM(visit_count) AS visit_count
    FROM classified
    GROUP BY dt, activity_level
),

-- 3. 将当日设备总数和访问总量带到每条类别记录上
daily_totals AS (
    SELECT
        activity_level,
        device_count,
        visit_count,
        SUM(device_count) OVER (PARTITION BY dt) AS daily_device_count,
        SUM(visit_count) OVER (PARTITION BY dt) AS daily_visit_count
    FROM category_daily
)

-- 4. 计算两个占比和类别内设备平均访问次数，覆盖目标日期分区
INSERT OVERWRITE TABLE behavior.ads_behavior_device_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    activity_level,
    device_count,
    visit_count,
    CAST(
        CASE WHEN daily_device_count > 0
             THEN CAST(device_count AS DOUBLE) / daily_device_count
        END AS DECIMAL(12,6)
    ) AS device_ratio,
    CAST(
        CASE WHEN daily_visit_count > 0
             THEN CAST(visit_count AS DOUBLE) / daily_visit_count
        END AS DECIMAL(12,6)
    ) AS visit_ratio,
    CAST(
        CASE WHEN device_count > 0
             THEN CAST(visit_count AS DOUBLE) / device_count
        END AS DECIMAL(18,4)
    ) AS avg_visits_per_device
FROM daily_totals;