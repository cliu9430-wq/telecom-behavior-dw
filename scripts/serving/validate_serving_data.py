"""Reconcile the fixed 2026-11-02 through 2026-11-08 serving exports."""

import csv
from collections import Counter
from datetime import date
from decimal import Decimal
from itertools import chain
from pathlib import Path


# 1. Define validation paths
PROJECT_ROOT = Path(__file__).resolve().parents[2]

DATA_DIR = PROJECT_ROOT / "data" / "serving_validation"

HIVE_DIR = DATA_DIR / "hive"
MYSQL_DIR = DATA_DIR / "mysql"


# 2. Define column order and expected row counts for the seven-day experiment
TABLES = {
    "ads_behavior_overview_1d": {
        "expected_rows": 7,
        "columns": [
            "visit_count",
            "active_device_count",
            "distinct_url_count",
            "distinct_ip_count",
            "visit_4g_count",
            "visit_5g_count",
            "visit_wifi_count",
            "visit_pc_count",
            "visit_mobile_count",
            "avg_visits_per_device",
            "visit_4g_ratio",
            "visit_5g_ratio",
            "visit_wifi_ratio",
            "visit_pc_ratio",
            "visit_mobile_ratio",
            "dt",
        ],
    },

    "ads_behavior_hour_1d": {
        "expected_rows": 112,
        "columns": [
            "event_hour",
            "visit_count",
            "active_device_count",
            "avg_visits_per_device",
            "daily_visit_ratio",
            "dt",
        ],
    },

    "ads_behavior_city_1d": {
        "expected_rows": 3479,
        "columns": [
            "province",
            "city",
            "region",
            "visit_count",
            "visit_4g_count",
            "visit_5g_count",
            "visit_wifi_count",
            "daily_visit_ratio",
            "dt",
        ],
    },

    "ads_url_network_1d": {
        "expected_rows": 5793,
        "columns": [
            "url",
            "host",
            "type",
            "year",
            "month",
            "quarter",
            "visit_count",
            "url_network_ratio",
            "dt",
        ],
    },

    "ads_url_terminal_1d": {
        "expected_rows": 3933,
        "columns": [
            "url",
            "host",
            "device_type",
            "visit_count",
            "url_terminal_ratio",
            "dt",
        ],
    },

    "ads_behavior_device_1d": {
        "expected_rows": 21,
        "columns": [
            "activity_level",
            "device_count",
            "visit_count",
            "device_ratio",
            "visit_ratio",
            "avg_visits_per_device",
            "dt",
        ],
    },
}


# 3. Define decimal fields
DECIMAL_FIELDS = {
    "avg_visits_per_device",
    "visit_4g_ratio",
    "visit_5g_ratio",
    "visit_wifi_ratio",
    "visit_pc_ratio",
    "visit_mobile_ratio",
    "daily_visit_ratio",
    "url_network_ratio",
    "url_terminal_ratio",
    "device_ratio",
    "visit_ratio",
}


# 4. Check all input files
def check_input_files():

    invalid_files = []

    for table_name in TABLES:

        for directory in (HIVE_DIR, MYSQL_DIR):

            file_path = directory / f"{table_name}.csv"

            if not file_path.is_file():
                invalid_files.append(
                    f"Missing file: {file_path}"
                )

            elif file_path.stat().st_size == 0:
                invalid_files.append(
                    f"Empty file: {file_path}"
                )

    if invalid_files:

        for message in invalid_files:
            print(f"[ERROR] {message}")

        return False

    print("[CHECK] All 12 input CSV files are available")

    return True


