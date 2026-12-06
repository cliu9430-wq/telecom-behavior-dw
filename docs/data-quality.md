# 数据质量与验证

[项目首页](../README.md) · [部署与复现](deployment.md) · [工程笔记](engineering-notes.md)

## 验收数据与契约

固定实验范围为 **2026-11-02 至 2026-11-08**，业务时区为 Asia/Shanghai。每天 5,000 条模拟行为，共 35,000 条。

| 数据 | 契约 |
|---|---|
| Origin / ODS | 一行一个 JSON 行为事件。ODS 保留日志原文，用 `dt` 存放业务日期。 |
| DWD | 一次行为一行，列为 `client_ip`、`device_type`、`type`、`device`、`url`、`city`、`province` 和 `ts`。`ts` 是 Unix 毫秒。 |
| 日期 DIM | `date_id` 是 `YYYY-MM-DD` 自然日。日期 TSV 按 DDL 的 11 列顺序写入，包含 ISO 周年、周数、周起始日和周末标识。 |
| 地域 DIM | 以 `province + city` 为键，包含大区。Redis 和 TSV 的地域键应对齐。 |
| URL DIM | 以标准化 URL 为键，用 Hive `parse_url()` 取得主机名及路径。 |
| 访问类别 | 原验收覆盖 `4G`、`5G`、`WIFI`，以及 `pc`、`mobile`。 |
| 服务层 | ADS 业务粒度及主键保留到 MySQL。`dt` 由 DataX 从业务日期补入最后一列，写为 MySQL `DATE`。 |

设备 ID 表示模拟设备。按日期累加独立设备数得到设备日数，周期独立设备数需要在该周期重新去重。访问量可在互斥分组间累加，平均值及比例应按相同粒度的分子、分母重算。

## 逐层核验

| 环节 | 入口与顺序 | 原实验验收 |
|---|---|---|
| ODS | [ODS SQL](../sql/ods/ods_behavior_log.sql) 的分区及数据完整性查询，只选查询段 | 7 个业务分区，每日 5,000 条 |
| DWD | [UDF SQL](../sql/dwd/01_validate_udf.sql) 和 [DWD 核验](../sql/dwd/05_validate_dwd_behavior_log.sql) | 记录守恒，字段、URL 转换、时间和地域映射核验通过 |
| DIM | [日期、地域、URL 单表检查](../sql/dim/) 后执行 [联合核验](../sql/dim/10_validate_dim_all.sql) | 1,826 个日期、497 个地域、282 个 URL。三维度联合关联前后均为 35,000 条，未匹配为 0。 |
| DWS | [各表的 validate SQL](../sql/dws/) 及 [跨表核验](../sql/dws/16_validate_dws_cross_table.sql) | 38 项单表规则、5 组跨表核验，五表共 47,693 条。V02、V03 以 V01 全日期通过为前置条件。 |
| ADS | [各表的 validate SQL](../sql/ads/) 及 [19 综合核验](../sql/ads/19_validate_ads_all.sql) | 7 组综合核验，六表共 13,345 条。先查 V01 分区和 V03 日期覆盖，再检查 V02.2、V04 等分项。 |
| MySQL 服务层 | [03 服务层核验](../sql/serving/03_validate_serving_tables.sql) 后执行本地精确对账 | 数量、日期范围及每日访问总量一致。V03 以 V01 六表日期完整通过为前置条件。 |
| Metabase | [原生 SQL](../sql/visualization/) 与仪表盘筛选 | 四项 KPI、六张图表通过全量、单日、连续日期范围及末日核验。 |

### 预期日期覆盖

DWD 第 3 节、DWS V01、ADS V03 使用固定七天的 `STACK` 集合，并将各来源的实际聚合结果左关联到该集合。即使同一天所有来源都缺数据，也会保留当天的核验行。缺失指标保留 `NULL`。

| 状态 | 解释 |
|---|---|
| `COMPLETE` | 所有来源有记录。各来源数字仍需通过指标比较。 |
| `PARTIAL_MISSING` | 至少一个来源缺失，结果为 `FAIL`。DWS 和 ADS 的 `observed_sources` 可帮助定位。 |
| `ALL_MISSING` | 当日所有来源缺失，结果为 `FAIL`。整个范围无数据时仍输出七行。 |

原验收数据应返回每层七行，实际日计数或日访问量均为 5,000。第一批修复已在真实 Hive on Spark 环境通过 9 条只读回归，包括正常覆盖、异常模拟、上海午夜边界及小时指标一致性。固定日期适用范围与执行异常记录见[工程笔记](engineering-notes.md)。

### 派生指标与精度

