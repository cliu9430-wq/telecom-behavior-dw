
"""
日期维度数据生成脚本。

功能：
1. 根据指定日期范围生成日期维度记录。
2. 采用 ISO 8601 周编号规则。
3. 输出无表头的 UTF-8 TSV 文件，供 Hive 加载。
"""

import argparse
import csv
from datetime import date, timedelta
from pathlib import Path


def parse_date(value: str) -> date:
    """解析并校验 yyyy-MM-dd 格式的日期参数。"""
    try:
        parsed = date.fromisoformat(value)

        if parsed.isoformat() != value:
            raise ValueError("日期格式不正确")

        return parsed

    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            f"无效日期：{value}，请使用 yyyy-MM-dd 格式"
        ) from exc


def build_date_record(current_date: date) -> tuple:
    """根据单个日期生成一条完整的日期维度记录。"""

    # 获取 ISO 周所属年份、周序号及星期
    week_year, week_of_year, day_of_week = (
        current_date.isocalendar()
    )

    # 计算自然季度
    quarter = (current_date.month - 1) // 3 + 1

    # 计算当前日期是年内第几天
    day_of_year = current_date.timetuple().tm_yday

    # 计算所在周的星期一日期
    week_start_date = current_date - timedelta(
        days=day_of_week - 1
    )

    # 判断是否为周末
    is_weekend = int(day_of_week in (6, 7))

    return (
        current_date.isoformat(),
        current_date.year,
        quarter,
        current_date.month,
        current_date.day,
        day_of_year,
        week_year,
        week_of_year,
        day_of_week,
        week_start_date.isoformat(),
        is_weekend,
    )


def generate_dim_date(
    start_date: date,
    end_date: date,
    output_path: Path,
) -> int:
    """生成指定日期范围内的维度数据，返回记录数量。"""

    if start_date > end_date:
        raise ValueError("起始日期不能晚于结束日期")

    # 确保输出目录存在
    output_path.parent.mkdir(parents=True, exist_ok=True)

    record_count = 0
    total_days = (end_date - start_date).days + 1

    # 使用覆盖模式写入 TSV 文件
    with output_path.open(
        mode="w",
        encoding="utf-8",
        newline="",
    ) as file:

        writer = csv.writer(
            file,
            delimiter="\t",
            lineterminator="\n",
        )

        for offset in range(total_days):
            current_date = start_date + timedelta(days=offset)

            record = build_date_record(current_date)
            writer.writerow(record)

            record_count += 1

    return record_count


def main():
    """解析命令行参数并执行日期维度生成任务。"""

    parser = argparse.ArgumentParser(
        description="生成 Hive 日期维度 TSV 数据"
    )

    parser.add_argument(
        "--start-date",
        type=parse_date,
        required=True,
        help="起始日期，格式为 yyyy-MM-dd",
    )

    parser.add_argument(
        "--end-date",
        type=parse_date,
        required=True,
        help="结束日期，格式为 yyyy-MM-dd",
    )

    parser.add_argument(
        "--output",
        type=Path,
        required=True,
        help="输出 TSV 文件路径",
    )

    args = parser.parse_args()

    if args.start_date > args.end_date:
        parser.error("起始日期不能晚于结束日期")

    record_count = generate_dim_date(
        start_date=args.start_date,
        end_date=args.end_date,
        output_path=args.output,
    )

    print("日期维度数据生成完成")
    print(f"起始日期：{args.start_date}")
    print(f"结束日期：{args.end_date}")
    print(f"记录数量：{record_count}")
    print(f"输出路径：{args.output.resolve()}")


if __name__ == "__main__":
    main()
