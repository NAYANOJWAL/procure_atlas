# Data Dictionary

## Core Database Tables

### `cases`
Grain: One row per procurement line item (`251,734` rows).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `case_id` | `text` | Unique item identifier (`Purchasing Document` + `_` + `Item`). | Primary key; never null or empty. |
| `document_id` | `text` | Purchasing document identifier (`76,349` distinct). | `NOT NULL`; never empty. |
| `item_id` | `text` | Zero-padded line item number within the document. | `NOT NULL`; kept as text to preserve leading zeros. |
| `source_item_category` | `text` | Original `Item Category` string from the source log. | `NOT NULL`; raw source label. |
| `item_category` | `text` | Standardized matching category verified against item type and flags. | `NOT NULL`; `3-way, invoice before GR`, `3-way, invoice after GR`, `Consignment`, `2-way match`, or `Unresolved`. |
| `item_type` | `text` | Procurement item type (`Standard`, `Consignment`, `Service`, `Third-party`, `Subcontracting`, `Limit`). | `NOT NULL`; never empty. |
| `goods_receipt_required` | `boolean` | Source flag indicating whether a goods receipt is required. | `NOT NULL`; `true` or `false`. |
| `gr_based_invoice_verification` | `boolean` | Source flag indicating whether invoice verification requires GR matching. | `NOT NULL`; `true` or `false`. |
| `vendor_id` | `text` | Anonymized vendor identifier (`1,975` distinct). | `NOT NULL`; never empty. |
| `vendor_name` | `text` | Anonymized vendor display name. | `NOT NULL`; never empty. |
| `company_id` | `text` | Anonymized purchasing company code. | `NOT NULL`; never empty. |
| `spend_area` | `text` | High-level spend category (`21` distinct values including `Unknown`). | `NOT NULL`; `3,289` blank raw values mapped to `Unknown`. |
| `sub_spend_area` | `text` | Detailed spend subcategory. | `NOT NULL`; `3,289` blank raw values mapped to `Unknown`. |
| spend_classification | text | Spend classification code (for example NPR). | NOT NULL; 3,289 blank raw values mapped to Unknown. |
| `document_type` | `text` | Purchase order document type label. | `NOT NULL`; never empty. |
| `purch_doc_category` | `text` | Purchasing document category (`Purchase order`). | `NOT NULL`; never empty. |
| `source_system` | `text` | Source ERP/SRM system identifier. | `NOT NULL`; never empty. |

### `events`
Grain: One row per recorded event (`1,595,923` rows).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `event_id` | `bigint` | Auto-generated row ID. | Primary key; `NOT NULL`. |
| `case_id` | `text` | Line item identifier referencing `cases(case_id)`. | `NOT NULL`; foreign key to `cases`. |
| `source_position` | `integer` | 1-based sequence position of the event inside the source XML trace. | `NOT NULL`; unique per `case_id`. |
| `activity` | `text` | Event activity label (`42` distinct labels). | `NOT NULL`; never empty. |
| `raw_timestamp` | `text` | Original ISO-8601 UTC timestamp string from the source log. | `NOT NULL`; never empty. |
| `event_time` | `timestamp with time zone` | Parsed UTC timestamp. | Nullable; `NULL` only if timestamp parsing fails (`0` rows). |
| `has_timestamp_issue` | `boolean` | Flag indicating missing or unparseable timestamp. | `NOT NULL`; `false` for all `1,595,923` rows. |
| `resource` | `text` | Raw resource/user string (`user_*`, `batch_*`, or `NONE`). | `NOT NULL`; `NONE` appears on `399,090` rows. |
| `resource_type` | `text` | Standardized actor group derived from `resource`. | `NOT NULL`; `Human`, `Batch`, or `Unknown`. |
| `recorded_value` | `numeric` | Raw cumulative net worth (EUR) recorded at the event. | Nullable; `0` rows null, `40,270` rows equal `0`. |

