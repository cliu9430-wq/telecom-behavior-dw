# 电信用户行为分析数据仓库

**Telecom User Behavior Data Warehouse**

一个运行在三节点 ARM64 集群上的离线数仓项目。以模拟上网行为日志为输入，使用 Hadoop、Hive on Spark 和 Java UDF 完成清洗与分层建模，再用 DataX 将应用指标同步至 MySQL，由 Metabase 提供交互式分析。

## 项目成果

| 工程结果 | 验收记录 |
|---|---|
| 输入规模 | 2026-11-02 至 2026-11-08，每日 5,000 条，共 35,000 条模拟日志 |
| 数仓模型 | 5 层、16 张正式表、91 个业务日期分区 |
| Hive UDF | 2 个函数，51 项单元测试和 6 项 Redis 集成测试通过 |
| 应用与服务 | 6 张 ADS 表、14 个派生指标字段、6 张 MySQL 服务表 |
| 精确对账 | Hive 和 MySQL 两侧各 13,345 条记录，六张表全字段一致 |
| 可视化 | 4 张 KPI 卡片、6 张分析图表，统一业务日期筛选 |

## 仪表盘

![电信用户行为分析仪表盘总览](docs/images/dashboard/dashboard_overview.png)

筛选器支持单日和连续日期范围。10 张卡片根据所选日期重新计算聚合和排名。

- [多维分析截图](docs/images/dashboard/dashboard_detail.png)
- [单日筛选截图](docs/images/dashboard/dashboard_date_filter.png)
- [连续日期筛选截图](docs/images/dashboard/dashboard_date_range.png)

## 数据流与运行架构

```mermaid
flowchart LR
    SIM["模拟日志生成"] --> FL["Flume"]
    FL --> ORG["HDFS Origin"]
    ORG --> ODS["ODS 原始日志"]
    ODS --> DWD["DWD 行为明细"]
    DWD --> DWS["DWS 公共汇总"]
    DWS --> ADS["ADS 业务指标"]
    DWD --> URL["DIM URL"]
    URL --> ADS
    DATE["Python 日期维度"] --> DIM["DIM 日期 / 地域"]
    AREA["地域参考 TSV"] --> DIM
    DIM --> ADS
    REDIS["Redis 地域集合"] --> UDF["Java Hive UDF"]
    REDIS --> SIM
    UDF --> DWD
    ADS --> DATAX["DataX"]
    DATAX --> MYSQL["MySQL 服务层"]
    MYSQL --> BI["Metabase"]
```

ODS 通过 HDFS Staging 加载，原始 Origin 文件保留。Hive 负责 SQL 与元数据，Spark 通过 YARN 执行计算，MySQL 分别存储 Hive Metastore 和独立的业务服务库。Metabase 查询 MySQL 服务层，BI 交互无需启动 Hive 任务。

### 技术栈

以下为项目实验环境记录。

| 组件 | 版本及用途 |
|---|---|
| Ubuntu | 24.04.4 LTS ARM64，虚拟机操作系统 |
| Hadoop | 3.3.3，HDFS 存储与 YARN 调度 |
| Hive / Spark | 3.1.2 / 3.0.0，离线建模和计算 |
| Flume / Redis | 1.10.1 / 8.10.2，日志采集和参考数据访问 |
| MySQL / DataX | 8.0.46 / 3.0（202308 发行包），分别负责元数据及服务存储和跨源同步 |
| Java / Maven / JUnit | JDK 8 / Maven 3.10.2 / JUnit 5.11.4，UDF 开发和测试 |
| Python / Bash | Python 3.12 与 Bash，日期维度、对账和批量任务 |
| Metabase | Mac 宿主机独立运行，使用 Java 25 |

### 集群部署

宿主机为 MacBook Air M2（16 GB），使用 VMware Fusion 部署三台 Ubuntu ARM64 虚拟机。

