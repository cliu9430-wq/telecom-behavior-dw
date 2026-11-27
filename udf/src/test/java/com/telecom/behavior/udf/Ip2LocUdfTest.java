package com.telecom.behavior.udf;

import org.apache.hadoop.hive.ql.exec.UDFArgumentLengthException;
import org.apache.hadoop.hive.ql.exec.UDFArgumentTypeException;
import org.apache.hadoop.hive.ql.metadata.HiveException;
import org.apache.hadoop.hive.ql.udf.generic.GenericUDF;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.PrimitiveObjectInspectorFactory;
import org.apache.hadoop.io.Text;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class Ip2LocUdfTest {

    private Ip2LocUdf udf;

    // 每次测试前创建独立的UDF实例
    @BeforeEach
    void setUp() throws Exception {

        udf = new Ip2LocUdf();

        udf.initialize(new ObjectInspector[]{
                PrimitiveObjectInspectorFactory
                        .javaStringObjectInspector
        });
    }

    // 辅助方法：模拟Hive传入数据
    private Object evaluateIp(Object ip) throws HiveException {

        return udf.evaluate(new GenericUDF.DeferredObject[]{
                new GenericUDF.DeferredJavaObject(ip)
        });
    }

    // 1. 测试正常初始化及返回类型
    @Test
    void testInitialize() throws Exception {

        ObjectInspector result = udf.initialize(
                new ObjectInspector[]{
                        PrimitiveObjectInspectorFactory
                                .javaStringObjectInspector
                });

        assertSame(
                PrimitiveObjectInspectorFactory
                        .javaStringObjectInspector,
                result);
    }

    // 2. 测试参数数量不足
    @Test
    void testTooFewArguments() {

        assertThrows(UDFArgumentLengthException.class,
                () -> udf.initialize(new ObjectInspector[]{}));
    }

    // 3. 测试参数数量过多
    @Test
    void testTooManyArguments() {

        assertThrows(UDFArgumentLengthException.class,
                () -> udf.initialize(new ObjectInspector[]{
                        PrimitiveObjectInspectorFactory
                                .javaStringObjectInspector,
                        PrimitiveObjectInspectorFactory
                                .javaStringObjectInspector
                }));
    }

    // 4. 测试错误参数类型
    @Test
    void testInvalidArgumentType() {

        assertThrows(UDFArgumentTypeException.class,
                () -> udf.initialize(new ObjectInspector[]{
                        PrimitiveObjectInspectorFactory
                                .javaIntObjectInspector
                }));
    }

    // 5. 测试null输入
    @Test
    void testNullInput() throws HiveException {

        assertEquals("", evaluateIp(null));
    }

    // 6. 测试空字符串
    @Test
    void testEmptyInput() throws HiveException {

        assertEquals("", evaluateIp(""));
    }

    // 7. 测试纯空格输入
    @Test
    void testBlankInput() throws HiveException {

        assertEquals("", evaluateIp("   "));
    }

    // 8. 测试Hadoop Text类型输入
    @Test
    void testWritableInput() throws Exception {

        udf.initialize(new ObjectInspector[]{
                PrimitiveObjectInspectorFactory
                        .writableStringObjectInspector
        });

        assertEquals("", evaluateIp(new Text("")));
    }

    // 9. 测试函数表达式显示
    @Test
    void testDisplayString() {

        assertEquals(
                "get_city_by_ip(client_ip)",
                udf.getDisplayString(
                        new String[]{"client_ip"}));
    }
}