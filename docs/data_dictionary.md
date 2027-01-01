# Data Dictionary

This dictionary reflects the exact PostgreSQL schemas defined in SQL scripts `01_create_tables.sql`, `02_load_and_type.sql`, `03_build_core_model.sql` and `08_bi_reporting_views.sql`.

## Schema Overview

| Object | Purpose | Row Grain | Declared Keys / Constraints | Current Rows |
| :--- | :--- | :--- | :--- | ---: |
| `raw_items` | Unmodified staging load of `items_raw.csv` | Purchase line item | None (`TEXT` columns only) | 251,734 |
| `raw_events` | Unmodified staging load of `events_raw.csv` | Logged event | None (`TEXT` columns only) | 1,595,923 |
| `cases` | Typed purchase-item attributes and category verification | Purchase line item | `PK: case_id`; all 17 columns `NOT NULL` | 251,734 |
| `events` | Typed event history with parsed UTC time and actor group | Logged event | `PK: event_id`; `FK: case_id -> cases`; `UNIQUE (case_id, source_position)` | 1,595,923 |
| `case_metrics` | Item milestones, cohort eligibility, exceptions and rules | Purchase line item | `PK: case_id` (`NOT NULL`); other columns nullable in DDL | 251,734 |
| `transitions` | Adjacent ordered step pairs across eligible items | Step transition | `PK: (case_id, from_position)` (`NOT NULL`); other columns nullable in DDL | 1,340,699 |
| `bi_items` | Planned BI item view (omits raw timestamps and amounts) | Purchase line item | Joins to `bi_events` and `bi_transitions` on `case_id` | 251,734 |
| `bi_events` | Planned BI event view (`event_id`, `case_id`, `activity`, `resource_type`) | Logged event | Logical FK `case_id -> bi_items` | 1,595,923 |
| `bi_transitions` | Planned BI step transition view (`elapsed_days` masked on ties) | Step transition | Logical FK `case_id -> bi_items` | 1,340,699 |
| `bi_ref_variant_coverage` | Fixed-scope summary of variant fragmentation | Scope (Overall + 4 categories) | Disconnected reference view (`scope`) | 5 |
| `bi_ref_within_area_gap` | Fixed-scope summary of dominant 3-way block gaps by spend area | Known spend area | Disconnected reference view (`spend_area`) | 18 |

---

## Staging Tables (`raw_items`, `raw_events`)

Staging tables mirror CSV headers as unmodified `TEXT` columns with no primary keys, foreign keys or identity columns (`01_create_tables.sql`).

### `raw_items` (17 `TEXT` columns, 251,734 rows)
- **Columns:** `case_id`, `document_id`, `item_id`, `item_category`, `item_type`, `goods_receipt_flag`, `gr_based_inv_verif_flag`, `vendor_id`, `vendor_name`, `company_id`, `spend_area`, `sub_spend_area`, `spend_classification`, `document_type`, `purch_doc_category`, `source_system`, `extra_attrs`.

### `raw_events` (8 `TEXT` columns, 1,595,923 rows)
- **Columns:** `case_id`, `source_position`, `activity`, `raw_timestamp`, `resource`, `event_user`, `recorded_value`, `extra_attrs`.

## Typed Tables (`cases`, `events`)

### `cases` (251,734 rows)
Declared primary key `case_id` (`cases_pkey`); all 17 columns enforce `NOT NULL`.

| Column(s) | Type | Meaning & Rules |
| :--- | :--- | :--- |
| `case_id`, `document_id`, `item_id` | `text` | Composite item key (`PK`), PO document ID and zero-padded line item. |
| `source_item_category`, `item_category`, `item_type` | `text` | Raw category, verified category (`3-way, invoice before GR`, `3-way, invoice after GR`, `2-way match`, `Consignment`, `Unresolved`) and item type. |
| `goods_receipt_required`, `gr_based_invoice_verification` | `boolean` | Parsed boolean flags controlling GR and GR-based invoice rules. |
| `vendor_id`, `vendor_name`, `company_id` | `text` | Anonymized vendor ID, vendor name and company code. |
| `spend_area`, `sub_spend_area`, `spend_classification` | `text` | Spend hierarchy fields; blank raw strings map to `'Unknown'`. |
| `document_type`, `purch_doc_category`, `source_system` | `text` | PO document type, document category and source ERP/SRM system. |

