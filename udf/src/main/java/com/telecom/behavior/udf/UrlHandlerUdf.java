package com.telecom.behavior.udf;

import org.apache.hadoop.hive.ql.exec.UDFArgumentLengthException;
import org.apache.hadoop.hive.ql.exec.UDFArgumentTypeException;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.StringObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.PrimitiveObjectInspectorFactory;
import org.apache.hadoop.hive.ql.exec.UDFArgumentException;
import org.apache.hadoop.hive.ql.metadata.HiveException;
import org.apache.hadoop.hive.ql.udf.generic.GenericUDF;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspector;

public class UrlHandlerUdf extends GenericUDF {
    private StringObjectInspector inputInspector;

    @Override
    public ObjectInspector initialize(ObjectInspector[] arguments)
            throws UDFArgumentException {

        // 1. 检查输入参数数量
        if (arguments.length != 1) {
            throw new UDFArgumentLengthException(
                    "UrlHandlerUdf requires exactly one argument.");
        }

        // 2. 检查输入参数类型
        if (!(arguments[0] instanceof StringObjectInspector)) {
            throw new UDFArgumentTypeException(
                    0, "UrlHandlerUdf requires a STRING argument.");
        }

        // 3. 保存输入参数的类型检查器
        inputInspector = (StringObjectInspector) arguments[0];

        // 4. 声明函数返回值类型为Java String
        return PrimitiveObjectInspectorFactory.javaStringObjectInspector;
    }

    @Override
    public Object evaluate(DeferredObject[] arguments) throws HiveException {

        // 1. 获取实际输入值
        Object input = arguments[0].get();

        // 2. 空值处理
        if (input == null) {
            return "";
        }

        // 3. 将Hive输入数据转换为Java字符串
        String url = inputInspector.getPrimitiveJavaObject(input);

        // 4. 去除URL查询参数
        int index = url.indexOf("?");
        if (index >= 0) {
            url = url.substring(0, index);
        }

        // 5. 统一URL协议
        if (url.startsWith("https://")) {
            url = "http://" + url.substring(8);
        }

        // 6. 返回清洗后的URL
        return url;
    }

    @Override
    public String getDisplayString(String[] children) {
        return getStandardDisplayString("url_trans_udf", children);
    }
}