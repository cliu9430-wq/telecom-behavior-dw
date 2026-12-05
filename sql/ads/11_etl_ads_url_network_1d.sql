-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 跨终端类型汇总访问量，形成日期、URL和网络类型粒度
WITH url_network AS (
    SELECT
        dt,
        url,
        type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt, url, type
),

-- 2. 汇总同一URL当天的各网络访问次数，同时保留每个网络分组
url_daily AS (
    SELECT
        dt,
        url,
        type,
        visit_count,
        SUM(visit_count) OVER (PARTITION BY dt, url) AS url_daily_visit_count
    FROM url_network
)

-- 3. 补充主机名和日历属性，计算占比并覆盖指定日期分区
INSERT OVERWRITE TABLE behavior.ads_url_network_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    n.url,
    u.host,
    n.type,
    d.`year`,
    d.`month`,
    d.`quarter`,
    n.visit_count,
    CAST(
        CASE WHEN n.url_daily_visit_count > 0
             THEN CAST(n.visit_count AS DOUBLE) / n.url_daily_visit_count
        END AS DECIMAL(12,6)
    ) AS url_network_ratio
FROM url_daily n

-- 4. 保留访问记录，维度未匹配时由质量核验发现
LEFT JOIN behavior.dim_url u
    ON n.url = u.url
LEFT JOIN behavior.dim_date d
    ON n.dt = d.date_id;