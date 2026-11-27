USE behavior;

SELECT CURRENT_DATABASE();

SET hive.execution.engine;

-- 1. 注册URL标准化处理函数
CREATE FUNCTION behavior.url_trans_udf
AS 'com.telecom.behavior.udf.UrlHandlerUdf'
USING JAR 'hdfs://hadoop01:8020/behavior/udf/hive-udf-1.0-SNAPSHOT.jar';

-- 2. 检查函数是否注册成功
SHOW FUNCTIONS LIKE '*url_trans_udf*';

-- 3. 查看函数详细信息
DESCRIBE FUNCTION EXTENDED behavior.url_trans_udf;

-- 4. 验证URL标准化处理逻辑
SELECT
    behavior.url_trans_udf('http://example.com/page') AS normal_url,
    behavior.url_trans_udf('https://example.com/page') AS https_url,
    behavior.url_trans_udf('http://example.com/page?id=123') AS query_url,
    behavior.url_trans_udf('https://example.com/page?id=123') AS mixed_url;

-- 5. 注册IP地域映射函数
CREATE FUNCTION behavior.get_city_by_ip
AS 'com.telecom.behavior.udf.Ip2LocUdf'
USING
    JAR 'hdfs://hadoop01:8020/behavior/udf/hive-udf-1.0-SNAPSHOT.jar',
    JAR 'hdfs://hadoop01:8020/behavior/udf/lib/jedis-3.3.0.jar',
    JAR 'hdfs://hadoop01:8020/behavior/udf/lib/commons-pool2-2.6.2.jar',
    JAR 'hdfs://hadoop01:8020/behavior/udf/lib/fastjson2-2.0.1.jar';

-- 6. 检查IP地域映射函数注册结果
SHOW FUNCTIONS LIKE '*get_city_by_ip*';

DESCRIBE FUNCTION EXTENDED behavior.get_city_by_ip;

-- 7. 验证IP地域映射功能
SELECT
    behavior.get_city_by_ip('139.215.107.104') AS area1,
    behavior.get_city_by_ip('171.12.127.39') AS area2,
    behavior.get_city_by_ip('182.90.33.204') AS area3,
    behavior.get_city_by_ip('192.168.1.100') AS area4,
    behavior.get_city_by_ip('255.255.255.255') AS area5;

-- 8. 验证相同IP的映射一致性
SELECT
    behavior.get_city_by_ip('192.168.1.100') AS area1,
    behavior.get_city_by_ip('192.168.1.100') AS area2,
    behavior.get_city_by_ip('192.168.1.100') AS area3;

-- 9. 验证空值及空白字符串处理
SELECT
    LENGTH(behavior.get_city_by_ip(CAST(NULL AS STRING))) AS null_length,
    LENGTH(behavior.get_city_by_ip('')) AS empty_length,
    LENGTH(behavior.get_city_by_ip('   ')) AS blank_length;