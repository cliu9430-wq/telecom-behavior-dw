-- ============================================================
-- 任务名称：地域网络访问行为日级汇总
-- 数据来源：behavior.dwd_behavior_log
-- 目标表：behavior.dws_behavior_area_network_1d
-- 数据粒度：业务日期 + 省份 + 城市 + 网络类型
-- 业务参数：biz_date
-- 加载方式：静态分区覆盖写入
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;

INSERT OVERWRITE TABLE dws_behavior_area_network_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    province,
    city,
    type,

    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    COUNT(DISTINCT url) AS distinct_url_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count,

    SUM(CASE WHEN device_type = 'pc' THEN 1 ELSE 0 END)
        AS visit_pc_count,

    SUM(CASE WHEN device_type = 'mobile' THEN 1 ELSE 0 END)
        AS visit_mobile_count

FROM dwd_behavior_log
WHERE dt = '${hivevar:biz_date}'
GROUP BY province, city, type;