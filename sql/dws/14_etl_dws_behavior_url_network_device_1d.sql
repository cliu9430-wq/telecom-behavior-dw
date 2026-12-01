-- ============================================================
-- 任务名称：URL网络终端访问行为日级汇总
-- 数据来源：behavior.dwd_behavior_log
-- 目标表：behavior.dws_behavior_url_network_device_1d
-- 数据粒度：业务日期 + URL + 网络类型 + 终端类型
-- 业务参数：biz_date
-- 加载方式：静态分区覆盖写入
-- ============================================================

USE behavior;

SET hive.execution.engine=spark;

INSERT OVERWRITE TABLE dws_behavior_url_network_device_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    url,
    type,
    device_type,

    COUNT(*) AS visit_count,
    COUNT(DISTINCT device) AS active_device_count,
    COUNT(DISTINCT client_ip) AS distinct_ip_count

FROM dwd_behavior_log
WHERE dt = '${hivevar:biz_date}'
GROUP BY url, type, device_type;