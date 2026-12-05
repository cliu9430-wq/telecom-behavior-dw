-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 汇总至城市粒度，同时保留各网络类型的访问次数
WITH city_daily AS (
    SELECT
        dt,
        province,
        city,
        SUM(visit_count) AS visit_count,
        SUM(CASE WHEN type = '4G' THEN visit_count ELSE 0 END) AS visit_4g_count,
        SUM(CASE WHEN type = '5G' THEN visit_count ELSE 0 END) AS visit_5g_count,
        SUM(CASE WHEN type = 'WIFI' THEN visit_count ELSE 0 END) AS visit_wifi_count
    FROM behavior.dws_behavior_area_network_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt, province, city
),

-- 2. 读取当日总访问次数，作为城市访问占比的分母
daily AS (
    SELECT dt, visit_count AS daily_visit_count
    FROM behavior.dws_behavior_overview_1d
    WHERE dt = '${hivevar:biz_date}'
)

-- 3. 补充大区属性及城市访问占比，覆盖目标日期分区
INSERT OVERWRITE TABLE behavior.ads_behavior_city_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    c.province,
    c.city,
    a.region,
    c.visit_count,
    c.visit_4g_count,
    c.visit_5g_count,
    c.visit_wifi_count,
    CAST(
        CASE WHEN d.daily_visit_count > 0
             THEN CAST(c.visit_count AS DOUBLE) / d.daily_visit_count
        END AS DECIMAL(12,6)
    ) AS daily_visit_ratio
FROM city_daily c

-- 4. 用省份和城市联合关联，保留未匹配记录供核验发现
LEFT JOIN behavior.dim_area a
    ON c.province = a.province
   AND c.city = a.city
LEFT JOIN daily d
    ON c.dt = d.dt;