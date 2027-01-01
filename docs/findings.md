# Findings

ProcureAtlas evaluates 251,270 analysis-eligible 2018 procurement line items (from 251,734 raw items and 1,595,923 raw events) using analytical outputs in [results/tables/](../results/tables/). The source contains a cumulative monetary field, but it is excluded from analytical KPIs. The project therefore does not estimate total spend or financial exposure, and because contractual payment terms and SLA due dates are absent from the log, reported durations and group differences reflect observational patterns rather than confirmed payment lateness or proven root causes.

## 1. How Does the Procurement Process Operate?

- **Observed result:**
  - **Workflow concentration (`variant_coverage_summary.csv`):** The 251,270 `workflow_eligible` items follow 11,938 distinct variants, including 9,001 singletons occurring once. The top 10 variants cover 59.55% of eligible items, 45 variants reach 80% coverage, and the leading sequence (`Create Purchase Order Item > Vendor creates invoice > Record Goods Receipt > Record Invoice Receipt > Clear Invoice`) accounts for 50,286 items (20.01%).
  - **Category variation (`variant_coverage_summary.csv`):** Consignment (14,495 items) reaches 80% coverage in 5 variants (281 total), whereas `3-way, invoice after GR` (15,160 items) requires 1,186 variants (4,218 total).
  - **Service Entry Sheet activity (`service_entry_summary.csv`):** Within `3-way, invoice after GR`, 5,597 items containing `Record Service Entry Sheet` (164,478 events) exhibit 3,441 distinct variants (2,589 cleared items at 81.61 days median and 232.38 days P90), compared with 777 distinct variants across 9,563 items without it (7,067 cleared items at 79.11 days median and 122.77 days P90).
  - **Pre-PO invoicing and milestone checks (`two_way_invoice_summary.csv`, `rule_summary.csv`):** In `2-way match` (729 eligible items), 514 of 593 items containing `Vendor creates invoice` (86.68%) log the first vendor invoice before PO creation. Milestone checks flag 89 `Clearance after GR` cases in `3-way, invoice before GR`, while 47,815 items in `3-way, invoice before GR` and 4,052 in `3-way, invoice after GR` return `Insufficient evidence`.
- **Interpretation:** Standard orders cluster around a small set of core sequences, whereas service-entry items record a much larger number of distinct variants alongside repeated service-entry logging without a large median clearance shift. Pre-PO vendor invoicing appears common inside the limited `2-way match` group rather than isolated anomalies, while missing milestone timestamps limit automated milestone-order rule coverage without proving that those items remain open.
- **Recommended review:** Normalize repeated `Record Service Entry Sheet` loops when monitoring workflow conformance, inspect the 89 flagged `Clearance after GR` items and review authorization workflows for pre-PO invoicing inside `2-way match`.

## 2. Where Do the Longest Observed Durations Occur?

- **Observed result:**
  - **Item-level clearance and receipt (`performance_summary.csv`):** Among 183,545 `clearance_eligible` invoice-based items, observed duration from PO creation to last `Clear Invoice` has a median of 77.64 days (127.95 days P90), compared with 20.22 days median for Consignment receipt (13,464 items) and 7.30 days for cleared `2-way match` items (253 items).
  - **Slowest reliably ordered transitions (`bottleneck_summary.csv`):** `Record Invoice Receipt -> Clear Invoice` shows a 36.10-day median across 134,348 occurrences (91.01 days P90), while `Remove Payment Block -> Clear Invoice` shows a 26.39-day median across 48,470 occurrences (92.35 days P90).
  - **Order-to-receipt comparison (`bottleneck_summary.csv`):** By contrast, `Create Purchase Order Item -> Record Goods Receipt` shows a 13.08-day median across 73,592 occurrences. Because the 77.64-day overall clearance median and 36.10-day adjacent transition median are calculated over different observation populations, they are not proportional components of a single sum.
- **Interpretation:** The longest logged waiting intervals occur between invoice posting, block removal and invoice clearing rather than between purchase order creation and goods receipt. Because payment terms and run calendars are unavailable, these elapsed intervals reflect logged calendar spans rather than active AP processing time or confirmed late payment.
- **Recommended review:** Compare invoice-to-clearing durations against vendor credit terms and scheduled AP payment runs before classifying post-invoice waits as avoidable operational queues.

## 3. Which Recorded Exceptions Are Associated with Longer Clearance Times?

