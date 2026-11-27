package com.telecom.behavior.udf;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class RedisConfigTest {

    // 由JUnit自动创建和清理临时目录
    @TempDir
    Path tempDir;

    private Path configPath;
    private Map<String, String> env;

    // 每次测试前初始化模拟环境变量
    @BeforeEach
    void setUp() {

        configPath = tempDir.resolve("redis.properties");

        env = new HashMap<>();
        env.put("REDIS_HOST", "192.168.85.103");
        env.put("REDIS_PORT", "6380");
        env.put("REDIS_PASSWORD", "test-password");
    }

    // 辅助方法：创建模拟配置文件
    private void writeConfig(String content) throws IOException {

        Files.write(
                configPath,
                content.getBytes(StandardCharsets.UTF_8));
    }

    // 1. 测试完整环境变量配置
    @Test
    void testEnvironmentConfig() throws IOException {

        RedisConfig config = RedisConfig.load(env, configPath);

        assertEquals("192.168.85.103", config.getHost());
        assertEquals(6380, config.getPort());
        assertEquals("test-password", config.getPassword());
    }

    // 2. 测试环境变量默认端口
    @Test
    void testEnvironmentDefaultPort() throws IOException {

        env.remove("REDIS_PORT");

        RedisConfig config = RedisConfig.load(env, configPath);

        assertEquals(6379, config.getPort());
    }

    // 3. 测试配置文件读取
    @Test
    void testFileConfig() throws IOException {

        writeConfig(
                "redis.host=127.0.0.1\n"
                        + "redis.port=6381\n"
                        + "redis.password=file-password\n");

        RedisConfig config = RedisConfig.load(
                Collections.emptyMap(), configPath);

        assertEquals("127.0.0.1", config.getHost());
        assertEquals(6381, config.getPort());
        assertEquals("file-password", config.getPassword());
    }

    // 4. 测试配置文件默认端口
    @Test
    void testFileDefaultPort() throws IOException {

        writeConfig(
                "redis.host=127.0.0.1\n"
                        + "redis.password=file-password\n");

        RedisConfig config = RedisConfig.load(
                Collections.emptyMap(), configPath);

        assertEquals(6379, config.getPort());
    }

    // 5. 测试环境变量优先级
    @Test
    void testEnvironmentPriority() throws IOException {

        writeConfig(
                "redis.host=127.0.0.1\n"
                        + "redis.port=6381\n"
                        + "redis.password=file-password\n");

        RedisConfig config = RedisConfig.load(env, configPath);

        assertEquals("192.168.85.103", config.getHost());
        assertEquals(6380, config.getPort());
        assertEquals("test-password", config.getPassword());
    }

    // 6. 测试不完整环境变量不允许回退
    @Test
    void testIncompleteEnvironment() throws IOException {

        writeConfig(
                "redis.host=127.0.0.1\n"
                        + "redis.port=6379\n"
                        + "redis.password=file-password\n");

        env.remove("REDIS_PASSWORD");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));
    }

    // 7. 测试主机地址缺失或为空
    @Test
    void testInvalidHost() {

        env.remove("REDIS_HOST");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));

        env.put("REDIS_HOST", "   ");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));
    }

    // 8. 测试密码缺失或为空
    @Test
    void testInvalidPassword() {

        env.remove("REDIS_PASSWORD");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));

        env.put("REDIS_PASSWORD", "   ");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));
    }

    // 9. 测试非法端口格式
    @Test
    void testInvalidPortFormat() {

        env.put("REDIS_PORT", "abc");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));

        env.put("REDIS_PORT", "");

        assertThrows(IllegalArgumentException.class,
                () -> RedisConfig.load(env, configPath));
    }

    // 10. 测试端口范围及边界值
    @Test
    void testInvalidPortRange() throws IOException {

        for (String port : new String[]{"-1", "0", "65536"}) {

            env.put("REDIS_PORT", port);

            assertThrows(IllegalArgumentException.class,
                    () -> RedisConfig.load(env, configPath));
        }

        // 验证合法边界值
        env.put("REDIS_PORT", "1");
        assertEquals(1,
                RedisConfig.load(env, configPath).getPort());

        env.put("REDIS_PORT", "65535");
        assertEquals(65535,
                RedisConfig.load(env, configPath).getPort());
    }

    // 11. 测试配置文件不存在
    @Test
    void testMissingConfigFile() {

        assertThrows(IOException.class,
                () -> RedisConfig.load(
                        Collections.emptyMap(), configPath));
    }

    // 12. 测试参数首尾空格处理
    @Test
    void testWhitespaceHandling() throws IOException {

        env.put("REDIS_HOST", "  192.168.85.103  ");
        env.put("REDIS_PORT", "  6379  ");
        env.put("REDIS_PASSWORD", "  test-password  ");

        RedisConfig config = RedisConfig.load(env, configPath);

        assertEquals("192.168.85.103", config.getHost());
        assertEquals(6379, config.getPort());

        // 密码中的空格可能属于密码本身，不应删除
        assertEquals("  test-password  ", config.getPassword());
    }
}