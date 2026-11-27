package com.telecom.behavior.udf;

import com.alibaba.fastjson2.JSONException;
import org.junit.jupiter.api.Test;

import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.*;

class AreaDataLoaderTest {

    // 辅助方法：构造原始地域数据集合
    private Set<String> createAreas(String... areas) {
        return new HashSet<>(Arrays.asList(areas));
    }

    // 1. 测试正常JSON解析
    @Test
    void testNormalArea() {
        Set<String> rawAreas = createAreas(
                "{\"city\":\"德州\",\"province\":\"山东\"}"
        );

        List<String> result = AreaDataLoader.preprocess(rawAreas);

        assertEquals(
                Collections.singletonList("德州_山东"), result);
    }

    // 2. 测试业务去重
    @Test
    void testDuplicateAreas() {
        Set<String> rawAreas = createAreas(
                "{\"city\":\"德州\",\"province\":\"山东\"}",
                "{\"province\":\"山东\",\"city\":\"德州\"}"
        );

        assertEquals(2, rawAreas.size());

        List<String> result = AreaDataLoader.preprocess(rawAreas);

        assertEquals(1, result.size());
        assertEquals("德州_山东", result.get(0));
    }

    // 3. 测试固定排序
    @Test
    void testAreaSorting() {
        Set<String> rawAreas = createAreas(
                "{\"city\":\"青岛\",\"province\":\"山东\"}",
                "{\"city\":\"深圳\",\"province\":\"广东\"}",
                "{\"city\":\"德州\",\"province\":\"山东\"}",
                "{\"city\":\"广州\",\"province\":\"广东\"}"
        );

        List<String> result = AreaDataLoader.preprocess(rawAreas);

        assertEquals(Arrays.asList(
                "德州_山东",
                "青岛_山东",
                "广州_广东",
                "深圳_广东"
        ), result);
    }

    // 4. 测试首尾空格处理
    @Test
    void testTrimFields() {
        Set<String> rawAreas = createAreas(
                "{\"city\":\" 德州 \",\"province\":\" 山东 \"}"
        );

        assertEquals(
                Collections.singletonList("德州_山东"),
                AreaDataLoader.preprocess(rawAreas));
    }

    // 5. 测试空集合
    @Test
    void testEmptyAreas() {
        assertThrows(IllegalArgumentException.class,
                () -> AreaDataLoader.preprocess(
                        Collections.emptySet()));
    }

    // 6. 测试非法JSON
    @Test
    void testInvalidJson() {
        Set<String> rawAreas = createAreas("invalid json");

        assertThrows(JSONException.class,
                () -> AreaDataLoader.preprocess(rawAreas));
    }

    // 7. 测试字段缺失及空字段
    @Test
    void testMissingField() {
        assertThrows(IllegalArgumentException.class,
                () -> AreaDataLoader.preprocess(createAreas(
                        "{\"city\":\"德州\"}")));

        assertThrows(IllegalArgumentException.class,
                () -> AreaDataLoader.preprocess(createAreas(
                        "{\"city\":\" \",\"province\":\"山东\"}")));
    }

    // 8. 测试字段类型错误
    @Test
    void testInvalidFieldType() {
        Set<String> rawAreas = createAreas(
                "{\"city\":123,\"province\":\"山东\"}"
        );

        assertThrows(IllegalArgumentException.class,
                () -> AreaDataLoader.preprocess(rawAreas));
    }

    // 9. 测试返回列表不可修改
    @Test
    void testUnmodifiableList() {
        List<String> result = AreaDataLoader.preprocess(
                createAreas(
                        "{\"city\":\"德州\",\"province\":\"山东\"}"
                ));

        assertThrows(UnsupportedOperationException.class,
                () -> result.add("青岛_山东"));
    }
}