### `case_metrics`
Grain: One row per procurement line item (`251,734` rows; `251,270` `analysis_eligible`).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `case_id` | `text` | Unique item identifier. | Primary key; `NOT NULL`. |
| `document_id` | `text` | Purchasing document identifier. | Never null or empty. |
| `item_id` | `text` | Zero-padded line item number. | Never null or empty. |
| `item_category` | `text` | Standardized matching category. | One of 4 active categories (`0` `Unresolved`). |
| `item_type` | `text` | Source item type label. | Never null or empty. |
| `vendor_id` | `text` | Anonymized vendor identifier. | Never null or empty. |
| `vendor_name` | `text` | Anonymized vendor name. | Never null or empty. |
| `company_id` | `text` | Anonymized company identifier. | Never null or empty. |
| `spend_area` | `text` | High-level spend category. | Blank values mapped to `Unknown` (`3,289` rows). |
| `sub_spend_area` | `text` | Detailed spend subcategory. | Blank values mapped to `Unknown` (`3,289` rows). |
| `spend_classification` | `text` | Spend classification label. | Blank values mapped to `Unknown` (`3,289` rows). |
| `document_type` | `text` | Purchase order document type. | Never null or empty. |
| `purch_doc_category` | `text` | Purchasing document category. | Never null or empty. |
| `event_count` | `bigint` | Total events recorded for the item. | Integer `>= 1`. |
| `distinct_activity_count` | `bigint` | Distinct activity labels recorded for the item. | Integer `>= 1`. |
| `timestamp_issue_count` | `bigint` | Count of events with missing or invalid timestamps. | `0` for all `251,734` rows. |
| `min_event_at` | `timestamp with time zone` | Earliest event timestamp in the case. | Non-null for all cases. |
| `max_event_at` | `timestamp with time zone` | Latest event timestamp in the case. | Non-null for all cases. |
| `creation_count` | `bigint` | Count of `Create Purchase Order Item` events. | `1` for all `251,734` rows. |
| `created_at` | `timestamp with time zone` | Timestamp of `Create Purchase Order Item`. | Non-null for all cases. |
| `gr_count` | `bigint` | Count of `Record Goods Receipt` events. | Integer `>= 0`. |
| `first_gr_at` | `timestamp with time zone` | Earliest `Record Goods Receipt` timestamp. | Nullable; `NULL` when `gr_count = 0`. |
| `last_gr_at` | `timestamp with time zone` | Latest `Record Goods Receipt` timestamp. | Nullable; `NULL` when `gr_count = 0`. |
| `invoice_count` | `bigint` | Count of `Record Invoice Receipt` events. | Integer `>= 0`. |
| `first_invoice_at` | `timestamp with time zone` | Earliest `Record Invoice Receipt` timestamp. | Nullable; `NULL` when `invoice_count = 0`. |
| `last_invoice_at` | `timestamp with time zone` | Latest `Record Invoice Receipt` timestamp. | Nullable; `NULL` when `invoice_count = 0`. |
| `clearing_count` | `bigint` | Count of `Clear Invoice` events. | Integer `>= 0`. |
| `first_clear_at` | `timestamp with time zone` | Earliest `Clear Invoice` timestamp. | Nullable; `NULL` when `clearing_count = 0`. |
| `last_clear_at` | `timestamp with time zone` | Latest `Clear Invoice` timestamp. | Nullable; `NULL` when `clearing_count = 0`. |
| `quantity_change_n` | `bigint` | Count of `Change Quantity` events. | Integer `>= 0`. |
| `price_change_n` | `bigint` | Count of `Change Price` events. | Integer `>= 0`. |
| `po_deletion_n` | `bigint` | Count of `Delete Purchase Order Item` events. | Integer `>= 0`. |
| `gr_reversal_n` | `bigint` | Count of `Cancel Goods Receipt` events. | Integer `>= 0`. |
| `invoice_reversal_n` | `bigint` | Count of `Cancel Invoice Receipt` events. | Integer `>= 0`. |
| `payment_block_removal_n` | `bigint` | Count of `Remove Payment Block` events. | Integer `>= 0`. |
| `is_invoice_based` | `boolean` | True for `3-way, invoice before GR`, `3-way, invoice after GR`, and `2-way match`. | `true` or `false`. |
| `requires_gr` | `boolean` | True for `3-way, invoice before GR`, `3-way, invoice after GR`, and `Consignment`. | `true` or `false`. |
| `has_tie` | `boolean` | True when at least two events in the case share an identical timestamp. | `true` on `19,204` eligible cases. |
| `tied_timestamp_groups` | `integer` | Number of tied timestamp groups inside the case. | Integer `>= 0`. |
| `tied_events_n` | `integer` | Total events participating in tied timestamp groups. | Integer `>= 0`. |
| `exclusion_reason` | `text` | Mutually exclusive cohort filter status. | `Eligible` (`251,270`), `Created outside 2018` (`382`), or `Event outside 2017-2019 window` (`82`). |
| `analysis_eligible` | `boolean` | True when `exclusion_reason = 'Eligible'`. | `true` on `251,270` cases. |
| `workflow_eligible` | `boolean` | Eligibility flag for workflow variant analysis. | Equals `analysis_eligible`. |
| `clearance_eligible` | `boolean` | Eligible invoice-based case with `clearing_count > 0` and `last_clear_at >= created_at`. | `true` on `183,545` cases. |
| `receipt_eligible` | `boolean` | Eligible consignment case with `gr_count > 0` and `last_gr_at >= created_at`. | `true` on `13,464` cases. |
| `created_month` | `date` | UTC month start date derived from `created_at`. | First day of month in UTC. |
| `variant` | `text` | Ordered activity trace joined by ` > `. | `NULL` when `analysis_eligible = false`. |
| `case_span_days` | `numeric` | Days from `min_event_at` to `max_event_at`. | `NULL` when `analysis_eligible = false`. |
| `clearance_days` | `numeric` | Days from `created_at` to `last_clear_at`. | `NULL` when `clearance_eligible = false`. |
| `receipt_days` | `numeric` | Days from `created_at` to `last_gr_at` for consignment items. | `NULL` when `receipt_eligible = false`. |
| `has_quantity_change` | `boolean` | True when `quantity_change_n > 0`. | `true` or `false`. |
| `has_price_change` | `boolean` | True when `price_change_n > 0`. | `true` or `false`. |
| `has_po_deletion` | `boolean` | True when `po_deletion_n > 0`. | `true` or `false`. |
| `has_gr_reversal` | `boolean` | True when `gr_reversal_n > 0`. | `true` or `false`. |
| `has_invoice_reversal` | `boolean` | True when `invoice_reversal_n > 0`. | `true` or `false`. |
| `has_payment_block_removal` | `boolean` | True when `payment_block_removal_n > 0`. | `true` or `false`. |
| `has_po_modification` | `boolean` | True when `quantity_change_n > 0` or `price_change_n > 0`. | `true` or `false`. |
| `has_reversal` | `boolean` | True when an applicable GR or invoice reversal occurs. | Scoped by `requires_gr` and `is_invoice_based`. |
| `rule_name` | `text` | Category-specific process control rule name. | Never null. |
| `rule_status` | `text` | Observed compliance status for the category rule. | `No observed violation`, `Insufficient evidence`, `Review required`, `Not applicable`, or `Not evaluated`. |

