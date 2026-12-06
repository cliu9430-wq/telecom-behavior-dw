# 部署与复现

[项目首页](../README.md) · [数据质量与验证](data-quality.md) · [工程笔记](engineering-notes.md)

本文记录代码对应的环境、输入契约和运行顺序。部署命令适用于自行准备的实验环境，运行前应按实际节点和路径调整。

## 环境与外部依赖

| 用途 | 原实验环境 |
|---|---|
| 三节点集群 | VMware Fusion，Ubuntu 24.04.4 LTS ARM64，节点资源见[项目首页](../README.md) |
| 分布式存储与计算 | JDK 8、Hadoop 3.3.3、Hive 3.1.2、Spark 3.0.0，Hive on Spark 通过 YARN 调度 |
| 日志与地域数据 | Flume 1.10.1、Redis 8.10.2 |
| 数据库与同步 | MySQL 8.0.46、DataX 3.0（202308 发行包） |
| 开发与批处理 | Maven 3.10.2、JUnit 5.11.4、Python 3.12、Bash、GNU `date` |
| BI | Mac 宿主机上的 Metabase 与独立 Java 25，具体 Metabase 版本待作者确认 |

需要自行安装组件，配置节点名解析、时间同步、HDFS、YARN、Hive CLI、HiveServer2 和 Spark。原实验使用三副本 HDFS。Hive Metastore 与业务服务库独立，即使共用一套 MySQL 实例也使用各自的库和账户。

安装包、机器配置、Flume agent、日志生成器、地域参考数据和 Redis 种子依赖仓库外的来源。以下最小契约可用于准备替代样本。替代样本可以演练同一流程，固定的行数、比例和 BI 结果来自原七天实验数据。

## 准备输入与连接配置

| 输入或配置 | 契约与存放位置 |
|---|---|
| 原始行为日志 | UTF-8，每行一个 JSON 对象，字段为 `client_ip`、`device_type`、`type`、`device`、`url` 和 `time`，其中 `time` 为 Unix 毫秒。Flume 将日志写入 HDFS `/behavior/origin/log/YYYY-MM-DD/`。业务日期按 Asia/Shanghai 解释。 |
| 地域 TSV | 无表头，列序 `city`、`province`、`region`，放入 HDFS `/behavior/origin/dim/area/`。同一 `province + city` 对应一个大区。 |
| Redis 地域参考 | `areas` 是 Set，成员为包含 `city` 和 `province` 字符串字段的 JSON。Redis 地域键集合应能与地域 TSV 对齐。历史集成测试按 497 个地域组合验收。 |
| 日期 TSV | 由本仓库脚本生成，放入 HDFS `/behavior/origin/dim/date/`，列序见[日期维度建表](../sql/dim/01_create_dim_date.sql)。 |
| ADS 同步模板 | [六个 JSON](../conf/datax/) 复制到 DataX 节点的 `/bigdata/conf/datax/`。调整各模板一致的 HDFS `defaultFS` 和 MySQL JDBC 地址。`DATAX_HOME` 默认 `/bigdata/server/datax`，可用 `DATAX_CONF_DIR` 指定模板目录。 |
| 业务账户 | DataX 账户可以向六张服务表插入、按日期删除，并具备连接和读取作业所需元数据的权限。Metabase 使用独立只读账户。账户创建和授权由部署者在 MySQL 环境完成。 |

原部署使用 `hadoop01:8020` 作为 HDFS NameNode。改变主机或路径时，需要同步调整永久函数注册 SQL、Hive DDL、Shell 部署路径和 DataX 模板。将仓库的 `scripts/`、`sql/` 分别部署到 `/bigdata/scripts/`、`/bigdata/sql/`，保留目录结构。

### Redis 连接

正式 UDF 支持环境变量 `REDIS_HOST`、`REDIS_PORT`、`REDIS_PASSWORD`，或者节点上的 `/bigdata/conf/udf/redis.properties`。任意一个 Redis 环境变量存在时采用环境变量配置，不混用文件中的值。正式 UDF 缺省端口为 `6379`。

在需要执行 UDF 的节点准备 Redis 连接，并让 Hive CLI、HiveServer2 及承载 Spark 任务的进程读到配置。私有文件应仅向运行账户开放。下面是字段示例。

```properties
redis.host=<redis-host>
redis.port=6379
redis.password=<由部署者在节点私有文件中填写>
```

仓库内的 `conf/udf/redis.properties` 已列入忽略规则。部署时使用节点私有目录，Redis 口令和 DataX 运行时任务文件均不作为版本控制输入。

### UDF 构建与测试

在 JDK 8 环境从仓库根目录执行以下命令，先运行单元测试，再构建和收集依赖。

```bash
mvn -f udf/pom.xml test
mvn -f udf/pom.xml package dependency:copy-dependencies -DincludeScope=runtime
```

默认 Surefire 规则运行 51 项单元测试，使用本地夹具。集成测试需要单独指定测试类。

```bash
mvn -f udf/pom.xml -Dtest=RedisConnectionIT test
```

运行集成测试前，在当前会话安全地设置 `REDIS_HOST`、`REDIS_PORT`、`REDIS_PASSWORD`，并准备可访问的 Redis 及原验收要求的 `areas` 数据。测试中的几项直接使用实验环境的固定 Redis 地址与端口，其他项通过环境变量连接。迁移到不同地址时，先检查并按需调整 [RedisConnectionIT.java](../udf/src/test/java/com/telecom/behavior/udf/RedisConnectionIT.java) 的固定地址用例。

