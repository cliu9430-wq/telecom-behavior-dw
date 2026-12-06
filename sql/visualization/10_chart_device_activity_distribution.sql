-- 1. 按设备活跃度等级汇总设备日数及访问次数
SELECT
    CASE activity_level
        WHEN 'single' THEN '单次访问'
        WHEN 'double' THEN '两次访问'
        WHEN 'multiple' THEN '多次访问'
        ELSE '异常分类'
    END AS activity_type,
    SUM(device_count) AS active_device_days,
    SUM(visit_count) AS total_visits
FROM ads_behavior_device_1d
WHERE 1 = 1
[[AND {{biz_date}}]]
GROUP BY activity_level

-- 2. 按业务活跃度等级排序
ORDER BY
    CASE activity_level
        WHEN 'single' THEN 1
        WHEN 'double' THEN 2
        WHEN 'multiple' THEN 3
        ELSE 4
    END;