### `transitions`
Grain: One row per adjacent event pair inside `analysis_eligible` cases (`1,340,699` rows).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `case_id` | `text` | Line item identifier. | Composite primary key (`case_id`, `from_position`). |
| `item_category` | `text` | Standardized matching category carried from `case_metrics`. | Never null. |
| `step_no` | `bigint` | 1-based transition index inside the case ordered by `(event_time, source_position)`. | Integer `>= 1`. |
| `from_event_id` | `bigint` | Surrogate ID of the starting event. | Never null. |
| `to_event_id` | `bigint` | Surrogate ID of the ending event. | Never null. |
| `from_position` | `integer` | Source XML position of the starting event. | Composite primary key (`case_id`, `from_position`). |
| `to_position` | `integer` | Source XML position of the ending event. | Never null. |
| `from_activity` | `text` | Activity label of the starting event. | Never null. |
| `to_activity` | `text` | Activity label of the ending event. | Never null. |
| `pair` | `text` | Transition label formatted as `from_activity -> to_activity`. | Never null. |
| `from_time` | `timestamp with time zone` | Timestamp of the starting event. | Never null. |
| `to_time` | `timestamp with time zone` | Timestamp of the ending event. | Never null. |
| `order_certain` | `boolean` | True when neither endpoint has a tied timestamp inside the case. | `true` or `false`. |
| `elapsed_seconds` | `numeric` | Raw seconds between `from_time` and `to_time`. | Non-negative numeric. |
| `elapsed_days` | `numeric` | Days between `from_time` and `to_time` for order-certain steps. | `NULL` when `order_certain = false`. |

