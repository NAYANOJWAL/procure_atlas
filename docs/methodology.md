# Methodology

ProcureAtlas processes the BPI Challenge 2019 procurement event log into typed PostgreSQL tables, derived analytical models, summary CSVs and reporting views.

## 1. Data Extraction and Preparation

- **Streaming XES extraction:** [extract_raw_events.py](../src/extract_raw_events.py) parses `../private_data/raw/purchases.xes` using `xml.etree.ElementTree.iterparse` and clears each processed `<trace>` element with `elem.clear()`. This streaming pattern reduces memory pressure across 1,595,923 events and assigns a 1-based `source_position` inside each trace to record original XML event order. Any unexpected attribute keys are saved to `extra_attrs` as JSON.
- **Separated purchase-item and event CSVs:** Extraction writes `../private_data/prepared/items_raw.csv` (251,734 items) and `../private_data/prepared/events_raw.csv` (1,595,923 events). Separating item attributes from event records avoids repeating item dimensions across event rows and prevents double-counting items in SQL metrics.
- **Pre-load validation:** [validate_source_data.py](../src/validate_source_data.py) reads both prepared CSVs as text (`dtype=str`, `keep_default_na=False`) so leading zeros in identifiers (`item_id`) stay intact and empty strings remain explicit. It outputs 53 integrity, missing-value, timestamp, resource and monetary checks to [data_quality_summary.csv](../results/tables/data_quality_summary.csv) and exits non-zero if any critical check fails.

## 2. Relational Data Model

SQL modules `01_create_tables.sql` through `03_build_core_model.sql` organize PostgreSQL data across staging, typed and derived layers:

- **Staging (`raw_items`, `raw_events`):** Unconstrained `TEXT` tables truncated before each load via `\copy`.
- **Typed base tables (`cases`, `events`):** `cases` enforces `PRIMARY KEY (case_id)` and `NOT NULL` across all 17 columns; `events` enforces `PRIMARY KEY (event_id)`, `FOREIGN KEY (case_id)`, `UNIQUE (case_id, source_position)` and `NOT NULL` on required attributes (`event_time` and `recorded_value` remain nullable in DDL). Blank raw spend labels (3,289 rows) normalize to `'Unknown'`. Purchasing categories map into four verified classes (`3-way, invoice before GR`, `3-way, invoice after GR`, `Consignment`, `2-way match`) only when `item_type`, `goods_receipt_flag` and `gr_based_inv_verif_flag` match; mismatches map to `'Unresolved'` (0 observed rows).
- **Derived core tables (`case_metrics`, `transitions`):** Created via `CREATE TABLE AS` with declared primary keys (`case_metrics(case_id)` and `transitions(case_id, from_position)`). Unlike the typed base tables, non-key columns in derived tables do not carry `NOT NULL` constraints in PostgreSQL DDL, even when the current dataset contains zero nulls.
- **Reporting views (`08_bi_reporting_views.sql`):** Five views (`bi_items`, `bi_events`, `bi_transitions`, `bi_ref_variant_coverage`, `bi_ref_within_area_gap`) query PostgreSQL tables directly for a planned Power BI semantic model without reading CSV exports or exposing raw timestamps, resource IDs or `recorded_value`.

## 3. Analysis Eligibility and Exclusions

`case_metrics` evaluates mutually exclusive exclusion rules in UTC before setting `analysis_eligible`:
1. Resolved category (`item_category <> 'Unresolved'`).
2. Exactly one `Create Purchase Order Item` event with non-null `created_at`.
3. Zero missing or invalid event timestamps (`timestamp_issue_count = 0`).
4. Purchase order item created in UTC 2018 (`[2018-01-01 00:00:00+00, 2019-01-01 00:00:00+00)`).
5. All case events within the project-defined 2017–2019 boundary (`[2017-01-01 00:00:00+00, 2020-01-01 00:00:00+00)`).

This retains 251,270 eligible items and excludes 464 items (382 created outside 2018; 82 with events outside 2017–2019). Downstream denominators narrow further: `workflow_eligible` matches `analysis_eligible` (251,270); `clearance_eligible` requires `is_invoice_based = TRUE`, `clearing_count > 0` and `last_clear_at >= created_at` (183,545); `receipt_eligible` applies to `Consignment` items with `gr_count > 0` and `last_gr_at >= created_at` (13,464). Missing `Clear Invoice` events indicate no clearance was logged in the file rather than confirmed unpaid invoices.

## 4. Event Ordering and Timestamp Ties

SQL queries order events within each case deterministically using `ORDER BY event_time, source_position`. Because exact ties occur in 19,204 eligible cases (`has_tie = TRUE`), deterministic ordering relies on XML log order and does not prove the true chronological sequence between tied events.

To avoid distorting step timing with uncertain order, `transitions` marks `order_certain = TRUE` only when both adjacent endpoints appear once at their timestamp inside that case. When `order_certain = FALSE`, `elapsed_days` is set to `NULL` while `elapsed_seconds` (`>= 0`) stays populated for reconciliation against case spans.

## 5. Workflow Variant Construction

In `03_build_core_model.sql`, `STRING_AGG(e.activity, ' > ' ORDER BY e.event_time, e.source_position)` constructs full ordered activity paths (`variant`) for `analysis_eligible` items. Downstream, `04_workflow_variants.sql` ranks those `workflow_eligible` variants by frequency and calculates shares, cumulative coverage and singleton counts. Unlike transition timing, full-path variants retain tied cases and report `tied_case_n` alongside `case_n`. Supporting diagnostics examine `Record Service Entry Sheet` incidence inside `3-way, invoice after GR` (15,160 eligible items) and pre-PO `Vendor creates invoice` timestamps inside `2-way match` (729 eligible items).

