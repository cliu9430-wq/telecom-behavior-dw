-- ============================================================
-- 任务名称：设备活跃行为日级汇总
-- 数据来源：behavior.dwd_behavior_log
-- 目标表：behavior.dws_behavior_device_1d
-- 数据粒度：业务日期 + 设备ID
-- 业务参数：biz_date
-- 加载方式：静态分区覆盖写入
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;

INSERT OVERWRITE TABLE dws_behavior_device_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    device,

    COUNT(*) AS visit_count,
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
        AS visit_mobile_count,

    MIN(ts) AS first_visit_ts,
    MAX(ts) AS last_visit_ts

FROM dwd_behavior_log
WHERE dt = '${hivevar:biz_date}'
GROUP BY device;