---

## Power BI Views

### `bi_items`
Grain: One row per procurement line item (`251,734` rows; curated subset of `case_metrics` without raw timestamps or amounts).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `case_id` | `text` | Unique line item identifier. | Non-null key for BI relationships. |
| `document_id` | `text` | Purchasing document identifier. | Never null or empty. |
| `item_id` | `text` | Zero-padded line item number. | Never null or empty. |
| `item_category` | `text` | Standardized matching category. | Never null. |
| `item_type` | `text` | Source item type label. | Never null. |
| `vendor_id` | `text` | Anonymized vendor identifier. | Never null. |
| `vendor_name` | `text` | Anonymized vendor name. | Never null. |
| `company_id` | `text` | Anonymized company code. | Never null. |
| `spend_area` | `text` | High-level spend category. | Blank values mapped to `Unknown`. |
| `sub_spend_area` | `text` | Detailed spend subcategory. | Blank values mapped to `Unknown`. |
| `spend_classification` | `text` | Spend classification label. | Blank values mapped to `Unknown`. |
| `document_type` | `text` | Purchase order document type. | Never null. |
| `created_month` | `date` | UTC month start date of PO item creation. | Non-null date. |
| `event_count` | `bigint` | Total events in the case. | Integer `>= 1`. |
| `distinct_activity_count` | `bigint` | Distinct activities in the case. | Integer `>= 1`. |
| `gr_count` | `bigint` | Count of `Record Goods Receipt` events. | Integer `>= 0`. |
| `invoice_count` | `bigint` | Count of `Record Invoice Receipt` events. | Integer `>= 0`. |
| `clearing_count` | `bigint` | Count of `Clear Invoice` events. | Integer `>= 0`. |
| `is_invoice_based` | `boolean` | True for invoice-based categories. | `true` or `false`. |
| `requires_gr` | `boolean` | True for categories requiring goods receipt. | `true` or `false`. |
| `analysis_eligible` | `boolean` | True for the `251,270` clean 2018 cases. | `true` or `false`. |
| `workflow_eligible` | `boolean` | Eligibility flag for workflow variants. | Equals `analysis_eligible`. |
| `clearance_eligible` | `boolean` | True for cleared eligible invoice-based cases. | `true` or `false`. |
| `receipt_eligible` | `boolean` | True for receipted eligible consignment cases. | `true` or `false`. |
| `exclusion_reason` | `text` | Mutually exclusive filter status. | Never null. |
| `has_tie` | `boolean` | True when the case contains tied timestamps. | `true` or `false`. |
| `case_span_days` | `numeric` | Total case span in days. | `NULL` when ineligible. |
| `clearance_days` | `numeric` | Days from creation to last invoice clearance. | `NULL` when `clearance_eligible = false`. |
| `receipt_days` | `numeric` | Days from creation to last consignment GR. | `NULL` when `receipt_eligible = false`. |
| `variant` | `text` | Ordered activity sequence joined by ` > `. | `NULL` when ineligible. |
| `rule_name` | `text` | Process control rule name. | Never null. |
| `rule_status` | `text` | Process rule evaluation status. | Never null. |
| `has_quantity_change` | `boolean` | True when quantity changed. | `true` or `false`. |
| `has_price_change` | `boolean` | True when price changed. | `true` or `false`. |
| `has_po_deletion` | `boolean` | True when PO item deleted. | `true` or `false`. |
| `has_gr_reversal` | `boolean` | True when goods receipt cancelled. | `true` or `false`. |
| `has_invoice_reversal` | `boolean` | True when invoice receipt cancelled. | `true` or `false`. |
| `has_payment_block_removal` | `boolean` | True when payment block removed. | `true` or `false`. |
| `has_po_modification` | `boolean` | True when quantity or price changed. | `true` or `false`. |
| `has_reversal` | `boolean` | True when applicable GR or invoice reversal occurred. | `true` or `false`. |
| `quantity_change_n` | `bigint` | Count of `Change Quantity` events. | Integer `>= 0`. |
| `price_change_n` | `bigint` | Count of `Change Price` events. | Integer `>= 0`. |
| `po_deletion_n` | `bigint` | Count of `Delete Purchase Order Item` events. | Integer `>= 0`. |
| `gr_reversal_n` | `bigint` | Count of `Cancel Goods Receipt` events. | Integer `>= 0`. |
| `invoice_reversal_n` | `bigint` | Count of `Cancel Invoice Receipt` events. | Integer `>= 0`. |
| `payment_block_removal_n` | `bigint` | Count of `Remove Payment Block` events. | Integer `>= 0`. |

