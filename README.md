# 电信用户行为分析数据仓库

Telecom User Behavior Data Warehouse

## 1. 项目简介

本项目以电信用户行为日志为业务数据来源，基于 Hadoop 生态构建离线数据仓库，实现从日志生成、数据采集、分布式存储到数据清洗、分层建模及指标分析的完整数据处理流程。

项目采用三节点分布式集群，结合 Hive on Spark 实现离线数据处理，通过 Hive SQL、Java UDF 与 Shell 脚本完成数据转换、分层建模、参数化批量 ETL 及数据质量核验。

## 2. 技术栈

| 技术组件 | 版本 | 主要用途 |
|---|---|---|
| Ubuntu | 24.04.4 LTS ARM64 | 集群运行环境 |
| JDK | 8 | Java运行环境 |
| Hadoop | 3.3.3 | 分布式存储与资源调度 |
| Hive | 3.1.2 | 数据仓库与SQL数据处理 |
| Spark | 3.0.0 | 分布式计算引擎 |
| Flume | 1.10.1 | 用户行为日志采集 |
| Redis | 8.10.2 | 模拟业务数据生成及地域参考数据存储 |
| MySQL | 8.0.46 | Hive元数据存储 |
| Java | 8 | Hive UDF组件开发 |
| Maven | 3.10.2 | Java项目构建及依赖管理 |
| JUnit | 5.11.4 | UDF单元测试及集成测试 |
| ORC | — | 结构化数据列式存储 |
| Snappy | — | 数据压缩 |
| DataGrip | — | SQL开发与远程查询 |
| IntelliJ IDEA | — | Java开发与测试 |
| Shell | Bash | 批量ETL及任务执行 |
| Git | — | 工程代码版本管理 |

## 3. 项目架构

项目整体数据处理流程如下：

```mermaid
flowchart TD
    A[用户行为日志生成系统] --> B[Flume]
    B --> C[HDFS Origin]
    C --> D[ODS 原始数据层]
    D --> E[DWD 明细数据层]
    E -.-> F[DWS 汇总数据层]
    F -.-> G[ADS 应用数据层]

    H[DataGrip] --> I[HiveServer2]
    I --> J[Hive]
    J --> K[MySQL Metastore]
    J --> L[Spark on YARN]
    L --> M[HDFS]

    N[Redis] --> A
    N --> O[IP地域映射UDF]
    O --> E
    P[URL标准化UDF] --> E

    Q[Shell批量任务] --> R[Hive CLI]
    R --> J
```

其中，虚线表示尚待建设的数据处理环节。

## 4. 集群部署

基于 VMware Fusion 在 Apple Silicon 平台搭建三节点 Ubuntu ARM64 分布式集群。

| 节点 | CPU | 内存 | 主要组件及服务 |
|---|---|---|---|
| hadoop01 | 2核 | 4GB | NameNode、DataNode、ResourceManager、NodeManager |
| hadoop02 | 2核 | 3GB | SecondaryNameNode、DataNode、NodeManager |
| hadoop03 | 2核 | 3GB | DataNode、NodeManager、MySQL、Redis、Flume、Hive、Spark、HiveServer2 |

集群采用固定IP、主机名解析、SSH免密通信及时间同步机制，实现分布式组件协同运行。

## 5. 数仓分层设计

项目采用分层数据仓库架构，按照数据处理职责划分不同层级。

| 层级 | 定位 | 建设状态 |
|---|---|---|
| Origin | 原始日志存储，保留采集数据 | 已完成 |
| ODS | 原始数据接入与分区管理 | 已完成 |
| DWD | 数据解析、清洗及明细建模 | 已完成 |
| DWS | 面向业务主题的数据汇总 | 待建设 |
| ADS | 面向业务分析的指标输出 | 待建设 |

其中，Origin为数仓接入前的原始数据存储区域，不属于正式的数仓分层。

## 6. 工程目录结构

```text
telecom-behavior-dw/
├── conf/                           # 组件配置文件（预留）
├── docs/                           # 项目技术文档（预留）
├── scripts/                        # 数据处理脚本
│   ├── ods/
│   │   └── origin_to_ods_init_behavior_log.sh
│   └── dwd/
│       └── ods_to_dwd_behavior_log.sh
├── sql/                            # 数仓SQL代码
│   ├── 00_init_database.sql
│   ├── ods/
│   │   └── ods_behavior_log.sql
│   └── dwd/
│       ├── 00_register_udf.sql
│       ├── 01_validate_udf.sql
│       ├── 02_create_dwd_behavior_log.sql
│       ├── 03_load_dwd_behavior_log.sql
│       ├── 04_etl_dwd_behavior_log.sql
│       └── 05_validate_dwd_behavior_log.sql
├── udf/                            # Hive UDF组件
│   ├── pom.xml
│   └── src/
│       ├── main/                   # UDF及辅助组件源代码
│       └── test/                   # 单元测试及集成测试
├── .gitignore
└── README.md
```

项目采用本地开发、Git版本管理与远程集群执行相结合的开发模式。

- SQL通过DataGrip连接HiveServer2进行开发、调试及数据核验。
- Java UDF通过IntelliJ IDEA开发，使用Maven完成测试、构建及依赖管理。
- UDF及运行依赖部署至HDFS，并注册为Hive永久函数。
- 正式ETL SQL及Shell脚本通过SCP部署至Linux集群，由Hive CLI执行批量数据处理任务。

## 7. 已实现功能

### 7.1 分布式集群与组件集成

