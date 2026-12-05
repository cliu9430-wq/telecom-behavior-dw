-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 跨网络类型汇总访问量，形成日期、URL和终端类型粒度
WITH url_terminal AS (
    SELECT
        dt,
        url,
        device_type,
        SUM(visit_count) AS visit_count
    FROM behavior.dws_behavior_url_network_device_1d
    WHERE dt = '${hivevar:biz_date}'
    GROUP BY dt, url, device_type
),

-- 2. 计算每个URL当天的总访问量，保留各终端分组
url_daily AS (
    SELECT
        dt,
        url,
        device_type,
        visit_count,
        SUM(visit_count) OVER (PARTITION BY dt, url) AS url_daily_visit_count
    FROM url_terminal
)

-- 3. 关联URL维度获取主机名，计算占比并覆盖目标日期分区
INSERT OVERWRITE TABLE behavior.ads_url_terminal_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    t.url,
    u.host,
    t.device_type,
    t.visit_count,
    CAST(
        CASE WHEN t.url_daily_visit_count > 0
             THEN CAST(t.visit_count AS DOUBLE) / t.url_daily_visit_count
        END AS DECIMAL(12,6)
    ) AS url_terminal_ratio
FROM url_daily t
LEFT JOIN behavior.dim_url u
    ON t.url = u.url;