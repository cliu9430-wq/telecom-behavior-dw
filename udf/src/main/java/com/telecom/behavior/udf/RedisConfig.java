package com.telecom.behavior.udf;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Map;
import java.util.Properties;

public final class RedisConfig {

    // 1. 定义默认配置文件路径及端口
    private static final String DEFAULT_CONFIG_PATH =
            "/bigdata/conf/udf/redis.properties";

    private static final int DEFAULT_PORT = 6379;

    // 2. 保存Redis连接参数
    private final String host;
    private final int port;
    private final String password;

    // 3. 构造方法：初始化配置对象
    private RedisConfig(String host, int port, String password) {
        this.host = host;
        this.port = port;
        this.password = password;
    }

    // 4. 加载实际运行环境中的配置
    public static RedisConfig load() throws IOException {

        return load(
                System.getenv(),
                Paths.get(DEFAULT_CONFIG_PATH));
    }

    // 5. 根据配置来源选择读取方式
    static RedisConfig load(
            Map<String, String> env,
            Path configPath) throws IOException {

        boolean hasEnvConfig =
                env.containsKey("REDIS_HOST")
                        || env.containsKey("REDIS_PORT")
                        || env.containsKey("REDIS_PASSWORD");

        if (hasEnvConfig) {

            // 环境变量优先，不混用配置文件
            return validate(
                    env.get("REDIS_HOST"),
                    env.get("REDIS_PORT"),
                    env.get("REDIS_PASSWORD"));
        }

        // 未设置环境变量时，读取外部配置文件
        Properties properties = new Properties();

        try (InputStream input =
                     Files.newInputStream(configPath)) {

            properties.load(input);
        }

        return validate(
                properties.getProperty("redis.host"),
                properties.getProperty("redis.port"),
                properties.getProperty("redis.password"));
    }

    // 6. 统一校验配置参数
    private static RedisConfig validate(
            String host,
            String portValue,
            String password) {

        // 检查主机地址
        if (host == null || host.trim().isEmpty()) {
            throw new IllegalArgumentException(
                    "Redis host is not configured.");
        }

        // 检查密码
        if (password == null || password.trim().isEmpty()) {
            throw new IllegalArgumentException(
                    "Redis password is not configured.");
        }

        // 解析端口
        int port = DEFAULT_PORT;

        if (portValue != null) {

            try {
                port = Integer.parseInt(portValue.trim());

            } catch (NumberFormatException e) {
                throw new IllegalArgumentException(
                        "Invalid Redis port.");
            }
        }

        // 检查端口范围
        if (port < 1 || port > 65535) {
            throw new IllegalArgumentException(
                    "Redis port must be between 1 and 65535.");
        }

        return new RedisConfig(
                host.trim(), port, password);
    }

    // 7. 提供配置参数读取方法
    public String getHost() {
        return host;
    }

    public int getPort() {
        return port;
    }

    public String getPassword() {
        return password;
    }
}