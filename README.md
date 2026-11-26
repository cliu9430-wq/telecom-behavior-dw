# 电信用户行为分析数据仓库

Telecom User Behavior Data Warehouse

## 1. 项目简介

本项目以电信用户行为日志为业务数据来源，基于 Hadoop 生态构建离线数据仓库，实现从日志生成、数据采集、分布式存储到数据清洗、分层建模及指标分析的完整数据处理流程。

项目采用三节点分布式集群，结合 Hive on Spark 实现离线数据处理，并通过 SQL 与 Shell 脚本完成数仓建设及批量数据加载。

## 2. 技术栈

| 技术组件 | 版本 | 主要用途 |
|---|---|---|
| Ubuntu | 24.04.4 LTS ARM64 | 集群运行环境 |
| JDK | 8 | Java运行环境 |
| Hadoop | 3.3.3 | 分布式存储与资源调度 |
| Hive | 3.1.2 | 数据仓库与SQL数据处理 |
| Spark | 3.0.0 | 分布式计算引擎 |
| Flume | 1.10.1 | 用户行为日志采集 |
| Redis | 8.10.2 | 支撑模拟业务数据生成 |
| MySQL | 8.0.46 | Hive元数据存储 |
| DataGrip | — | SQL开发与远程查询 |
| Shell | Bash | 批量数据加载与任务执行 |
| Git | — | 工程代码版本管理 |

## 3. 项目架构

项目整体数据处理流程如下：

```mermaid
flowchart TD
    A[用户行为日志生成系统] --> B[Flume]
    B --> C[HDFS Origin]
    C --> D[ODS 原始数据层]
    D -.-> E[DWD 明细数据层]
    E -.-> F[DWS 汇总数据层]
    F -.-> G[ADS 应用数据层]

    H[DataGrip] --> I[HiveServer2]
    I --> J[Hive]
    J --> K[MySQL Metastore]
    J --> L[Spark on YARN]
    L --> M[HDFS]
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
| DWD | 数据解析、清洗及明细建模 | 待建设 |
| DWS | 面向业务主题的数据汇总 | 待建设 |
| ADS | 面向业务分析的指标输出 | 待建设 |

其中，Origin为数仓接入前的原始数据存储区域，不属于正式的数仓分层。

## 6. 工程目录结构

```text
telecom-behavior-dw/
├── conf/                           # 组件配置文件（预留）
├── docs/                           # 项目技术文档（预留）
├── scripts/                        # 数据处理脚本
│   └── ods/
│       └── origin_to_ods_init_behavior_log.sh
├── sql/                            # 数仓SQL代码
│   ├── 00_init_database.sql
│   └── ods/
│       └── ods_behavior_log.sql
├── .gitignore
└── README.md
```

项目采用本地开发、Git版本管理与远程集群执行相结合的开发模式。SQL通过DataGrip连接HiveServer2执行，Shell脚本通过SSH相关工具部署至Linux集群执行。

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
- 验证正常条件下重复执行脚本不会产生重复加载的数据。
- 完成分区完整性及数据量核验。

当前ODS层数据规模：

| 指标 | 数值 |
|---|---|
| 数据起始日期 | 2026-11-02 |
| 数据结束日期 | 2026-11-08 |
| 日期分区数 | 7 |
| 每日行为日志数 | 5,000 |
| 行为日志总数 | 35,000 |