| 节点 | 资源 | 角色 |
|---|---|---|
| `hadoop01` | 2 vCPU / 4 GB | NameNode、DataNode、ResourceManager、NodeManager |
| `hadoop02` | 2 vCPU / 3 GB | SecondaryNameNode、DataNode、NodeManager、DataX |
| `hadoop03` | 2 vCPU / 3 GB | DataNode、NodeManager、MySQL、Redis、Flume、Hive、Spark、HiveServer2 |
| Mac 宿主机 | — | DataGrip、Java 和 Python 开发、Metabase |

HDFS 配置三副本。节点使用固定地址、主机名解析、SSH 免密及时间同步。分层 ETL 和 DataX 同步均按日期、主题串行，降低本地小集群的资源竞争。

## 数仓分层

| 层级 | 表数 | 实验记录数 | 粒度与职责 |
|---|---:|---:|---|
| ODS | 1 | 35,000 | 每条原始 JSON 日志一行，按日期接入 |
| DWD | 1 | 35,000 | 每次行为一行，解析字段、标准化 URL、补充模拟地域 |
| DIM | 3 | 2,605 | 日期、地域、URL 公共维度 |
| DWS | 5 | 47,693 | 日级主题预聚合，沉淀可复用指标 |
| ADS | 6 | 13,345 | 面向业务主题组织字段、分类和派生指标 |

Origin 是原始文件与参考数据的接入区。ODS 使用 TEXTFILE，DWD、DIM、DWS 和 ADS 使用 ORC + Snappy。DIM 全量更新，其余正式表按业务日期分区。批处理支持覆盖重跑，ODS 首次手工追加与批量覆盖的区别见[部署说明](docs/deployment.md)。

### 表与业务粒度

| 层级 | 表 | 粒度 |
|---|---|---|
| ODS | `ods_behavior_log` | 一条原始日志 |
| DWD | `dwd_behavior_log` | 一次上网行为 |
| DIM | `dim_date` | 自然日 |
| DIM | `dim_area` | 省份 + 城市 |
| DIM | `dim_url` | 标准化 URL |
| DWS | `dws_behavior_overview_1d` | 日期 |
| DWS | `dws_behavior_hour_1d` | 日期 + 小时 |
| DWS | `dws_behavior_device_1d` | 日期 + 设备 |
| DWS | `dws_behavior_area_network_1d` | 日期 + 省份 + 城市 + 网络类型 |
| DWS | `dws_behavior_url_network_device_1d` | 日期 + URL + 网络类型 + 终端类型 |
| ADS | `ads_behavior_overview_1d` | 日期 |
| ADS | `ads_behavior_hour_1d` | 日期 + 小时 |
| ADS | `ads_behavior_city_1d` | 日期 + 省份 + 城市 |
| ADS | `ads_url_network_1d` | 日期 + URL + 网络类型 |
| ADS | `ads_url_terminal_1d` | 日期 + URL + 终端类型 |
| ADS | `ads_behavior_device_1d` | 日期 + 设备活跃等级 |

DWS 从 DWD 按各主题粒度聚合。ADS 复用这些汇总结果，城市主题按省份和城市关联地域维度，两个 URL 主题关联 URL 维度，URL 网络主题还使用日期维度。各主题的数据粒度不同，表记录数表示各层模型规模。

### 公共汇总与应用主题

```mermaid
flowchart LR
    DWD["DWD 行为明细"] --> OVER["DWS 日概况"]
    DWD --> HOUR["DWS 日小时"]
    DWD --> AREA["DWS 日地域网络"]
    DWD --> URL["DWS 日 URL 网络终端"]
    DWD --> DEVICE["DWS 日设备"]

    OVER --> AOVER["ADS 访问概况"]
    OVER --> AHOUR["ADS 小时访问"]
    HOUR --> AHOUR
    OVER --> ACITY["ADS 城市访问"]
    AREA --> ACITY
    URL --> ANET["ADS URL 网络分布"]
    URL --> ATERM["ADS URL 终端分布"]
    DEVICE --> ADEV["ADS 设备活跃度"]

    DIMA["DIM 地域"] --> ACITY
    DIMD["DIM 日期"] --> ANET
    DIMU["DIM URL"] --> ANET
    DIMU --> ATERM
```

