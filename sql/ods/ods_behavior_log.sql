
-- ============================================================
-- 文件名称：ods_behavior_log.sql
-- 所属层级：ODS（操作数据层）
-- 目标表名：behavior.ods_behavior_log
-- 数据来源：/behavior/origin/log/
-- 存储路径：/behavior/ods/ods_behavior_log/
-- 存储格式：TEXTFILE
-- 分区字段：dt（日志日期）
-- 数据粒度：每条记录对应一行原始JSON日志
-- 加载策略：保留Origin原始数据，复制至Staging后加载
-- 批量脚本：origin_to_ods_init_behavior_log.sh
-- ============================================================


-- ============================================================
-- 01. ODS层表结构设计与创建
-- ============================================================

-- 设计说明：
-- 1. 使用外部表，实现Hive元数据与HDFS数据文件的相对独立管理。
-- 2. 将完整JSON日志保存为line字段，保留原始数据形态。
-- 3. 按日志日期dt分区，支持每日独立加载、任务重跑及分区裁剪。
-- 4. 使用TEXTFILE存储格式，保持与原始文本日志一致。
-- 5. 显式指定LOCATION，实现数仓各层物理存储路径的统一管理。

CREATE EXTERNAL TABLE IF NOT EXISTS behavior.ods_behavior_log
(
    line STRING
)
PARTITIONED BY (dt STRING)
STORED AS TEXTFILE
LOCATION '/behavior/ods/ods_behavior_log';


-- ============================================================
-- 02. 表结构与初始状态验证
-- ============================================================

-- 查看behavior数据库下的所有表
SHOW TABLES IN behavior;

-- 检查ODS表的字段、分区定义、表类型及存储位置
DESCRIBE FORMATTED behavior.ods_behavior_log;

-- 检查已注册分区，首次建表后预期为空
SHOW PARTITIONS behavior.ods_behavior_log;

-- 检查表中的数据，首次加载前预期为空
SELECT *
FROM behavior.ods_behavior_log
LIMIT 10;


-- ============================================================
-- 03. 单日数据加载与验证
-- ============================================================

-- 加载日期：2026-11-02
-- 前置条件：已将对应日期的Origin日志复制至Staging目录。
-- LOAD DATA将Staging中的日志文件移入ODS目标分区，
-- 同时完成该日期分区的元数据注册。
--
-- 注意：以下为首次手动加载测试，采用追加加载方式。
-- 已完成初始化后不应直接重复执行，否则可能造成数据重复。

LOAD DATA INPATH '/behavior/staging/log/2026-11-02'
INTO TABLE behavior.ods_behavior_log
PARTITION (dt = '2026-11-02');

-- 检查分区是否成功注册
SHOW PARTITIONS behavior.ods_behavior_log;

-- 检查目标分区的详细元数据及实际存储位置
DESCRIBE FORMATTED behavior.ods_behavior_log
PARTITION (dt = '2026-11-02');

-- 抽样检查原始JSON日志及日期分区字段
SELECT line, dt
FROM behavior.ods_behavior_log
WHERE dt = '2026-11-02'
LIMIT 5;


-- ============================================================
-- 04. Hive on Spark计算引擎验证
-- ============================================================

-- 查看当前会话使用的计算引擎
SET hive.execution.engine;

-- 将当前会话的计算引擎切换为Spark
-- 此设置仅作用于当前Hive会话
SET hive.execution.engine=spark;

-- 确认计算引擎切换结果
SET hive.execution.engine;

-- 统计2026-11-02分区的日志记录数，预期为5000条
-- 同时验证DataGrip、HiveServer2、Spark与YARN的协同运行
SELECT COUNT(*) AS log_count
FROM behavior.ods_behavior_log
WHERE dt = '2026-11-02';

-- 重复执行上述查询，观察Spark会话复用相关的性能变化
-- 实测结果：首次查询约24秒，第二次查询不足2秒


-- ============================================================
-- 05. 历史数据批量加载
-- ============================================================

-- 本阶段通过Shell脚本完成，不在此处重复执行加载SQL。
--
-- 本地脚本：scripts/ods/origin_to_ods_init_behavior_log.sh
-- 部署节点：hadoop03
-- 部署目录：/bigdata/scripts/ods/
--
-- 加载流程：
-- Origin原始数据 -> Staging临时数据 -> ODS日期分区
--
-- 加载策略：
-- 使用LOAD DATA OVERWRITE进行分区级覆盖加载，
-- 在原始数据完整且加载成功的前提下，避免重复加载。
--
-- 已完成测试：
-- 1. 2026-11-03单日加载功能测试。
-- 2. 2026-11-03重复加载幂等性测试。
-- 3. 2026-11-04至2026-11-08批量加载测试。


-- ============================================================
-- 06. ODS层全量数据质量与完整性验证
-- ============================================================

-- 检查日期分区完整性
-- 预期结果：2026-11-02至2026-11-08，共7个分区
SHOW PARTITIONS behavior.ods_behavior_log;

-- 检查各日期分区的数据量
-- 预期结果：每个日期分区均包含5000条日志
SELECT dt, COUNT(*) AS log_count
FROM behavior.ods_behavior_log
GROUP BY dt
ORDER BY dt;

-- 检查全表数据量
-- 预期结果：35000条日志
SELECT COUNT(*) AS total_count
FROM behavior.ods_behavior_log;