### `bi_events`
Grain: One row per recorded event (`1,595,923` rows; omits timestamps, raw resource IDs, and recorded values).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `event_id` | `bigint` | Auto-generated row ID. | Never null. |
| `case_id` | `text` | Line item identifier joining to `bi_items`. | Never null. |
| `activity` | `text` | Activity label (`42` distinct labels). | Never null. |
| `resource_type` | `text` | Standardized actor category. | `Human`, `Batch`, or `Unknown`. |

### `bi_transitions`
Grain: One row per eligible adjacent event pair (`1,340,699` rows; omits raw timestamps).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `case_id` | `text` | Line item identifier joining to `bi_items`. | Never null. |
| `step_no` | `bigint` | 1-based step index inside the case. | Integer `>= 1`. |
| `pair` | `text` | Transition label formatted as `from_activity -> to_activity`. | Never null. |
| `order_certain` | `boolean` | True when neither endpoint has a tied timestamp. | `true` or `false`. |
| `elapsed_days` | `numeric` | Step duration in days. | `NULL` when `order_certain = false`. |

### `bi_ref_variant_coverage`
Grain: Disconnected reference table with one row per scope (`5` rows: `Overall` plus 4 categories).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `scope` | `text` | `Overall` or `item_category` name. | Never null. |
| `eligible_cases` | `numeric` | Count of `workflow_eligible` cases in scope. | Positive integer count. |
| `unique_variants` | `bigint` | Count of distinct workflow variants. | Integer `>= 1`. |
| `singleton_variants` | `bigint` | Variants appearing on exactly one case. | Integer `>= 0`. |
| `top_1_share` | `numeric` | Case share of the #1 variant (0 to 1 scale). | Rounded to 4 decimals. |
| `top_5_share` | `numeric` | Combined case share of Top 5 variants. | Rounded to 4 decimals. |
| `top_10_share` | `numeric` | Combined case share of Top 10 variants. | Rounded to 4 decimals. |
| `variants_for_80pct` | `bigint` | Minimum variant rank reaching 80% cumulative cases. | Integer `>= 1`. |

### `bi_ref_within_area_gap`
Grain: Disconnected reference table with one row per known spend area in cleared `3-way, invoice before GR` (`18` rows).

| Column | Type | Meaning | Allowed / Missing Rule |
| :--- | :--- | :--- | :--- |
| `spend_area` | `text` | Known spend area name (`Unknown` excluded). | Never null. |
| `total_dom_clearance_n` | `bigint` | Cleared `3-way, invoice before GR` cases in the area. | Integer `>= 1`. |
| `with_block_n` | `bigint` | Cases with `Remove Payment Block`. | Integer `>= 0`. |
| `without_block_n` | `bigint` | Cases without `Remove Payment Block`. | Integer `>= 0`. |
| `with_median_days` | `numeric` | Median `clearance_days` for blocked cases. | `NULL` when `with_block_n = 0`. |
| `without_median_days` | `numeric` | Median `clearance_days` for non-blocked cases. | `NULL` when `without_block_n = 0`. |
| `median_gap_days` | `numeric` | Difference `with_median_days - without_median_days`. | `NULL` when either arm is empty. |
| `with_p90_days` | `numeric` | 90th percentile `clearance_days` for blocked cases. | `NULL` when `with_block_n = 0`. |
| `without_p90_days` | `numeric` | 90th percentile `clearance_days` for non-blocked cases. | `NULL` when `without_block_n = 0`. |
| `meets_500_filter` | `boolean` | True when both `with_block_n >= 500` and `without_block_n >= 500`. | `true` on `9` spend areas. |
