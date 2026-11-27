package com.telecom.behavior.udf;

import com.alibaba.fastjson2.JSON;
import com.alibaba.fastjson2.JSONObject;
import redis.clients.jedis.Jedis;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

public class AreaDataLoader {

    // 1. 从Redis加载原始地域数据
    public static List<String> load(
            String host, int port, String password) {

        try (Jedis jedis = new Jedis(host, port, 5000)) {

            jedis.auth(password);

            Set<String> rawAreas = jedis.smembers("areas");

            return preprocess(rawAreas);
        }
    }

    // 2. 地域数据预处理
    public static List<String> preprocess(Set<String> rawAreas) {

        if (rawAreas == null || rawAreas.isEmpty()) {
            throw new IllegalArgumentException("地域数据不能为空");
        }

        // 3. 定义排序规则：先按省份，再按城市
        Comparator<String> comparator = Comparator
                .comparing((String area) -> area.split("_", 2)[1])
                .thenComparing(area -> area.split("_", 2)[0]);

        Set<String> sortedAreas = new TreeSet<>(comparator);

        // 4. 解析并检查地域数据
        for (String rawArea : rawAreas) {

            JSONObject json = JSON.parseObject(rawArea);

            if (json == null) {
                throw new IllegalArgumentException("地域JSON对象为空");
            }

            Object cityValue = json.get("city");
            Object provinceValue = json.get("province");

            if (!(cityValue instanceof String)
                    || !(provinceValue instanceof String)) {
                throw new IllegalArgumentException("地域字段类型异常");
            }

            String city = ((String) cityValue).trim();
            String province = ((String) provinceValue).trim();

            if (city.isEmpty() || province.isEmpty()) {
                throw new IllegalArgumentException("地域字段缺失");
            }

            if (city.contains("_") || province.contains("_")) {
                throw new IllegalArgumentException("地域字段包含分隔符");
            }

            // 5. 统一输出格式，并完成去重与排序
            sortedAreas.add(city + "_" + province);
        }

        // 6. 转换为不可修改的有序列表
        return Collections.unmodifiableList(
                new ArrayList<>(sortedAreas));
    }
}