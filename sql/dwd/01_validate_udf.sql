USE behavior;

SET hive.execution.engine=spark;

-- 避免简单查询通过Fetch Task直接执行
SET hive.fetch.task.conversion=none;

-- 1. 基于ODS实际数据验证URL标准化
SELECT
    GET_JSON_OBJECT(line, '$.url') AS original_url,
    behavior.url_trans_udf(
        GET_JSON_OBJECT(line, '$.url')
    ) AS normalized_url
FROM behavior.ods_behavior_log
WHERE dt = '2026-11-02'
LIMIT 20;

-- 2. 基于ODS实际数据验证IP地域映射
SELECT
    GET_JSON_OBJECT(line, '$.client_ip') AS client_ip,
    behavior.get_city_by_ip(
        GET_JSON_OBJECT(line, '$.client_ip')
    ) AS area
FROM behavior.ods_behavior_log
WHERE dt = '2026-11-02'
LIMIT 20;

-- 3. 单日全量数据转换与质量核验
WITH transformed AS (
    SELECT
        GET_JSON_OBJECT(line, '$.url') AS original_url,
        GET_JSON_OBJECT(line, '$.client_ip') AS client_ip,
        behavior.url_trans_udf(
            GET_JSON_OBJECT(line, '$.url')
        ) AS normalized_url,
        behavior.get_city_by_ip(
            GET_JSON_OBJECT(line, '$.client_ip')
        ) AS area
    FROM behavior.ods_behavior_log
    WHERE dt = '2026-11-02'
)
SELECT
    COUNT(*) AS total_records,
    SUM(CASE WHEN original_url IS NULL OR TRIM(original_url) = ''
        THEN 1 ELSE 0 END) AS missing_original_url,
    SUM(CASE WHEN normalized_url IS NULL OR normalized_url = ''
        THEN 1 ELSE 0 END) AS empty_normalized_url,
    SUM(CASE WHEN normalized_url LIKE 'https://%'
        THEN 1 ELSE 0 END) AS remaining_https,
    SUM(CASE WHEN INSTR(normalized_url, '?') > 0
        THEN 1 ELSE 0 END) AS remaining_query_params,
    SUM(CASE WHEN original_url <> normalized_url
        THEN 1 ELSE 0 END) AS modified_url_count,
    SUM(CASE WHEN client_ip IS NULL OR TRIM(client_ip) = ''
        THEN 1 ELSE 0 END) AS missing_client_ip,
    SUM(CASE WHEN area IS NULL OR area = ''
        THEN 1 ELSE 0 END) AS empty_area,
    SUM(CASE WHEN area IS NOT NULL
                  AND NOT (area RLIKE '^[^_]+_[^_]+$')
        THEN 1 ELSE 0 END) AS invalid_area_format,
    COUNT(DISTINCT area) AS distinct_area_count
FROM transformed;

-- 4. 七日全量数据转换与质量核验
WITH transformed AS (
    SELECT
        GET_JSON_OBJECT(line, '$.url') AS original_url,
        GET_JSON_OBJECT(line, '$.client_ip') AS client_ip,
        behavior.url_trans_udf(
            GET_JSON_OBJECT(line, '$.url')
        ) AS normalized_url,
        behavior.get_city_by_ip(
            GET_JSON_OBJECT(line, '$.client_ip')
        ) AS area
    FROM behavior.ods_behavior_log
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
)
SELECT
    COUNT(*) AS total_records,
    SUM(CASE WHEN original_url IS NULL OR TRIM(original_url) = ''
        THEN 1 ELSE 0 END) AS missing_original_url,
    SUM(CASE WHEN normalized_url IS NULL OR normalized_url = ''
        THEN 1 ELSE 0 END) AS empty_normalized_url,
    SUM(CASE WHEN normalized_url LIKE 'https://%'
        THEN 1 ELSE 0 END) AS remaining_https,
    SUM(CASE WHEN INSTR(normalized_url, '?') > 0
        THEN 1 ELSE 0 END) AS remaining_query_params,
    SUM(CASE WHEN original_url <> normalized_url
        THEN 1 ELSE 0 END) AS modified_url_count,
    SUM(CASE WHEN client_ip IS NULL OR TRIM(client_ip) = ''
        THEN 1 ELSE 0 END) AS missing_client_ip,
    SUM(CASE WHEN area IS NULL OR area = ''
        THEN 1 ELSE 0 END) AS empty_area,
    SUM(CASE WHEN area IS NOT NULL
                  AND NOT (area RLIKE '^[^_]+_[^_]+$')
        THEN 1 ELSE 0 END) AS invalid_area_format,
    COUNT(DISTINCT area) AS distinct_area_count
FROM transformed;

-- 5. 跨分区IP地域映射一致性核验
WITH mapped AS (
    SELECT
        GET_JSON_OBJECT(line, '$.client_ip') AS client_ip,
        behavior.get_city_by_ip(
            GET_JSON_OBJECT(line, '$.client_ip')
        ) AS area,
        dt
    FROM behavior.ods_behavior_log
    WHERE dt BETWEEN '2026-11-02' AND '2026-11-08'
),
ip_stats AS (
    SELECT
        client_ip,
        COUNT(*) AS record_count,
        COUNT(DISTINCT dt) AS day_count,
        COUNT(DISTINCT area) AS area_count
    FROM mapped
    WHERE client_ip IS NOT NULL
      AND TRIM(client_ip) <> ''
    GROUP BY client_ip
)
SELECT
    COUNT(*) AS distinct_ip_count,
    SUM(CASE WHEN record_count > 1
        THEN 1 ELSE 0 END) AS repeated_ip_count,
    SUM(CASE WHEN day_count > 1
        THEN 1 ELSE 0 END) AS cross_day_ip_count,
    SUM(CASE WHEN area_count > 1
        THEN 1 ELSE 0 END) AS inconsistent_ip_count
FROM ip_stats;

-- 6. 永久函数跨会话可用性验证

-- 6.1 初始化当前会话
USE behavior;
SET hive.execution.engine=spark;
SET hive.fetch.task.conversion=none;

-- 6.2 检查永久函数是否仍然存在
SHOW FUNCTIONS LIKE '*url_trans_udf*';
SHOW FUNCTIONS LIKE '*get_city_by_ip*';

-- 6.3 验证新会话中的函数调用
SELECT
    behavior.url_trans_udf(
        'https://example.com/page?id=123'
    ) AS normalized_url,
    behavior.get_city_by_ip(
        '192.168.1.100'
    ) AS area;

-- 6.4 恢复Fetch Task默认配置
RESET hive.fetch.task.conversion;

