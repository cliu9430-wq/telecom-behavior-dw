package com.telecom.behavior.udf;

import org.apache.hadoop.hive.ql.exec.UDFArgumentException;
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

class UrlHandlerUdfTest {

    private UrlHandlerUdf udf;

    // ==================================================
    // 一、测试环境初始化
    // ==================================================

    @BeforeEach
    void setUp() throws UDFArgumentException {

        // 1. 创建待测试的UDF实例
        udf = new UrlHandlerUdf();

        // 2. 构造输入参数的类型检查器
        ObjectInspector[] inspectors = {
                PrimitiveObjectInspectorFactory.javaStringObjectInspector
        };

        // 3. 初始化UDF
        udf.initialize(inspectors);
    }

    // ==================================================
    // 二、公共测试辅助方法
    // ==================================================

    private Object evaluateUrl(String url) throws HiveException {

        // 1. 模拟Hive封装实际输入数据
        GenericUDF.DeferredObject[] arguments = {
                new GenericUDF.DeferredJavaObject(url)
        };

        // 2. 调用UDF并返回实际结果
        return udf.evaluate(arguments);
    }

    // ==================================================
    // 三、正常功能测试
    // ==================================================

    // T01：测试无需清洗的URL
    @Test
    void testUnchangedUrl() throws HiveException {
        assertEquals(
                "http://example.com/",
                evaluateUrl("http://example.com/")
        );
    }

    // T02：测试HTTPS协议转换
    @Test
    void testHttpsConversion() throws HiveException {
        assertEquals(
                "http://example.com/",
                evaluateUrl("https://example.com/")
        );
    }

    // T03：测试查询参数截取
    @Test
    void testRemoveQueryParameters() throws HiveException {
        assertEquals(
                "http://example.com/",
                evaluateUrl("http://example.com/?id=123")
        );
    }

    // T04：测试协议转换与查询参数截取
    @Test
    void testCombinedCleaning() throws HiveException {
        assertEquals(
                "http://example.com/",
                evaluateUrl("https://example.com/?id=123")
        );
    }

    // ==================================================
    // 四、边界情况测试
    // ==================================================

    // T05：测试NULL输入
    @Test
    void testNullInput() throws HiveException {
        assertEquals("", evaluateUrl(null));
    }

    // T06：测试空字符串
    @Test
    void testEmptyInput() throws HiveException {
        assertEquals("", evaluateUrl(""));
    }

    // T07：测试问号位于字符串首位
    @Test
    void testLeadingQuestionMark() throws HiveException {
        assertEquals("", evaluateUrl("?id=123"));
    }

    // ==================================================
    // 五、异常参数测试
    // ==================================================

    // T08：测试参数数量不足
    @Test
    void testTooFewArguments() {

        ObjectInspector[] inspectors = {};

        assertThrows(
                UDFArgumentLengthException.class,
                () -> new UrlHandlerUdf().initialize(inspectors)
        );
    }

    // T09：测试参数数量过多
    @Test
    void testTooManyArguments() {

        ObjectInspector[] inspectors = {
                PrimitiveObjectInspectorFactory.javaStringObjectInspector,
                PrimitiveObjectInspectorFactory.javaStringObjectInspector
        };

        assertThrows(
                UDFArgumentLengthException.class,
                () -> new UrlHandlerUdf().initialize(inspectors)
        );
    }

    // T10：测试错误的参数类型
    @Test
    void testInvalidArgumentType() {

        ObjectInspector[] inspectors = {
                PrimitiveObjectInspectorFactory.javaIntObjectInspector
        };

        assertThrows(
                UDFArgumentTypeException.class,
                () -> new UrlHandlerUdf().initialize(inspectors)
        );
    }

    // ==================================================
    // 六、类型兼容性测试
    // ==================================================

    // T11：测试Hadoop Text类型输入
    @Test
    void testWritableStringInput() throws HiveException {

        // 1. 创建独立的UDF实例
        UrlHandlerUdf writableUdf = new UrlHandlerUdf();

        // 2. 使用Writable字符串类型检查器
        ObjectInspector[] inspectors = {
                PrimitiveObjectInspectorFactory.writableStringObjectInspector
        };

        // 3. 初始化UDF
        writableUdf.initialize(inspectors);

        // 4. 构造Hadoop Text类型输入
        GenericUDF.DeferredObject[] arguments = {
                new GenericUDF.DeferredJavaObject(
                        new Text("https://example.com/?id=123")
                )
        };

        // 5. 执行UDF并验证结果
        assertEquals(
                "http://example.com/",
                writableUdf.evaluate(arguments)
        );
    }
}