- **Observed result:**
  - **Lifetime incidence (`exception_summary.csv`):** Recorded payment-block removal incidence is 23.58% across eligible invoice-based items (55,834 of 236,775 items; `Set Payment Block` is logged on 121 eligible items). Recorded PO modifications (price or quantity) occur in 10.53% of eligible items (26,462 of 251,270 items), and `Cancel Invoice Receipt` occurs in 2.72% of invoice-based items (6,446 of 236,775 items).
  - **Post-clearance reversals (`exception_summary.csv`):** Among 5,930 cleared items with `Cancel Invoice Receipt`, 867 items (14.62%) log a cancellation after `last_clear_at`.
  - **Clearance-window group comparison (`exception_comparison.csv`):** Measuring within the clearance window `[created_at, last_clear_at)` across cleared `3-way, invoice before GR` items (173,636 items) and `3-way, invoice after GR` invoice cancellations gives:

| Category & Recorded Exception | With Marker (n) | With Median (d) | Without Marker (n) | Without Median (d) | Observed Difference (d) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `3-way, invoice before GR` — `Remove Payment Block` | 48,479 | 86.71 | 125,157 | 72.74 | +13.97 |
| `3-way, invoice before GR` — `PO Modification (Price or Qty)` | 18,283 | 96.55 | 155,353 | 74.91 | +21.64 |
| `3-way, invoice before GR` — `Cancel Invoice Receipt` | 4,576 | 99.02 | 169,060 | 77.14 | +21.88 |
| `3-way, invoice after GR` — `Cancel Invoice Receipt` | 468 | 154.19 | 9,188 | 78.65 | +75.54 |

- **Interpretation:** Window-restricted exceptions isolate pre-clearance events from post-clearance accounting revisions and remain associated with multi-week higher median clearance durations, though longer-running orders also have wider exposure windows in which edits or reversals can occur.
- **Recommended review:** Separate post-clearance reversals from pre-clearing rework queues, and examine order-entry pricing and quantity discrepancies behind recorded PO modifications (which are events associated with user-resource identifiers).

## 4. Which Vendors and Spend Areas Should Receive Operational Review?

- **Observed result:**
  - **Spend-area concentration (`spend_area_summary.csv`):** Across eligible invoice-based items, Packaging (28,869 affected items; 28.70% incidence) and Sales (13,694 affected items; 20.87% incidence) contribute 76.23% (42,563 of 55,834) of all items with recorded payment-block removal.
  - **Within-spend-area comparison (`within_area_gap.csv`):** Inside cleared `3-way, invoice before GR`, nine qualifying spend areas satisfy the `>= 500` sample filter per group (168,105 total items: 47,100 with in-window `Remove Payment Block` vs. 121,005 without). Their pooled clearance gap is +14.03 days (86.71 vs. 72.68 days), whereas individual area gaps range from -1.45 days in Solvents (554 vs. 1,213 items) to +8.05 days in Specialty Resins (541 vs. 977 items), with +5.86 days in Packaging (24,100 vs. 49,087) and +1.11 days in Sales (12,399 vs. 40,878).
  - **Candidate suppliers (`vendor_summary.csv`):** High-volume or high-incidence candidates include `vendorID_0136` (14,470 eligible invoice items, 46.75% recorded payment-block removal incidence, 126.22 days dominant 3-way median), `vendorID_0197` (3,055 eligible items, 69.56% recorded PO modification incidence, 157.01 days median) and `vendorID_0524` (1,910 eligible invoice items, 62.46% recorded payment-block removal incidence).
  - **Consignment denominator check (`vendor_summary.csv`):** By contrast, `vendorID_0188` (3,592 eligible items) holds 3,484 `Consignment` items and only 108 invoice-eligible items (50 with recorded payment-block removal, 46.30%; 34 cleared).
- **Interpretation:** Within-area median gaps are consistently smaller than the +14.03-day pooled gap across those nine areas, which suggests that differences in spend-area composition (Packaging carrying longer baseline durations and higher incidence than Sales) may contribute to the aggregate association. Vendor comparisons require explicit invoice-eligible denominators so consignment-heavy suppliers are not misread.
- **Recommended review:** Review `vendorID_0136`, `vendorID_0197`, `vendorID_0524` and Packaging invoicing workflows based on combined item volume, exception incidence and observed clearance duration, and report consignment and invoice denominators separately in vendor scorecards.