Process map edges (`meets_map_threshold`) use project-defined readability thresholds (non-self-loop transitions with `>= 15,000` occurrences where both endpoints reach `>= 10%` of eligible cases), rather than ERP business rules.

## 6. Cycle-Time and Bottleneck Calculations

In `03_build_core_model.sql`, core item and transition durations divide UTC epoch differences by `86400.0`: `case_span_days` spans `min_event_at` to `max_event_at`, `clearance_days` spans `created_at` to `last_clear_at`, `receipt_days` spans `created_at` to `last_gr_at`, and `transitions` pairs adjacent events via `LEAD()` (masking `elapsed_days` to `NULL` when `order_certain = FALSE`). Downstream, `05_cycle_time_bottlenecks.sql` summarizes and compares those precomputed durations across overall and category scopes, restricts transition bottlenecks to `order_certain = TRUE` steps, and isolates untied top-variant steps in `happy_path_steps.csv`.

ProcureAtlas emphasizes the median (the midpoint separating the faster and slower half of cases) and P90 (the 90th percentile duration exceeded by the slowest 10% of cases) rather than means alone, because extreme long-tail cases skew averages upward. Logged durations measure wall-clock elapsed time between timestamps, not active human effort or confirmed payment lateness.

## 7. Exception Classification and Observation Windows

`case_metrics` builds two separate measurements for tracked exceptions (`Change Quantity`, `Change Price`, `Delete Purchase Order Item`, `Cancel Goods Receipt`, `Cancel Invoice Receipt`, `Remove Payment Block`, plus composite PO modification and reversal flags):

- **Full-history flags (`has_*`):** True when an activity occurs anywhere in the item's event log, used for lifetime incidence (`v_exception_summary`) alongside post-clearance event counts (`event_time > last_clear_at`). Denominators follow applicability: 251,270 eligible items, 250,541 `requires_gr` items, or 236,775 `is_invoice_based` items.
- **Clearance-window flags (`has_window_*`):** True only for `clearance_eligible` items when an exception occurs inside the half-open interval `[created_at, last_clear_at)`—meaning `created_at` is included and `last_clear_at` is excluded (`event_time >= created_at AND event_time < last_clear_at`).

Clearance-time comparisons (`v_exception_comparison`) group solely by `has_window_*` within each invoice-based category (`Cancel Goods Receipt` restricted to `requires_gr = TRUE`), keeping post-clearance activity (such as 867 cases with `Cancel Invoice Receipt` after `last_clear_at`) out of comparison flags. However, window restriction does not remove confounding factors or exposure-duration bias, because longer-running orders span wider time windows in which edits or reversals can occur.

Category conformance checks compare recorded milestones against category expectations: the two 3-way category checks compare first recorded milestone timestamps (`first_invoice_at` vs. `first_gr_at` for `Invoice after GR`; `first_clear_at` vs. `first_gr_at` for `Clearance after GR`, returning `Insufficient evidence` when either timestamp is missing or equal), while `No invoice on consignment` checks recorded `Record Invoice Receipt` counts (`invoice_count > 0`). These are limited milestone checks rather than full ERP audit controls. Event actor prefixes map to `resource_type` (`Human` for `user_*`, `Batch` for `batch_*`, `Unknown` for `NONE` or others), which classifies system resource labels rather than proving interactive human work.

## 8. Vendor and Spend-Area Comparisons

`07_vendor_spend_diagnostics.sql` ranks 1,975 non-`Unknown` vendors (`is_top_25` marks the top 25 by eligible volume) and keeps denominators explicit (`consignment_eligible_cases` vs. `invoice_eligible_cases`). Spend-area diagnostics include all 21 areas (`Unknown` preserved) and distinguish within-area incidence from share of total affected invoice items. For `within_area_gap.csv`, comparisons within cleared `3-way, invoice before GR` items apply a project-defined reporting threshold (`meets_500_filter`: `>= 500` cases in both comparison groups; satisfied by 9 areas covering 168,105 of 173,636 cases), rather than a guarantee of statistical stability.

## 9. Validation and Reconciliation

`09_validate_results.sql` stores 23 checks in temporary table `pg_temp.validation_checks` and raises a PostgreSQL exception under `ON_ERROR_STOP=1` if any check returns `FAIL` or `NULL`. Checks verify source-to-derived table row counts, category and cohort totals, transition counts (`eligible_events - eligible_cases`), per-item transition parity, tie-masking behavior, duration validity, `<= 0.001`-second transition-to-case-span reconciliation, clearance-window flag invariants and view accessibility.

## 10. Analytical Limitations

- **No payment terms or SLA targets:** Contractual credit days (e.g., net-30) and payment calendars are missing, preventing separation of scheduled credit waits from settlement queues.
- **Partial payment-block logging:** `Set Payment Block` appears on only 121 eligible items vs. 55,834 items with `Remove Payment Block`, and block reason codes are unavailable.
- **Observational design:** Observed cycle-time gaps reflect associations in logged events and cannot establish causal effects.
- **No spend weighting or full actor coverage:** Vendor IDs are anonymized, monetary exposure is excluded from analytical metrics, 399,090 events (25.01%) carry resource `NONE`, 3,289 raw items lack spend taxonomy labels, and 19,204 eligible items contain tied timestamps.