- 完成三节点Hadoop分布式集群部署。
- 完成Redis、Flume、Hive、MySQL及Spark组件部署与集成。
- 实现Hive on Spark分布式计算。
- 完成HiveServer2与DataGrip远程开发环境集成。
- 实现共享会话、Spark计算资源复用及计算引擎自动初始化。

### 7.2 数据生成与采集

- 生成连续7天的模拟电信用户行为日志。
- 通过Flume将日志采集至HDFS。
- 按日期组织原始日志，实现原始数据保留与管理。

### 7.3 ODS层建设

- 创建Hive数仓数据库及ODS外部表。
- 采用日期分区管理用户行为日志。
- 设计Origin → Staging → ODS的数据加载流程，保留原始日志。
- 编写支持日期范围、参数校验、异常退出及分区覆盖加载的Shell脚本。
- 验证正常条件下重复执行脚本不会造成记录数量累积。
- 完成分区完整性及数据量核验。

当前ODS层数据规模：

| 指标 | 数值 |
|---|---|
| 数据起始日期 | 2026-11-02 |
| 数据结束日期 | 2026-11-08 |
| 日期分区数 | 7 |
| 每日行为日志数 | 5,000 |
| 行为日志总数 | 35,000 |

### 7.4 Hive UDF组件开发与部署

基于Hive GenericUDF接口开发自定义函数，实现URL标准化及IP模拟地域映射。

| UDF函数 | 主要功能 |
|---|---|
| url_trans_udf | 去除URL查询参数，统一HTTP及HTTPS协议前缀 |
| get_city_by_ip | 基于确定性哈希算法及Redis地域参考数据生成模拟地域属性 |

主要实现：

- 使用GenericUDF接口实现参数类型校验、空值处理及业务转换逻辑。
- 将Redis连接配置与Java源代码分离，避免在代码中硬编码连接凭据。
- 对Redis地域参考数据进行格式校验、去重及确定性排序。
- 采用延迟初始化及实例级缓存机制，避免逐条记录访问Redis。
- 使用Maven管理项目依赖、测试及JAR构建。
- 完成51项单元测试及6项Redis集成测试。
- 将UDF及运行依赖部署至HDFS，注册为Hive永久函数。
- 基于35,000条ODS记录验证UDF转换结果及跨日期映射一致性。

实际数据验证结果：

| 指标 | 数值 |
|---|---:|
| 验证记录数量 | 35,000 |
| URL发生转换的记录数量 | 21,532 |
| URL转换比例 | 61.52% |
| 地域参考组合数量 | 497 |
| 省级地域类别数量 | 34 |
| 跨日期出现的IP数量 | 116 |
| IP地域映射不一致数量 | 0 |

当前IP地域映射用于模拟业务分析场景，不代表真实IP地理位置识别。

### 7.5 DWD层建设

基于ODS原始JSON日志构建结构化用户行为明细表，为后续DWS主题汇总及ADS业务指标计算提供统一的数据基础。

**明细建模与数据转换**

- 保留一次用户上网行为的原始业务粒度。
- 使用Hive SQL完成JSON字段解析及数据类型转换。
- 调用自定义UDF完成URL标准化及模拟地域属性补充。
- 使用CTE组织数据解析、业务转换及目标表写入逻辑。
- 构建包含8个业务字段及1个日期分区字段的DWD外部表。
- 采用ORC列式存储及Snappy压缩优化数据存储。

**批量ETL与任务控制**

- 将ETL SQL与Shell任务控制逻辑分离。
- 通过Hive变量实现业务日期参数化。
- 实现日期有效性校验、SQL文件检查及源分区预检查。
- 支持指定日期及连续日期范围的批量ETL。
- 通过静态分区覆盖写入支持历史数据重跑。
- 实现任务状态输出、失败日期记录及异常退出。

**数据质量核验**

- 完成单日ETL功能验证及全量数据质量验收。
- 使用FULL OUTER JOIN实现ODS与DWD逐日记录数量对账。
- 检查字段完整性、URL转换规则及地域映射一致性。
- 验证事件时间戳与业务日期分区的一致性。
- 统计设备类型、网络接入类型及地域数据分布。
- 完成正常串行执行条件下的数量级幂等性验证。
- 检查HDFS物理文件及ORC实际存储结构。

DWD层建设结果：

| 指标 | 数值 |
|---|---:|
| 日期分区数 | 7 |
| 每日记录数 | 5,000 |
| 总记录数 | 35,000 |
| ODS与DWD记录数量差异 | 0 |
| 业务字段缺失数量 | 0 |
| URL标准化规则异常数量 | 0 |
| IP地域映射不一致数量 | 0 |
| 事件日期与分区日期不一致数量 | 0 |
| 重复加载数量核验 | 通过 |

**存储优化结果**

| 指标 | ODS | DWD |
|---|---:|---:|
| 存储格式 | TEXTFILE | ORC + Snappy |
| 记录数量 | 35,000 | 35,000 |
| 逻辑存储大小 | 6.54 MiB | 1.56 MiB |
| 三副本存储占用 | 19.61 MiB | 4.68 MiB |
| 平均单条记录存储开销 | 195.83 Bytes | 46.75 Bytes |

在保持记录数量一致并新增地域属性的情况下，DWD层逻辑存储空间较ODS层减少约76.13%。

该结果为JSON结构化转换、URL标准化、ORC编码及Snappy压缩共同作用的结果，并非单一压缩算法的独立压缩率。

当前数据质量核验主要用于开发测试及阶段性验收，尚未引入自动化质量监控、异常数据隔离及工作流调度机制。