## 代表性工程实践

### 按数据分布设计维度和指标

- 在 9,583 个设备 ID 中，6,593 个对应多种设备类型。因此保留明细中的设备类型，用于分组统计，避免将其建成设备的固定属性。
- 地域使用省份与城市复合键。IP UDF 将固定地域集合排序后进行确定性哈希映射，用于模拟分布。URL UDF 去除查询参数并统一 HTTP 和 HTTPS 前缀。
- 每日独立设备数作为当日基数，跨日累加得到设备日数。设备日均访问次数用累计访问次数除以累计设备日数。设备活跃等级按单设备单日访问次数划分为 1 次、2 次和至少 3 次。
- 时间归属和小时分桶使用 Asia/Shanghai 业务时区。固定七天覆盖核验由显式 `STACK` 日期集合驱动，能够报告全部来源共同缺失的一天。

### 权衡存储和查询成本

同样的 35,000 条记录，ODS JSON 文本逻辑大小约 6.54 MiB，DWD ORC + Snappy 约 1.56 MiB，约减少 76.13%。结果来自数据结构和存储格式的共同变化。

DWS 五表另占约 1.33 MiB，用于复用日级指标。日总览基准从 35,000 条明细转为读取 7 条汇总记录，实验中日总览和小时场景耗时下降，地域网络场景耗时增加。完整结果、计时方法及局限见[工程笔记](docs/engineering-notes.md)。

### 核验重跑和跨源一致性

- DWS 的七天全量重跑在 47,693 条记录上通过多重集比较。ADS 在 2026-11-03 验证了 1,913 条记录的 MapReduce / Spark 一致性和 Spark 重复加工。
- DataX 的代表日重复同步后，六张服务表的七天导出仍与 Hive 基准全字段匹配。对账以 `Decimal` 和 `Counter` 保留十进制精度及重复次数。
- 日期覆盖和时区修复完成后，在 Hive on Spark 上通过 9 条回归查询。核验入口、基线保护与清理顺序见[数据质量与验证](docs/data-quality.md)。

## DataX、MySQL 与 Metabase

DataX 从 ADS 的 ORC 文件提取数据，按照业务日期补齐分区列后写入 MySQL。六张服务表使用 InnoDB、`DATE` 业务日期和对应业务主键，保留 `BIGINT` 和 `DECIMAL` 精度。

同步脚本先校验整批日期与六表源文件，静默读取同步账户口令，再生成受限权限的任务 JSON。各表按日期删除后插入。成功重跑可覆盖同一天，写入失败后的补跑及对账要求见[数据质量与验证](docs/data-quality.md)。

### KPI 与图表

| KPI | 本次七天结果 |
|---|---:|
| 累计访问次数 | 35,000 |
| 日均活跃设备数 | 3,886.57 |
| 累计活跃设备日数 | 27,206 |
| 设备日均访问次数 | 1.2865 |

| 图表 | 服务数据来源 |
|---|---|
| 小时访问趋势 | `ads_behavior_hour_1d` |
| 网络类型分布 | `ads_behavior_overview_1d` |
| 城市访问 TOP 10 | `ads_behavior_city_1d` |
| 访问主机 TOP 10 | `ads_url_network_1d` |
| 终端类型分布 | `ads_url_terminal_1d` |
| 设备活跃度 | `ads_behavior_device_1d` |

原生 SQL 在 [sql/visualization](sql/visualization/) 中。Metabase 的 Field Filter 将 `biz_date` 绑定至各服务表的 `dt`。

## 运行入口

下列命令对应原实验部署路径。先完成组件配置、HDFS 输入准备、建表、UDF 注册及日期和地域维度初始化，具体顺序见[部署与复现](docs/deployment.md)。

### 接入、明细与汇总

