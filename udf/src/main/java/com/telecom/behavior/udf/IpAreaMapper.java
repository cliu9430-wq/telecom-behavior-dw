package com.telecom.behavior.udf;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

public class IpAreaMapper {

    // 1. 保存有序地域列表
    private final List<String> areas;

    // 2. 构造方法：初始化地域列表
    public IpAreaMapper(List<String> areas) {

        if (areas == null || areas.isEmpty()) {
            throw new IllegalArgumentException("地域列表不能为空");
        }

        this.areas = Collections.unmodifiableList(
                new ArrayList<>(areas));
    }

    // 3. 根据IP字符串进行确定性地域映射
    public String map(String ip) {

        // 4. 处理空值及空字符串
        if (ip == null || ip.trim().isEmpty()) {
            return "";
        }

        ip = ip.trim();

        // 5. 计算IP字符串的哈希值
        int hash = ip.hashCode();

        // 6. 将哈希值转换为有效列表索引
        int index = Math.floorMod(hash, areas.size());

        // 7. 返回对应地域
        return areas.get(index);
    }
}