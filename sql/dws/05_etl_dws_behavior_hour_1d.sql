-- ============================================================
-- 任务名称：小时访问趋势日级汇总
-- 数据来源：behavior.dwd_behavior_log
-- 目标表：behavior.dws_behavior_hour_1d
-- 数据粒度：业务日期 + 访问小时
-- 业务时区：Asia/Shanghai
-- 业务参数：biz_date
-- 加载方式：静态分区覆盖写入
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;

-- 规避当前环境下时间函数与聚合计算的兼容性问题
SET hive.vectorized.execution.enabled=false;
SET hive.vectorized.execution.reduce.enabled=false;

WITH base AS (
    SELECT
        CAST(
            HOUR(
                FROM_UTC_TIMESTAMP(ts, 'Asia/Shanghai')
            ) AS TINYINT
        ) AS event_hour,
        device,
        url,
        client_ip,
        type,
        device_type
    FROM dwd_behavior_log
    WHERE dt = '${hivevar:biz_date}'
)

INSERT OVERWRITE TABLE dws_behavior_hour_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    event_hour,

    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count,

    SUM(CASE WHEN type = '4G' THEN 1 ELSE 0 END)
        AS visit_4g_count,

    SUM(CASE WHEN type = '5G' THEN 1 ELSE 0 END)
        AS visit_5g_count,

    SUM(CASE WHEN type = 'WIFI' THEN 1 ELSE 0 END)
        AS visit_wifi_count,

    SUM(CASE WHEN device_type = 'pc' THEN 1 ELSE 0 END)
        AS visit_pc_count,

    SUM(CASE WHEN device_type = 'mobile' THEN 1 ELSE 0 END)
        AS visit_mobile_count

FROM base
GROUP BY event_hour;