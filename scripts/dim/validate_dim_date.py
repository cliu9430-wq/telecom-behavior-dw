
"""
日期维度数据质量核验脚本。

核验内容：
1. 文件结构与字段完整性。
2. 日期唯一性、连续性及覆盖范围。
3. 自然日历属性与 ISO 周属性。
4. 周起始日期及周末标识。

退出状态码：
0：核验通过。
1：数据质量核验失败。
2：命令行参数错误。
"""

import argparse
import csv
from collections import Counter
from datetime import date, timedelta
from pathlib import Path


def parse_date(value: str) -> date:
    """解析并校验日期参数。"""
    try:
        parsed = date.fromisoformat(value)

        if parsed.isoformat() != value:
            raise ValueError("日期格式不正确")

        return parsed

    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            f"无效日期：{value}，请使用 yyyy-MM-dd 格式"
        ) from exc


def validate_dim_date(
    input_path: Path,
    start_date: date,
    end_date: date,
) -> bool:
    """核验日期维度文件，返回是否通过。"""

    errors = Counter()
    error_samples = []
    seen_dates = set()

    record_count = 0
    previous_date = None
    expected_count = (end_date - start_date).days + 1

    def report_error(rule, message):
        """记录规则失败次数及部分错误样例。"""
        errors[rule] += 1

        if len(error_samples) < 20:
            error_samples.append(f"[{rule}] {message}")

    with input_path.open(
        mode="r",
        encoding="utf-8",
        newline="",
    ) as file:

        reader = csv.reader(file, delimiter="\t")

        for line_number, row in enumerate(reader, start=1):
            record_count += 1

            # DQ01：字段数量
            if len(row) != 11:
                report_error(
                    "DQ01",
                    f"第{line_number}行字段数量为{len(row)}",
                )
                continue

            # DQ02：字段非空
            if any(not value.strip() for value in row):
                report_error(
                    "DQ02",
                    f"第{line_number}行存在空字段",
                )
                continue

            # DQ03：日期合法性
            try:
                current_date = date.fromisoformat(row[0])

                if current_date.isoformat() != row[0]:
                    raise ValueError("日期格式不正确")

            except ValueError:
                report_error(
                    "DQ03",
                    f"第{line_number}行日期非法：{row[0]}",
                )
                continue

            # DQ04：自然键唯一性
            if current_date in seen_dates:
                report_error(
                    "DQ04",
                    f"日期重复：{current_date}",
                )

            seen_dates.add(current_date)

            # DQ05：日期覆盖范围
            if not start_date <= current_date <= end_date:
                report_error(
                    "DQ05",
                    f"日期超出预期范围：{current_date}",
                )

            # DQ06：日期连续性与排序
            if previous_date is not None:
                if (current_date - previous_date).days != 1:
                    report_error(
                        "DQ06",
                        f"日期不连续：{previous_date} -> "
                        f"{current_date}",
                    )

            previous_date = current_date

            # DQ07：自然日历属性
            quarter = next(
                q for q in range(1, 5)
                if current_date.month <= q * 3
            )

            expected_calendar = [
                str(current_date.year),
                str(quarter),
                str(current_date.month),
                str(current_date.day),
            ]

            if row[1:5] != expected_calendar:
                report_error(
                    "DQ07",
                    f"{current_date} 自然日历属性错误："
                    f"实际={row[1:5]}，"
                    f"预期={expected_calendar}",
                )

            # DQ08：年内日期序号
            year_start = date(current_date.year, 1, 1)
            expected_day_of_year = (
                current_date - year_start
            ).days + 1

            if row[5] != str(expected_day_of_year):
                report_error(
                    "DQ08",
                    f"{current_date} 年内日期序号错误",
                )

            # DQ09：ISO 周属性
            expected_iso = [
                current_date.strftime("%G"),
                str(int(current_date.strftime("%V"))),
                str(current_date.weekday() + 1),
            ]

            if row[6:9] != expected_iso:
                report_error(
                    "DQ09",
                    f"{current_date} ISO周属性错误："
                    f"实际={row[6:9]}，预期={expected_iso}",
                )

            # DQ10：周起始日期
            expected_week_start = (
                current_date
                - timedelta(days=current_date.weekday())
            ).isoformat()

            if row[9] != expected_week_start:
                report_error(
                    "DQ10",
                    f"{current_date} 周起始日期错误",
                )

            # DQ11：周末标识
            expected_weekend = (
                "1" if current_date.weekday() >= 5 else "0"
            )

            if row[10] != expected_weekend:
                report_error(
                    "DQ11",
                    f"{current_date} 周末标识错误",
                )

    # 全量记录数量检查
    if record_count != expected_count:
        report_error(
            "DQ05",
            f"记录数量错误：实际={record_count}，"
            f"预期={expected_count}",
        )

    # 检查是否存在缺失日期
    expected_dates = {
        start_date + timedelta(days=offset)
        for offset in range(expected_count)
    }

    missing_dates = expected_dates - seen_dates

    if missing_dates:
        report_error(
            "DQ05",
            f"缺失日期数量：{len(missing_dates)}",
        )

    # 输出核验报告
    print("=" * 55)
    print("日期维度数据质量核验报告")
    print("=" * 55)
    print(f"输入文件：{input_path}")
    print(f"预期日期范围：{start_date} 至 {end_date}")
    print(f"预期记录数量：{expected_count}")
    print(f"实际记录数量：{record_count}")
    print(f"不同日期数量：{len(seen_dates)}")
    print("-" * 55)

    for number in range(1, 12):
        rule = f"DQ{number:02d}"
        count = errors[rule]
        status = "PASS" if count == 0 else "FAIL"

        print(f"{rule}: {status}，违规次数={count}")

    print("-" * 55)

    if error_samples:
        print("错误样例：")

        for message in error_samples:
            print(message)

    failed_count = sum(
        1 for count in errors.values() if count > 0
    )

    print(f"通过规则数量：{11 - failed_count}/11")
    print(f"规则违规总次数：{sum(errors.values())}")

    passed = failed_count == 0

    print(f"最终核验结果：{'PASS' if passed else 'FAIL'}")
    print("=" * 55)

    return passed


def main():
    parser = argparse.ArgumentParser(
        description="核验日期维度 TSV 数据"
    )

    parser.add_argument(
        "--input",
        type=Path,
        required=True,
        help="待核验的 TSV 文件",
    )

    parser.add_argument(
        "--start-date",
        type=parse_date,
        required=True,
        help="预期起始日期",
    )

    parser.add_argument(
        "--end-date",
        type=parse_date,
        required=True,
        help="预期结束日期",
    )

    args = parser.parse_args()

    if args.start_date > args.end_date:
        parser.error("起始日期不能晚于结束日期")

    if not args.input.is_file():
        parser.error(f"输入文件不存在：{args.input}")

    passed = validate_dim_date(
        input_path=args.input,
        start_date=args.start_date,
        end_date=args.end_date,
    )

    raise SystemExit(0 if passed else 1)


if __name__ == "__main__":
    main()