```bash
bash /bigdata/scripts/ods/origin_to_ods_init_behavior_log.sh 2026-11-02 2026-11-08
bash /bigdata/scripts/dwd/ods_to_dwd_behavior_log.sh 2026-11-02 2026-11-08
bash /bigdata/scripts/dws/dwd_to_dws_behavior.sh 2026-11-02 2026-11-08
bash /bigdata/scripts/ads/dws_to_ads_behavior.sh 2026-11-02 2026-11-08
```

日期和地域维度可预先准备。URL 维度依赖 DWD，必须在 ADS 计算前加载。首次 ODS 初始化只执行建表段，再使用批量入口加载。

### 业务同步与对账

在 `hadoop02` 运行同步脚本。以下示例覆盖一个业务日期。

```bash
bash /bigdata/scripts/serving/ads_to_mysql.sh 2026-11-03 2026-11-03
```

从仓库根目录运行本地 CSV 对账。该脚本的固定记录数用于本项目七天验收数据。

```bash
python3 scripts/serving/validate_serving_data.py
```

## 仓库结构与文档

```text
conf/datax/         六张 ADS 到 MySQL 的同步模板
scripts/
  ods/              Origin 到 ODS 批量接入
  dwd/              明细 ETL
  dim/              日期维度生成与验证
  dws/、ads/        公共汇总与应用层批任务
  serving/          DataX 批同步与本地 CSV 对账
sql/
  00_init_database.sql
  ods/、dwd/、dim/  建表、变换与质量验证
  dws/、ads/        主题加工、指标和幂等性验证
  exploration/      数据画像与业务建模
  serving/          MySQL 数据库、服务表及验证
  visualization/    Metabase 原生 SQL
udf/                Maven 工程与 Java UDF 测试
docs/               详细文档及仪表盘截图
```

| 文档 | 内容 |
|---|---|
| [部署与复现](docs/deployment.md) | 组件、外部输入、连接配置、安装与运行顺序 |
| [数据质量与验证](docs/data-quality.md) | 数据契约、各层验收、幂等性、同步与精确对账 |
| [工程笔记](docs/engineering-notes.md) | ARM64、Hive on Spark、故障排查、日期覆盖、凭据和性能实验 |

## 项目来源与说明

### 课程来源与自主扩展

本项目以 B 站课程 [大数据项目实战_电信用户行为分析](https://www.bilibili.com/video/BV1bd4y1i7Zd/) 为学习与实践基础，沿用课程的电信用户行为分析业务场景，以及城市访问量、URL 网络类型和 URL 终端类型三个原始分析主题。

在此基础上，结合实际硬件环境和数据分布进行了自主实现与工程化扩展，主要包括：

- **环境适配**：ARM64 环境下的三节点集群部署与组件兼容性处理。
- **数仓建模**：完善五层数仓模型，设计公共维度与 DWS 主题汇总，扩展整体访问、小时趋势和设备活跃度等分析主题。
- **工程质量**：建设数据质量核验体系，开展幂等性、跨执行引擎一致性及跨源精确对账实验。
- **数据链路**：实现批量 ETL、DataX 同步、MySQL 数据服务层与 Metabase 可视化，并完善同步安全性与可靠性。
- **工程实践**：记录实际建设中的故障排查、性能对比实验及技术取舍。

### 复现范围与实施边界

本仓库提供数仓代码、任务脚本、同步配置模板、技术文档及仪表盘截图。模拟日志生成器、原始数据、地域种子数据、第三方组件发行包、课程资料及私有配置需另行准备。

使用符合数据契约的等价输入可以复现加工流程；复现本文展示的具体实验数字，需要使用相同的源数据和地域集合。详细要求见[部署与复现](docs/deployment.md)。

本项目面向资源受限环境下的单集群离线数仓实战。设备 ID 与地域均采用模拟分析口径，实验结果适用于当前数据规模和资源条件。DataX 同步的原子性、异常恢复及其他工程实施边界见[工程笔记](docs/engineering-notes.md)。

### 致谢

感谢原课程作者提供的业务场景、技术思路与学习参考。本项目用于个人技术学习、工程实践与成果展示。