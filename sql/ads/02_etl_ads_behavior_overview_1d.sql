-- ============================================================
-- 文件用途：加工 ADS 整体访问概况日指标
-- 数据来源：behavior.dws_behavior_overview_1d
-- 记录粒度：每个业务日期一条记录
-- 执行参数：biz_date，格式为 yyyy-MM-dd
-- ============================================================

-- 设置Hive执行引擎
SET hive.execution.engine=spark;

-- 1. 覆盖写入指定业务日期的 ADS 分区
INSERT OVERWRITE TABLE behavior.ads_behavior_overview_1d
PARTITION (dt = '${hivevar:biz_date}')
SELECT
    -- 2. 复用 DWS 已计算的基础指标
    visit_count,
    active_device_count,
    distinct_url_count,
    distinct_ip_count,
    visit_4g_count,
    visit_5g_count,
    visit_wifi_count,
    visit_pc_count,
    visit_mobile_count,

    -- 3. 计算每台活跃设备的平均访问次数，保留四位小数
    --    活跃设备数为零或为空时，结果为 NULL
    CAST(
        CASE WHEN active_device_count > 0
             THEN CAST(visit_count AS DOUBLE) / active_device_count
        END AS DECIMAL(18,4)
    ) AS avg_visits_per_device,

    -- 4. 计算网络类型访问占比，按 0～1 存储，保留六位小数
    --    总访问次数为零或为空时，结果为 NULL
    CAST(
        CASE WHEN visit_count > 0
             THEN CAST(visit_4g_count AS DOUBLE) / visit_count
        END AS DECIMAL(12,6)
    ) AS visit_4g_ratio,
    CAST(
        CASE WHEN visit_count > 0
             THEN CAST(visit_5g_count AS DOUBLE) / visit_count
        END AS DECIMAL(12,6)
    ) AS visit_5g_ratio,
    CAST(
        CASE WHEN visit_count > 0
             THEN CAST(visit_wifi_count AS DOUBLE) / visit_count
        END AS DECIMAL(12,6)
    ) AS visit_wifi_ratio,

    -- 5. 计算终端类型访问占比，沿用相同的分母和精度
    CAST(
        CASE WHEN visit_count > 0
             THEN CAST(visit_pc_count AS DOUBLE) / visit_count
        END AS DECIMAL(12,6)
    ) AS visit_pc_ratio,
    CAST(
        CASE WHEN visit_count > 0
             THEN CAST(visit_mobile_count AS DOUBLE) / visit_count
        END AS DECIMAL(12,6)
    ) AS visit_mobile_ratio

-- 6. 读取与目标分区对应的 DWS 业务日期
FROM behavior.dws_behavior_overview_1d
WHERE dt = '${hivevar:biz_date}';