### `events` (1,595,923 rows)
Constraints and indexes: `PK (event_id)`, `FK (case_id -> cases)`, `UNIQUE (case_id, source_position)` and `idx_events_case_time (case_id, event_time, source_position)`. Only `event_time` and `recorded_value` allow `NULL` in DDL.

| Column(s) | Type | Meaning & Rules |
| :--- | :--- | :--- |
| `event_id` | `bigint` | Auto-generated `IDENTITY` surrogate key (`PK`, `NOT NULL`). |
| `case_id`, `source_position` | `text`, `integer` | Item foreign key and 1-based XML trace event position (`NOT NULL`). |
| `activity`, `raw_timestamp` | `text` | Standardized activity label (`42` distinct) and raw UTC timestamp string (`NOT NULL`). |
| `event_time`, `has_timestamp_issue` | `timestamptz`, `boolean` | Parsed UTC timestamp (`0` nulls in current dataset) and missing-timestamp flag (`NOT NULL`). |
| `resource`, `resource_type` | `text` | Raw actor ID (`NONE` on 399,090 rows) and mapped group (`Human`, `Batch`, `Unknown`; `NOT NULL`). |
| `recorded_value` | `numeric` | Raw cumulative net worth (EUR) at event; nullable in DDL and excluded from KPIs and BI views. |

## Derived Tables (`case_metrics`, `transitions`)

Built with `CREATE TABLE AS` in `03_build_core_model.sql`. Only declared primary keys enforce `NOT NULL` in PostgreSQL DDL; all other columns allow `NULL` even when populated across all rows in the current build.

### `case_metrics` (251,734 rows)
Declared `PK (case_id)` (`NOT NULL`) and index `idx_case_metrics_cat_elig (item_category, analysis_eligible)`.

| Column(s) | Type | Meaning & Population Notes |
| :--- | :--- | :--- |
| `case_id` | `text` | Primary key (`NOT NULL`) matching `cases(case_id)`. |
| `document_id`..`purch_doc_category` | `text` | Copied item attributes (`document_id`, `item_id`, `item_category`, `item_type`, `vendor_id`, `vendor_name`, `company_id`, `spend_area`, `sub_spend_area`, `spend_classification`, `document_type`, `purch_doc_category`). |
| `event_count`, `distinct_activity_count`, `timestamp_issue_count` | `bigint` | Total logged events, distinct activities and invalid/missing timestamp count per item. |
| `creation_count`, `gr_count`, `invoice_count`, `clearing_count` | `bigint` | Item event counts for PO creation, Goods Receipt, Invoice Receipt and Clear Invoice. |
| `min_event_at`, `max_event_at` | `timestamptz` | Earliest and latest event timestamps across the item trace. |
| `created_at`, `first_gr_at`, `last_gr_at`, `first_invoice_at`, `last_invoice_at`, `first_clear_at`, `last_clear_at` | `timestamptz` | Milestone bounds (`NULL` when the corresponding milestone count is `0`). |
| `quantity_change_n`, `price_change_n`, `po_deletion_n`, `gr_reversal_n`, `invoice_reversal_n`, `payment_block_removal_n` | `bigint` | Lifetime item counts for the six tracked exception activities. |
| `is_invoice_based`, `requires_gr` | `boolean` | Category applicability flags for invoicing and goods-receipt rules. |
| `has_tie`, `tied_timestamp_groups`, `tied_events_n` | `boolean`, `integer` | Same-timestamp tie indicator, group count and involved event count inside the case. |
| `exclusion_reason` | `text` | Mutually exclusive cohort filter status (`Eligible` or first failing condition). |
| `analysis_eligible`, `workflow_eligible`, `clearance_eligible`, `receipt_eligible` | `boolean` | Downstream cohort, variant, invoice-clearance and consignment-receipt eligibility flags. |
| `created_month`, `variant` | `date`, `text` | UTC month start date and `' > '`-joined sequence (`variant` is `NULL` when ineligible). |
| `case_span_days`, `clearance_days`, `receipt_days` | `numeric` | Total trace span, PO-to-last-clearance and PO-to-last-GR days (`NULL` when ineligible). |
| `has_quantity_change`, `has_price_change`, `has_po_deletion`, `has_gr_reversal`, `has_invoice_reversal`, `has_payment_block_removal`, `has_po_modification`, `has_reversal` | `boolean` | Lifetime flags (`> 0` events anywhere in case; `has_reversal` category-scoped to GR/invoice rules). |
| `has_window_quantity_change`, `has_window_price_change`, `has_window_po_deletion`, `has_window_gr_reversal`, `has_window_invoice_reversal`, `has_window_payment_block_removal`, `has_window_po_modification` | `boolean` | Clearance-window flags (`TRUE` only when `clearance_eligible = true` and activity occurs in `[created_at, last_clear_at)`). |
| `rule_name`, `rule_status` | `text` | Category milestone-order rule identifier and evaluation result. |

