package com.telecom.behavior.udf;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

class IpAreaMapperTest {

    private List<String> areas;
    private IpAreaMapper mapper;

    // 每次测试前初始化地域列表和映射对象
    @BeforeEach
    void setUp() {
        areas = new ArrayList<>(Arrays.asList(
                "德州_山东",
                "青岛_山东",
                "广州_广东",
                "深圳_广东"
        ));

        mapper = new IpAreaMapper(areas);
    }

    // 1. 测试正常映射
    @Test
    void testNormalMapping() {

        String ip = "192.168.1.100";

        int hash = ip.hashCode();
        int index = Math.floorMod(hash, areas.size());

        System.out.println("IP地址：" + ip);
        System.out.println("哈希值：" + hash);
        System.out.println("地域索引：" + index);
        System.out.println("映射结果：" + mapper.map(ip));

        assertEquals(1, index);
        assertEquals("青岛_山东", mapper.map(ip));
    }

    // 2. 测试重复映射的一致性
    @Test
    void testDeterministicMapping() {
        String ip = "192.168.1.100";
        String expected = mapper.map(ip);

        for (int i = 0; i < 100; i++) {
            assertEquals(expected, mapper.map(ip));
        }
    }

    // 3. 测试不同实例之间的一致性
    @Test
    void testDifferentMapperInstances() {
        IpAreaMapper anotherMapper = new IpAreaMapper(areas);

        assertEquals(
                mapper.map("192.168.1.100"),
                anotherMapper.map("192.168.1.100"));
    }

    // 4. 测试负数哈希值
    @Test
    void testNegativeHash() {
        String ip = "255.255.255.255";

        assertTrue(ip.hashCode() < 0);
        assertTrue(areas.contains(mapper.map(ip)));
    }

    // 5. 测试最小整数哈希值
    @Test
    void testMinIntegerHash() {
        String input = "polygenelubricants";

        assertEquals(Integer.MIN_VALUE, input.hashCode());

        IpAreaMapper threeAreaMapper = new IpAreaMapper(
                areas.subList(0, 3));

        assertEquals("青岛_山东",
                threeAreaMapper.map(input));
    }

    // 6. 测试null输入
    @Test
    void testNullInput() {
        assertEquals("", mapper.map(null));
    }

    // 7. 测试空字符串及纯空格
    @Test
    void testEmptyInput() {
        assertEquals("", mapper.map(""));
        assertEquals("", mapper.map("   "));
    }

    // 8. 测试首尾空格处理
    @Test
    void testTrimInput() {
        assertEquals(
                mapper.map("192.168.1.100"),
                mapper.map(" 192.168.1.100 "));
    }

    // 9. 测试非法地域列表
    @Test
    void testInvalidAreaList() {
        assertThrows(IllegalArgumentException.class,
                () -> new IpAreaMapper(null));

        assertThrows(IllegalArgumentException.class,
                () -> new IpAreaMapper(
                        Collections.emptyList()));
    }

    // 10. 测试防御性复制
    @Test
    void testDefensiveCopy() {
        String ip = "192.168.1.100";
        String expected = mapper.map(ip);

        // 修改原始列表
        areas.clear();
        areas.add("北京_北京");

        // 已创建的Mapper不受影响
        assertEquals(expected, mapper.map(ip));
    }
}