# 5. Read and normalize CSV records
def load_records(file_path, expected_columns):

    with file_path.open(
        mode="r",
        encoding="utf-8-sig",
        newline="",
    ) as file:

        reader = csv.reader(file)

        first_row = next(reader, None)

        if first_row is None:
            raise ValueError(f"Empty CSV: {file_path}")

        # Only the exact schema in the expected order is accepted as a header.
        has_header = first_row == expected_columns
        rows = reader if has_header else chain([first_row], reader)

        if not has_header and len(first_row) == len(expected_columns):
            # All serving exports end in dt. Text values in other columns
            # can legitimately match column names, such as a host named "host".
            raw_date = first_row[-1]
            try:
                valid_date = date.fromisoformat(raw_date).isoformat() == raw_date
            except ValueError:
                valid_date = False

            if not valid_date:
                raise ValueError(
                    f"Unexpected CSV header or invalid first record: {file_path}\n"
                    f"Expected header (in order): {expected_columns}\n"
                    "A headerless export must end its first data record with dt as YYYY-MM-DD."
                )

        records = Counter()

        start_line = 2 if has_header else 1

        for line_number, row in enumerate(
            rows,
            start=start_line,
        ):

            if len(row) != len(expected_columns):
                raise ValueError(
                    f"Invalid column count: {file_path}\n"
                    f"Record: {line_number}\n"
                    f"Expected: {len(expected_columns)}\n"
                    f"Actual: {len(row)}"
                )

            normalized_row = []

            for column, value in zip(
                expected_columns,
                row,
            ):

                if column in DECIMAL_FIELDS:
                    value = Decimal(value)

                normalized_row.append(value)

            records[tuple(normalized_row)] += 1

    return has_header, records


# 6. Compare Hive and MySQL records
def validate_table(table_name, table_config):

    expected_rows = table_config["expected_rows"]
    expected_columns = table_config["columns"]

    hive_file = HIVE_DIR / f"{table_name}.csv"
    mysql_file = MYSQL_DIR / f"{table_name}.csv"

    hive_has_header, hive_records = load_records(
        hive_file,
        expected_columns,
    )

    mysql_has_header, mysql_records = load_records(
        mysql_file,
        expected_columns,
    )

    hive_count = sum(hive_records.values())
    mysql_count = sum(mysql_records.values())

    missing_records = hive_records - mysql_records
    extra_records = mysql_records - hive_records

    missing_count = sum(missing_records.values())
    extra_count = sum(extra_records.values())

    passed = (
        hive_count == expected_rows
        and mysql_count == expected_rows
        and missing_count == 0
        and extra_count == 0
    )

    print(f"\nTable: {table_name}")
    print(f"Expected columns: {len(expected_columns)}")
    print(f"Expected rows: {expected_rows}")

    print(
        "Hive header:",
        "PRESENT" if hive_has_header else "ABSENT",
    )

    print(
        "MySQL header:",
        "PRESENT" if mysql_has_header else "ABSENT",
    )

    print(f"Hive rows: {hive_count}")
    print(f"MySQL rows: {mysql_count}")
    print(f"Missing rows: {missing_count}")
    print(f"Extra rows: {extra_count}")
    print(f"Result: {'PASS' if passed else 'FAIL'}")

    if missing_records:
        print(
            "Missing sample:",
            next(iter(missing_records.items())),
        )

    if extra_records:
        print(
            "Extra sample:",
            next(iter(extra_records.items())),
        )

    return passed, hive_count, mysql_count


# 7. Run all validation tasks
def main():

    if not check_input_files():
        return 1

    passed_tables = 0
    total_hive_rows = 0
    total_mysql_rows = 0

    for table_name, table_config in TABLES.items():

        passed, hive_count, mysql_count = validate_table(
            table_name,
            table_config,
        )

        passed_tables += int(passed)
        total_hive_rows += hive_count
        total_mysql_rows += mysql_count

    print("\n" + "=" * 60)
    print("Serving layer validation summary")

    print(f"Passed tables: {passed_tables}/{len(TABLES)}")
    print(f"Total Hive rows: {total_hive_rows}")
    print(f"Total MySQL rows: {total_mysql_rows}")

    all_passed = passed_tables == len(TABLES)

    print(f"Overall result: {'PASS' if all_passed else 'FAIL'}")

    return 0 if all_passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