### `transitions` (1,340,699 rows)
Composite `PK (case_id, from_position)` (`NOT NULL`) and index `idx_transitions_cat_cert_pair (item_category, order_certain, pair)`. Built across eligible items using `LEAD()`.

| Column(s) | Type | Meaning & Population Notes |
| :--- | :--- | :--- |
| `case_id`, `from_position`, `to_position`, `step_no` | `text`, `integer`, `bigint` | Composite `PK (case_id, from_position)`, next position and 1-based step index. |
| `item_category`, `from_event_id`, `to_event_id`, `from_activity`, `to_activity`, `pair` | `text`, `bigint` | Item category, adjacent event surrogate IDs, activity labels and `'from -> to'` label. |
| `from_time`, `to_time`, `order_certain` | `timestamptz`, `boolean` | Step endpoints and `TRUE` certainty flag when neither endpoint belongs to a tie group. |
| `elapsed_seconds`, `elapsed_days` | `numeric` | Exact step duration in seconds and days (`elapsed_days` set `NULL` when `order_certain = false`). |

## Planned Reporting Views (`08_bi_reporting_views.sql`)

Five views expose curated PostgreSQL data for a planned Power BI semantic model; BI relationships and visuals are not yet built in Power BI.

| View | Source | Exposed Columns & Design Rules |
| :--- | :--- | :--- |
| `bi_items` | `case_metrics` | `case_id`, `document_id`, `item_id`, item dimensions (`purch_doc_category` excluded), `created_month`, `event_count`, `distinct_activity_count`, `gr_count`, `invoice_count`, `clearing_count`, `is_invoice_based`, `requires_gr`, eligibility flags, `exclusion_reason`, `has_tie`, `case_span_days`, `clearance_days`, `receipt_days`, `variant`, `rule_name`, `rule_status`, all 8 lifetime flags, all 7 window flags and all 6 exception counts (no timestamps or `recorded_value`). |
| `bi_events` | `events` | `event_id`, `case_id`, `activity`, `resource_type` (omits timestamps, raw resource IDs and amounts). |
| `bi_transitions` | `transitions` | `case_id`, `step_no`, `pair`, `order_certain`, `elapsed_days` (`NULL` when `order_certain = false`; omits timestamps). |
| `bi_ref_variant_coverage` | `case_metrics` | Disconnected 5-row summary (`scope`, `eligible_cases`, `unique_variants`, `singleton_variants`, `top_1_share`, `top_5_share`, `top_10_share`, `variants_for_80pct`) for `workflow_eligible` items. |
| `bi_ref_within_area_gap` | `case_metrics` | Disconnected 18-row summary (`spend_area`, `total_dom_clearance_n`, `with_block_n`, `without_block_n`, `with_median_days`, `without_median_days`, `median_gap_days`, `with_p90_days`, `without_p90_days`, `meets_500_filter`) for cleared `3-way, invoice before GR`. |
