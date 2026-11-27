package com.telecom.behavior.udf;

import org.junit.jupiter.api.Test;
import redis.clients.jedis.Jedis;

import java.util.Set;

import static org.junit.jupiter.api.Assertions.*;

import com.alibaba.fastjson2.JSON;
import com.alibaba.fastjson2.JSONObject;
import java.util.HashSet;

import java.util.List;
import java.util.HashSet;

import org.apache.hadoop.hive.ql.udf.generic.GenericUDF;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.PrimitiveObjectInspectorFactory;
import org.apache.hadoop.io.Text;

class RedisConnectionIT {

    @Test
    void testRedisConnection() {

        // 1. 设置Redis连接参数
        String host = "192.168.85.103";
        int port = 6379;
        String password = System.getenv("REDIS_PASSWORD");

        // 2. 检查密码环境变量
        assertNotNull(password, "未设置REDIS_PASSWORD环境变量");
        assertFalse(password.isEmpty(), "Redis密码不能为空");

        // 3. 建立Redis连接，设置5秒超时
        try (Jedis jedis = new Jedis(host, port, 5000)) {

            // 4. 完成密码认证
            jedis.auth(password);

            // 5. 验证连接状态
            assertEquals("PONG", jedis.ping());
            System.out.println("Redis连接及认证成功");

            // 6. 读取areas集合
            Set<String> areas = jedis.smembers("areas");

            // 7. 验证集合数据
            assertNotNull(areas);
            assertFalse(areas.isEmpty());
            assertEquals(497, areas.size());

            System.out.println("areas集合元素数量：" + areas.size());

            // 8. 抽样查看5条原始地域数据
            areas.stream()
                    .limit(5)
                    .forEach(System.out::println);
        }
    }

    @Test
    void testAreaDataQuality() {

        String host = "192.168.85.103";
        int port = 6379;
        String password = System.getenv("REDIS_PASSWORD");

        assertNotNull(password, "未设置REDIS_PASSWORD环境变量");

        try (Jedis jedis = new Jedis(host, port, 5000)) {

            jedis.auth(password);
            Set<String> areas = jedis.smembers("areas");

            // 1. 初始化统计变量
            int validCount = 0;
            int invalidJsonCount = 0;
            int missingFieldCount = 0;

            Set<String> uniqueAreas = new HashSet<>();
            Set<String> provinces = new HashSet<>();

            // 2. 遍历原始地域数据
            for (String area : areas) {

                JSONObject json;

                // 3. 检查JSON解析异常
                try {
                    json = JSON.parseObject(area);
                } catch (RuntimeException e) {
                    invalidJsonCount++;
                    System.out.println("异常JSON：" + area);
                    continue;
                }

                // 4. 检查JSON对象是否为空
                if (json == null) {
                    invalidJsonCount++;
                    continue;
                }

                String city = json.getString("city");
                String province = json.getString("province");

                // 5. 检查关键字段是否缺失
                if (city == null || city.trim().isEmpty()
                        || province == null || province.trim().isEmpty()) {

                    missingFieldCount++;
                    System.out.println("字段缺失：" + area);
                    continue;
                }

                city = city.trim();
                province = province.trim();

                // 6. 统计有效数据及唯一地域
                validCount++;
                uniqueAreas.add(city + "_" + province);
                provinces.add(province);
            }

            // 7. 输出数据质量统计结果
            System.out.println("========== 地域数据质量检查 ==========");
            System.out.println("原始记录数：" + areas.size());
            System.out.println("有效记录数：" + validCount);
            System.out.println("异常JSON数：" + invalidJsonCount);
            System.out.println("字段缺失数：" + missingFieldCount);
            System.out.println("业务重复数：" + (validCount - uniqueAreas.size()));
            System.out.println("唯一地域数：" + uniqueAreas.size());
            System.out.println("省级地域数：" + provinces.size());

            // 8. 核验统计结果
            assertEquals(areas.size(),
                    validCount + invalidJsonCount + missingFieldCount);

            assertFalse(uniqueAreas.isEmpty());
        }
    }

