import csv
import os
import pandas as pd

pd.set_option("display.max_rows", None)
pd.set_option("display.max_columns", None)
pd.set_option("display.width", 200)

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

add_row("core_counts", "total_items", total_items, 251734, "PASS" if total_items == 251734 else "WARN")
add_row("core_counts", "distinct_item_case_id", distinct_item_cases, 251734, "PASS" if distinct_item_cases == 251734 else "WARN")
add_row("core_counts", "distinct_document_id", distinct_docs, "<= total_items", "INFO")
add_row("core_counts", "total_events", total_events, 1595923, "PASS" if total_events == 1595923 else "WARN")
add_row("core_counts", "distinct_event_case_id", distinct_event_cases, 251734, "PASS" if distinct_event_cases == 251734 else "WARN")
add_row("core_counts", "distinct_activity", distinct_activities, "> 0", "INFO")

item_case_set = set(items["case_id"])
event_case_set = set(events["case_id"])
integrity_checks = [
    ("missing_item_case_id", int((items["case_id"] == "").sum())),
    ("missing_event_case_id", int((events["case_id"] == "").sum())),
    ("duplicate_item_case_id", int(items["case_id"].duplicated().sum())),
    ("duplicate_event_case_position", int(events.duplicated(subset=["case_id", "source_position"]).sum())),
    ("orphan_events", int((~events["case_id"].isin(item_case_set)).sum())),
    ("items_with_zero_events", int((~items["case_id"].isin(event_case_set)).sum())),
]
for metric, val in integrity_checks:
    add_row("integrity", metric, val, 0, "PASS" if val == 0 else "FAIL")

for col in items.columns:
    miss = int((items[col] == "").sum())
    target = "all_empty_expected" if col == "extra_attrs" else 0
    status = "INFO" if col == "extra_attrs" else ("PASS" if miss == 0 else "WARN")
    add_row("missing_items", col, miss, target, status)

for col in events.columns:
    miss = int((events[col] == "").sum())
    target = "all_empty_expected" if col == "extra_attrs" else 0
    status = "INFO" if col == "extra_attrs" else ("PASS" if miss == 0 else "WARN")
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
add_row("resources", "resource_ne_event_user", res_diff, 0, "PASS" if res_diff == 0 else "INFO")

is_human = events["resource"].str.startswith("user_")
is_batch = events["resource"].str.startswith("batch_")
res_class = pd.Series("Unknown", index=events.index)
res_class[is_human] = "Human"
res_class[is_batch] = "Batch"
top_unknown_res = events.loc[~(is_human | is_batch), "resource"].value_counts().head(10)

vals = pd.to_numeric(events["recorded_value"], errors="coerce")
val_fail = int(((events["recorded_value"] != "") & vals.isna()).sum())
val_null = int(vals.isna().sum())
val_zero = int((vals == 0).sum())
po_mask = events["activity"] == "Create Purchase Order Item"
po_events = events.loc[po_mask]
po_vals = vals.loc[po_mask]
po_bad_mask = po_vals.isna() | (po_vals <= 0)

combos = (
    items.groupby(["item_category", "item_type", "goods_receipt_flag", "gr_based_inv_verif_flag"])
    .size().reset_index(name="item_count").sort_values("item_count", ascending=False)
)
activities = (
    events.groupby("activity").agg(event_count=("activity", "size"), case_count=("case_id", "nunique"))
    .reset_index().sort_values("event_count", ascending=False)
)

with open(out_path, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["section", "metric", "observed_value", "reference_target", "status"])
    w.writerows(rows)

print("=== DATA QUALITY SUMMARY ===")
print(pd.DataFrame(rows, columns=["section", "metric", "observed_value", "reference_target", "status"]).to_string(index=False))
print("\n=== RESOURCE CLASSIFICATION ===")
print(res_class.value_counts().to_string())
print("\n=== TOP 10 NON-USER / NON-BATCH RESOURCES ===")
for val, cnt in top_unknown_res.items():
    print(f"{repr(val)}: {cnt}")
print("\n=== MONETARY CHECK (recorded_value) ===")
print(f"parse_failures: {val_fail}, nulls: {val_null}, zeros: {val_zero}, negatives: {int((vals < 0).sum())}")
print(f"Create Purchase Order Item -> event_rows: {len(po_events)}, distinct_items: {po_events['case_id'].nunique()}, rows_le_0_or_missing: {int(po_bad_mask.sum())}, distinct_items_le_0_or_missing: {po_events.loc[po_bad_mask, 'case_id'].nunique()}")
print("\n=== CATEGORY COMBINATIONS ===")
print(combos.to_string(index=False))
print("\n=== ACTIVITY LIST ===")
print(activities.to_string(index=False))