`udf/target/hive-udf-1.0-SNAPSHOT.jar` 上传到 HDFS `/behavior/udf/`。将注册 SQL 指定的 `jedis-3.3.0.jar`、`commons-pool2-2.6.2.jar`、`fastjson2-2.0.1.jar` 从构建依赖中取出，上传到 `/behavior/udf/lib/`。永久函数的完整路径以[注册 SQL](../sql/dwd/00_register_udf.sql)为准。

## 建库、加载与同步顺序

### 1. 准备 Hive 对象与日期维度

在配置好 Hive CLI 的节点执行 [Hive 建库 SQL](../sql/00_init_database.sql)。ODS 只执行 [ODS SQL](../sql/ods/ods_behavior_log.sql) 的 **01 建表段**。运行 [UDF 注册 SQL](../sql/dwd/00_register_udf.sql)，再执行 [DWD 建表 SQL](../sql/dwd/02_create_dwd_behavior_log.sql)。DWS 和 ADS 分别执行各目录的 `*_create_*.sql`，加工和核验 SQL 留到对应阶段。

使用 Python 生成并核验日期维度 TSV。

```bash
python3 scripts/dim/generate_dim_date.py \
  --start-date 2026-01-01 --end-date 2030-12-31 \
  --output data/dim/generated/dim_date.tsv

python3 scripts/dim/validate_dim_date.py \
  --input data/dim/generated/dim_date.tsv \
  --start-date 2026-01-01 --end-date 2030-12-31
```

上传日期与地域 TSV 到各自 HDFS Origin 目录，每个目录只放本次要加载的文件。顺次执行[日期建表](../sql/dim/01_create_dim_date.sql)、[日期加载](../sql/dim/02_load_dim_date.sql)、[地域建表](../sql/dim/04_create_dim_area.sql)和[地域加载](../sql/dim/05_load_dim_area.sql)。URL 维度在 DWD 之后生成。

### 2. ODS 与 DWD

```bash
bash /bigdata/scripts/ods/origin_to_ods_init_behavior_log.sh 2026-11-02 2026-11-08
bash /bigdata/scripts/dwd/ods_to_dwd_behavior_log.sh 2026-11-02 2026-11-08
```

ODS 批任务先复制 Origin 至 Staging，再用 `LOAD DATA OVERWRITE` 装载当日分区。ODS SQL 的 **03 首次单日手工加载段**使用追加模式，仅在确认目标分区尚无当日数据、且已手工准备 Staging 时单独执行一次。重复使用该段可能追加重复记录。常规加载与补跑均使用覆盖脚本。

DWD 批任务调用参数化 [04 ETL](../sql/dwd/04_etl_dwd_behavior_log.sql)。[03 单日加载稿](../sql/dwd/03_load_dwd_behavior_log.sql) 包含一次写入，读取现有数据核验时间时只运行其中的诊断查询。

### 3. DIM URL、DWS、ADS

先建表并从 DWD 加工 URL 维度。确认日期、地域和 URL 维度就绪后运行下方批任务。 [URL 维度建表](../sql/dim/07_create_dim_url.sql) · [URL 维度加工](../sql/dim/08_etl_dim_url.sql)

```bash
bash /bigdata/scripts/dws/dwd_to_dws_behavior.sh 2026-11-02 2026-11-08
bash /bigdata/scripts/ads/dws_to_ads_behavior.sh 2026-11-02 2026-11-08
```

几个批任务都接收起止日期（包含两端）。原实验采用串行任务。进入下一层之前先通过对应的数据质量检查。

### 4. MySQL、DataX 与 Metabase

1. 在 MySQL 执行 [01 数据库初始化](../sql/serving/01_create_serving_database.sql) 和 [02 服务表建表](../sql/serving/02_create_serving_tables.sql)。
2. 在 `hadoop02` 以 Bash 运行以下命令，在提示时输入独立同步账户密码。示例覆盖一个业务日期。
3. 在 DataGrip 执行 [MySQL 质量核验](../sql/serving/03_validate_serving_tables.sql)，再按[精确对账说明](data-quality.md)复核导出。
4. 在 Mac 宿主机以适用的 Java 环境启动自行安装的 Metabase，配置 MySQL 只读连接。将 [10 个原生查询](../sql/visualization/) 建成卡片，在每个查询中把 `biz_date` 设置为 Field Filter，映射到相应服务表的 `dt`，再绑定同一个仪表盘日期筛选器。

```bash
bash /bigdata/scripts/serving/ads_to_mysql.sh 2026-11-03 2026-11-03
```

## 复现边界

- 仓库保留部署入口、代码和截图。模拟器、Flume 实验配置、课程素材、Redis 实验数据、原始日志、Metabase 应用数据库备份及外部组件均需另行准备。
- 正式 ETL 以日期参数运行。现有 DWD、DWS、ADS 完整性与 MySQL 验收 SQL 以及 Python 对账的预期数量服务于原七天数据。使用不同日期或样本时，核验范围、基准及预期行数都需一起调整。
- Metabase 卡片需要根据提供的 SQL 手动创建。原数据与地域列表齐备时才能复现截图中的数字。组件版本、流程和技术选择以本次本地实验为参照。