    // 测试正式地域数据加载模块
    @Test
    void testAreaDataLoader() {

        // 1. 获取Redis连接参数
        String host = "192.168.85.103";
        int port = 6379;
        String password = System.getenv("REDIS_PASSWORD");

        assertNotNull(password, "未设置REDIS_PASSWORD环境变量");

        // 2. 调用正式数据加载方法
        List<String> areas = AreaDataLoader.load(
                host, port, password);

        // 3. 验证数据数量及唯一性
        assertEquals(497, areas.size());
        assertEquals(areas.size(), new HashSet<>(areas).size());

        // 4. 再次加载，验证结果及顺序一致性
        List<String> reloadedAreas = AreaDataLoader.load(
                host, port, password);

        assertEquals(areas, reloadedAreas);

        // 5. 输出加载结果
        System.out.println("========== 地域数据加载测试 ==========");
        System.out.println("有效地域数量：" + areas.size());
        System.out.println("重复加载一致性检查：通过");

        System.out.println("排序后的前10条地域数据：");
        areas.stream()
                .limit(10)
                .forEach(System.out::println);

        System.out.println("排序后的最后5条地域数据：");
        areas.stream()
                .skip(Math.max(0, areas.size() - 5))
                .forEach(System.out::println);
    }

    // 4. 测试IP地域映射UDF完整调用链路
    @Test
    void testIp2LocUdf() throws Exception {

        // 初始化UDF
        Ip2LocUdf udf = new Ip2LocUdf();

        udf.initialize(new ObjectInspector[]{
                PrimitiveObjectInspectorFactory
                        .javaStringObjectInspector
        });

        // 独立加载地域数据，构建参考结果
        List<String> areas = AreaDataLoader.load(
                System.getenv("REDIS_HOST"),
                Integer.parseInt(System.getenv("REDIS_PORT")),
                System.getenv("REDIS_PASSWORD"));

        IpAreaMapper mapper = new IpAreaMapper(areas);

        // 构造测试IP
        String[] ips = {
                "139.215.107.104",
                "171.12.127.39",
                "182.90.33.204",
                "192.168.1.100",
                "255.255.255.255"
        };

        System.out.println("========== UDF完整调用链路测试 ==========");

        // 逐个验证映射结果
        for (String ip : ips) {

            Object result = udf.evaluate(
                    new GenericUDF.DeferredObject[]{
                            new GenericUDF.DeferredJavaObject(ip)
                    });

            assertEquals(mapper.map(ip), result);
            assertTrue(areas.contains(result));

            System.out.println(ip + " -> " + result);
        }
    }

    // 5. 测试不同UDF实例之间的一致性
    @Test
    void testUdfConsistency() throws Exception {

        Ip2LocUdf udf1 = new Ip2LocUdf();
        Ip2LocUdf udf2 = new Ip2LocUdf();

        ObjectInspector[] inspectors = {
                PrimitiveObjectInspectorFactory
                        .javaStringObjectInspector
        };

        udf1.initialize(inspectors);
        udf2.initialize(inspectors);

        String ip = "192.168.1.100";

        Object result1 = udf1.evaluate(
                new GenericUDF.DeferredObject[]{
                        new GenericUDF.DeferredJavaObject(ip)
                });

        Object result2 = udf2.evaluate(
                new GenericUDF.DeferredObject[]{
                        new GenericUDF.DeferredJavaObject(ip)
                });

        assertEquals(result1, result2);

        System.out.println("========== UDF实例一致性测试 ==========");
        System.out.println("实例1：" + result1);
        System.out.println("实例2：" + result2);
    }

    // 6. 测试Hadoop Text类型的有效IP输入
    @Test
    void testUdfWritableInput() throws Exception {

        Ip2LocUdf udf = new Ip2LocUdf();

        udf.initialize(new ObjectInspector[]{
                PrimitiveObjectInspectorFactory
                        .writableStringObjectInspector
        });

        String ip = "192.168.1.100";

        Object result = udf.evaluate(
                new GenericUDF.DeferredObject[]{
                        new GenericUDF.DeferredJavaObject(
                                new Text(ip))
                });

        List<String> areas = AreaDataLoader.load(
                System.getenv("REDIS_HOST"),
                Integer.parseInt(System.getenv("REDIS_PORT")),
                System.getenv("REDIS_PASSWORD"));

        assertEquals(new IpAreaMapper(areas).map(ip), result);
        assertTrue(result instanceof String);

        System.out.println("========== Writable输入测试 ==========");
        System.out.println(ip + " -> " + result);
    }

}