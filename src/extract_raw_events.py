import csv
import json
import os
import time
import xml.etree.ElementTree as ET

TRACE_FIELD_MAP = [
    ("concept:name", "case_id"),
    ("Purchasing Document", "document_id"),
    ("Item", "item_id"),
    ("Item Category", "item_category"),
    ("Item Type", "item_type"),
    ("Goods Receipt", "goods_receipt_flag"),
    ("GR-Based Inv. Verif.", "gr_based_inv_verif_flag"),
    ("Vendor", "vendor_id"),
    ("Name", "vendor_name"),
    ("Company", "company_id"),
    ("Spend area text", "spend_area"),
    ("Sub spend area text", "sub_spend_area"),
    ("Spend classification text", "spend_classification"),
    ("Document Type", "document_type"),
    ("Purch. Doc. Category name", "purch_doc_category"),
    ("Source", "source_system"),
]

EVENT_FIELD_MAP = [
    ("concept:name", "activity"),
    ("time:timestamp", "raw_timestamp"),
    ("org:resource", "resource"),
    ("User", "event_user"),
    ("Cumulative net worth (EUR)", "recorded_value"),
]


def read_attrs(element, skip_tag=None):
    attrs = {}
    for child in element:
        child_tag = child.tag.split("}", 1)[-1]
        if skip_tag and child_tag == skip_tag:
            continue
        key = child.attrib.get("key")
        if key is not None:
            attrs[key] = child.attrib.get("value", "")
    return attrs


def main():
    start_time = time.time()
    src_dir = os.path.dirname(os.path.abspath(__file__))
    root_dir = os.path.abspath(os.path.join(src_dir, "..", ".."))
    input_path = os.path.join(root_dir, "private_data", "raw", "purchases.xes")
    prepared_dir = os.path.join(root_dir, "private_data", "prepared")
    os.makedirs(prepared_dir, exist_ok=True)
    items_path = os.path.join(prepared_dir, "items_raw.csv")
    events_path = os.path.join(prepared_dir, "events_raw.csv")

    trace_cols = [col for _, col in TRACE_FIELD_MAP] + ["extra_attrs"]
    event_cols = ["case_id", "source_position"] + [col for _, col in EVENT_FIELD_MAP] + ["extra_attrs"]
    known_trace_keys = {k for k, _ in TRACE_FIELD_MAP}
    known_event_keys = {k for k, _ in EVENT_FIELD_MAP}

    trace_count = 0
    event_count = 0
    trace_extra_count = 0
    event_extra_count = 0

    # newline="" prevents extra blank lines in CSV output on Windows
    with open(items_path, "w", newline="", encoding="utf-8") as items_file, \
         open(events_path, "w", newline="", encoding="utf-8") as events_file:
        items_writer = csv.writer(items_file)
        events_writer = csv.writer(events_file)
        items_writer.writerow(trace_cols)
        events_writer.writerow(event_cols)

        for _, elem in ET.iterparse(input_path, events=("end",)):
            tag = elem.tag.split("}", 1)[-1]
            if tag != "trace":
                continue

            trace_attrs = read_attrs(elem, skip_tag="event")
            # Preserve unrecognized keys as JSON so unexpected attributes are not dropped
            trace_extra = {k: v for k, v in trace_attrs.items() if k not in known_trace_keys}
            if trace_extra:
                trace_extra_count += 1
            trace_extra_str = json.dumps(trace_extra, ensure_ascii=False) if trace_extra else ""
            case_id = trace_attrs.get("concept:name", "")

            trace_row = [trace_attrs.get(k, "") for k, _ in TRACE_FIELD_MAP] + [trace_extra_str]
            items_writer.writerow(trace_row)
            trace_count += 1

            # source_position starts at 1 per trace to preserve XML event order
            source_position = 1
            for child in elem:
                if child.tag.split("}", 1)[-1] != "event":
                    continue
                ev_attrs = read_attrs(child)
                ev_extra = {k: v for k, v in ev_attrs.items() if k not in known_event_keys}
                if ev_extra:
                    event_extra_count += 1
                ev_extra_str = json.dumps(ev_extra, ensure_ascii=False) if ev_extra else ""

                ev_row = [case_id, source_position] + [ev_attrs.get(k, "") for k, _ in EVENT_FIELD_MAP] + [ev_extra_str]
                events_writer.writerow(ev_row)
                event_count += 1
                source_position += 1

            # Clear parsed trace subtree immediately to keep memory usage low
            elem.clear()

    elapsed = time.time() - start_time
    print(f"Traces written: {trace_count}")
    print(f"Events written: {event_count}")
    print(f"Traces with non-empty extra_attrs: {trace_extra_count}")
    print(f"Events with non-empty extra_attrs: {event_extra_count}")
    print(f"Elapsed seconds: {elapsed:.2f}")


if __name__ == "__main__":
    main()
