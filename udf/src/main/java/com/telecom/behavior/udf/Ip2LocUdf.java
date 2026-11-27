package com.telecom.behavior.udf;

import org.apache.hadoop.hive.ql.exec.UDFArgumentException;
import org.apache.hadoop.hive.ql.exec.UDFArgumentLengthException;
import org.apache.hadoop.hive.ql.exec.UDFArgumentTypeException;
import org.apache.hadoop.hive.ql.metadata.HiveException;
import org.apache.hadoop.hive.ql.udf.UDFType;
import org.apache.hadoop.hive.ql.udf.generic.GenericUDF;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.StringObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.PrimitiveObjectInspectorFactory;

import java.io.IOException;
import java.util.List;

@UDFType(deterministic = false)
public class Ip2LocUdf extends GenericUDF {

    // 1. 定义输入参数检查器和地域映射对象
    private StringObjectInspector inputInspector;
    private transient IpAreaMapper mapper;

    // 2. 初始化UDF，检查输入参数并声明返回类型
    @Override
    public ObjectInspector initialize(ObjectInspector[] arguments)
            throws UDFArgumentException {

        if (arguments.length != 1) {
            throw new UDFArgumentLengthException(
                    "Ip2LocUdf requires exactly one argument.");
        }

        if (!(arguments[0] instanceof StringObjectInspector)) {
            throw new UDFArgumentTypeException(
                    0, "Ip2LocUdf requires a STRING argument.");
        }

        inputInspector = (StringObjectInspector) arguments[0];

        return PrimitiveObjectInspectorFactory
                .javaStringObjectInspector;
    }

    // 3. 延迟初始化地域映射对象
    private IpAreaMapper getMapper() throws HiveException {

        if (mapper == null) {

            try {

                // 加载并校验Redis连接配置
                RedisConfig config = RedisConfig.load();

                // 从Redis加载并预处理地域数据
                List<String> areas = AreaDataLoader.load(
                        config.getHost(),
                        config.getPort(),
                        config.getPassword());

                // 初始化地域映射器
                mapper = new IpAreaMapper(areas);

            } catch (IOException | RuntimeException e) {

                throw new HiveException(
                        "Failed to initialize area mapper.", e);
            }
        }

        return mapper;
    }

    // 4. 逐行执行地域映射
    @Override
    public Object evaluate(DeferredObject[] arguments)
            throws HiveException {

        Object input = arguments[0].get();

        if (input == null) {
            return "";
        }

        String ip = inputInspector.getPrimitiveJavaObject(input);

        if (ip == null || ip.trim().isEmpty()) {
            return "";
        }

        return getMapper().map(ip);
    }

    // 5. 返回函数表达式的显示名称
    @Override
    public String getDisplayString(String[] children) {

        return getStandardDisplayString(
                "get_city_by_ip", children);
    }
}