import csv
import os
import sys
import pandas as pd

src_dir = os.path.dirname(os.path.abspath(__file__))
root_dir = os.path.abspath(os.path.join(src_dir, "..", ".."))
items_path = os.path.join(root_dir, "private_data", "prepared", "items_raw.csv")
events_path = os.path.join(root_dir, "private_data", "prepared", "events_raw.csv")
out_path = os.path.abspath(os.path.join(src_dir, "..", "results", "tables", "data_quality_summary.csv"))
os.makedirs(os.path.dirname(out_path), exist_ok=True)

# keep_default_na=False preserves empty strings and leading zeros as raw text
items = pd.read_csv(items_path, dtype=str, keep_default_na=False)
events = pd.read_csv(events_path, dtype=str, keep_default_na=False)

rows = []

def add_row(section, metric, observed, target, status):
    rows.append([section, metric, str(observed), str(target), status])

total_items = len(items)
distinct_item_cases = items["case_id"].nunique()
distinct_docs = items["document_id"].nunique()
total_events = len(events)
distinct_event_cases = events["case_id"].nunique()
distinct_activities = events["activity"].nunique()

add_row("core_counts", "total_items", total_items, 251734, "PASS" if total_items == 251734 else "FAIL")
add_row("core_counts", "distinct_item_case_id", distinct_item_cases, 251734, "PASS" if distinct_item_cases == 251734 else "FAIL")
add_row("core_counts", "distinct_document_id", distinct_docs, "<= total_items", "INFO")
add_row("core_counts", "total_events", total_events, 1595923, "PASS" if total_events == 1595923 else "FAIL")
add_row("core_counts", "distinct_event_case_id", distinct_event_cases, 251734, "PASS" if distinct_event_cases == 251734 else "FAIL")
add_row("core_counts", "distinct_activity", distinct_activities, "> 0", "INFO")

item_case_set = set(items["case_id"])
event_case_set = set(events["case_id"])
invalid_pos_n = int((~events["source_position"].str.strip().str.fullmatch(r"0*[1-9][0-9]*")).sum())
invalid_gr_flag_n = int((~items["goods_receipt_flag"].str.strip().str.lower().isin(["true", "false"])).sum())
invalid_gr_iv_flag_n = int((~items["gr_based_inv_verif_flag"].str.strip().str.lower().isin(["true", "false"])).sum())

integrity_checks = [
    ("missing_item_case_id", int((items["case_id"] == "").sum())),
    ("missing_event_case_id", int((events["case_id"] == "").sum())),
    ("duplicate_item_case_id", int(items["case_id"].duplicated().sum())),
    ("duplicate_event_case_position", int(events.duplicated(subset=["case_id", "source_position"]).sum())),
    ("orphan_events", int((~events["case_id"].isin(item_case_set)).sum())),
    ("items_with_zero_events", int((~items["case_id"].isin(event_case_set)).sum())),
    ("invalid_event_source_position", invalid_pos_n),
    ("invalid_goods_receipt_flag", invalid_gr_flag_n),
    ("invalid_gr_based_inv_verif_flag", invalid_gr_iv_flag_n),
]
for metric, val in integrity_checks:
    add_row("integrity", metric, val, 0, "PASS" if val == 0 else "FAIL")

# Spend columns map to 'Unknown' in SQL; all other item columns (except extra_attrs) are NOT NULL
optional_warn_item_cols = {"spend_area", "sub_spend_area", "spend_classification"}
for col in items.columns:
    miss = int((items[col] == "").sum())
    target = "all_empty_expected" if col == "extra_attrs" else 0
    if col == "extra_attrs":
        status = "INFO"
    elif col in optional_warn_item_cols:
        status = "PASS" if miss == 0 else "WARN"
    else:
        status = "PASS" if miss == 0 else "FAIL"
    add_row("missing_items", col, miss, target, status)

required_event_cols = {"case_id", "source_position", "activity", "raw_timestamp", "resource"}
for col in events.columns:
    miss = int((events[col] == "").sum())
    target = "all_empty_expected" if col == "extra_attrs" else 0
    if col == "extra_attrs":
        status = "INFO"
    elif col in required_event_cols:
        status = "PASS" if miss == 0 else "FAIL"
    else:
        status = "PASS" if miss == 0 else "WARN"
    add_row("missing_events", col, miss, target, status)

ts = pd.to_datetime(events["raw_timestamp"], utc=True, errors="coerce")
ts_failures = int(ts.isna().sum())
non_empty_ts = events.loc[events["raw_timestamp"] != "", "raw_timestamp"]
all_utc_z = bool(non_empty_ts.str.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$").all())
add_row("timestamps", "timestamp_parse_failures", ts_failures, 0, "PASS" if ts_failures == 0 else "FAIL")
add_row("timestamps", "earliest_timestamp", ts.min(), "N/A", "INFO")
add_row("timestamps", "latest_timestamp", ts.max(), "N/A", "INFO")
add_row("timestamps", "all_non_empty_utc_z", all_utc_z, True, "PASS" if all_utc_z else "WARN")

res_diff = int((events["resource"] != events["event_user"]).sum())
is_human = events["resource"].str.startswith("user_")
is_batch = events["resource"].str.startswith("batch_")
human_n = int(is_human.sum())
batch_n = int(is_batch.sum())
unknown_n = int((~(is_human | is_batch)).sum())
none_res_n = int((events["resource"] == "NONE").sum())
add_row("resources", "resource_ne_event_user", res_diff, 0, "PASS" if res_diff == 0 else "INFO")
add_row("resources", "human_resource_events", human_n, "N/A", "INFO")
add_row("resources", "batch_resource_events", batch_n, "N/A", "INFO")
add_row("resources", "unknown_resource_events", unknown_n, "N/A", "INFO")
add_row("resources", "none_resource_events", none_res_n, 0, "PASS" if none_res_n == 0 else "WARN")

raw_val_trimmed = events["recorded_value"].str.strip()
val_missing = int((raw_val_trimmed == "").sum())
vals = pd.to_numeric(raw_val_trimmed, errors="coerce")
val_fail = int(((raw_val_trimmed != "") & (vals.isna() | vals.isin([float("inf"), float("-inf")]))).sum())
val_zero = int((vals == 0).sum())
val_neg = int((vals < 0).sum())
add_row("monetary", "recorded_value_parse_failures", val_fail, 0, "PASS" if val_fail == 0 else "FAIL")
add_row("monetary", "recorded_value_missing", val_missing, 0, "PASS" if val_missing == 0 else "WARN")
add_row("monetary", "recorded_value_zero", val_zero, "N/A", "INFO")
add_row("monetary", "recorded_value_negative", val_neg, 0, "PASS" if val_neg == 0 else "WARN")

# Always write summary CSV before failing on critical checks
with open(out_path, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["section", "metric", "observed_value", "reference_target", "status"])
    w.writerows(rows)

fail_rows = [r for r in rows if r[4] == "FAIL"]
warn_rows = [r for r in rows if r[4] == "WARN"]
print(f"Validation status: {'FAIL' if fail_rows else 'PASS'}")
print(f"Critical failures: {len(fail_rows)}")
print(f"Warnings: {len(warn_rows)}")
print(f"Output CSV: {out_path}")

if fail_rows:
    print("Specific critical failures:")
    for section, metric, observed, target, _ in fail_rows:
        print(f"- {section}.{metric}: observed={observed}, target={target}")
    sys.exit(1)