ADS 中计数使用 `BIGINT`，占比使用 `DECIMAL(12,6)`，平均值使用 `DECIMAL(18,4)`。通过分母合法性检查后，用以下反向乘积误差公式验证计算结果。

$$
|r \times d-n| \leq d \times \varepsilon
$$

其中 `r` 是派生指标、`d` 是分母、`n` 是分子。占比与平均值的舍入容差分别为 0.0000005 和 0.00005。

## 幂等性与跨引擎对比

使用独立的 `behavior_qa` 基线表保存同一批输入的旧结果。比较采用 `UNION ALL + GROUP BY + 来源标记`，按所有字段统计两侧出现次数，识别字段变化、缺失、多余与重复次数变化。

| 历史验收 | 业务范围 | 精确比较记录数 | 结果 |
|---|---|---:|---|
| DWS 全量 ETL 重跑 | 2026-11-02 至 2026-11-08 | 47,693 | 5 张表完全一致 |
| ADS MapReduce 与 Spark | 2026-11-03 | 1,913 | 6 张表完全一致 |
| ADS Spark 重复加工 | 2026-11-03 | 1,913 | 6 张表完全一致 |
| DataX 单日重复同步后全量对账 | 重跑 2026-11-03，比较七天 | 13,345 | 6 张表完全一致 |

两份幂等性 SQL 均需按以下顺序分段执行。 [DWS 幂等性 SQL](../sql/dws/17_validate_dws_idempotency.sql) · [ADS 幂等性 SQL](../sql/ads/20_validate_ads_idempotency.sql)

1. 检查同名快照是否已存在。建立快照并检查规模、范围和来源。已有快照需要先核对所属批次。
2. 用原基线执行重跑前多重集比较。
3. 在 SQL 文件之外执行约定日期的 ETL，保留原始快照。
4. 用原快照执行重跑后比较。全部表须为 `PASS`，差异组、缺失及多余记录均须为 0。
5. 完成最终分区与质量回归，再手动清理本次 QA 快照。

直接整文件执行只会把当前数据与刚建立的快照比较，无法证明重跑一致性。历史 ADS 基线来自切换 Spark 前的 MapReduce 加工。要复现该对比，需要从相同输入准备来源明确的 MapReduce 基线，并在隔离环境加工 Spark 结果。当前六个正式 ADS ETL 显式指定 Spark。

## DataX 同步验收

[同步脚本](../scripts/serving/ads_to_mysql.sh)在启动任何写入前，检查全部目标日期和全部六张 ADS 表的分区及可见文件。检查覆盖是否可列出文件、零字节文件和意外目录等元数据。源文件的 ORC 行数及业务一致性由 Hive 质量核验与同步后对账确认。

原七天基线同步包含 42 项任务，正式同步阶段记录为 469 秒。第二批安全与可靠性修复通过真实集群验收。同步中途失败时，已经完成的表不会回滚，失败表当天可能缺数据或仅写入部分记录。确认源分区完整并排除故障后，补跑失败日期六表及剩余日期，然后复核 MySQL 和 Hive 导出。

## Hive 与 MySQL 的精确对账

在仓库根目录准备以下文件。此目录由 Git 忽略。

```text
data/serving_validation/
  hive/<服务表名>.csv
  mysql/<服务表名>.csv
```

每侧各六个文件。Hive 源为 ADS 表，MySQL 源为同名服务表。导出同一七天范围，按约定列序排列字段，最后一列为 `dt`。使用 UTF-8，允许 BOM。可选择有表头或无表头格式。 [对账脚本中的列清单](../scripts/serving/validate_serving_data.py)

- 有表头时，首行必须与约定的列名及顺序完全相同。
- 无表头时，首条数据记录保留，并用末列 `YYYY-MM-DD` 的业务日期区分数据与错误表头。文本字段即使等于某个列名，也仍按数据处理。

```bash
python3 scripts/serving/validate_serving_data.py
```

脚本用 `Decimal` 归一化十进制字段，通过 `Counter` 比较全字段值与记录出现次数。CSV 行的排列顺序可以不同。缺行、多行、重复次数不同或字段不一致会使该表失败。

| 表 | 每侧预期记录数 |
|---|---:|
| `ads_behavior_overview_1d` | 7 |
| `ads_behavior_hour_1d` | 112 |
| `ads_behavior_city_1d` | 3,479 |
| `ads_url_network_1d` | 5,793 |
| `ads_url_terminal_1d` | 3,933 |
| `ads_behavior_device_1d` | 21 |
| 合计 | **13,345** |

这组计数来自固定七天的验收数据。即使只重同步 2026-11-03，也应对比完整七天的两侧导出。若只导出代表日，需另备该日期的基准与行数。
