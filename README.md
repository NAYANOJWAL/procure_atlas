# ERP Procurement Cycle-Time & Exception Analytics

Analysis of 1.59M BPI Challenge 2019 purchase-to-pay logs using Python, SQL (PostgreSQL), and Power BI.

## Questions Answered
- Which workflow paths do procurement items follow, and why do variants explode?
- Where do cycle times stall between PO creation, goods receipt, invoice receipt, and clearing?
- How common are PO edits, payment blocks, reversals, and rule flags, and how do they affect clearance?
- Which spend areas and vendors carry the highest exception volumes and delays?

## Dataset & Method
- **Raw log:** `1,595,923` events, `251,734` items, `76,349` POs, `42` activities. **Clean 2018 cohort:** `251,270` items (`183,545` cleared invoice items, `13,464` receipted consignment items).
- Store item attributes (`cases`) and event rows (`events`) in separate tables so item counts stay exact.
- Split items into 4 verified purchasing categories (`3-way, invoice before GR`, `3-way, invoice after GR`, `Consignment`, `2-way match`).
- Mask step durations (`elapsed_days = NULL`) when tied timestamps make event order uncertain (`19,204` eligible cases).
- Report medians and 90th percentiles (P90) instead of averages to avoid skew from extreme tails.

## Key Findings
- **Clearing dominates cycle time:** Cleared invoice items take `77.64` days median (`127.95` P90); `Record Invoice Receipt -> Clear Invoice` (`36.10`d median) and `Remove Payment Block -> Clear Invoice` (`26.39`d) are the slowest major steps.
- **Spend-area mix explains most block delay:** Overall `+13.99`-day block gap (`86.71` vs `72.72`d) drops to `-1.45` to `+8.05` days inside the `9` major spend areas (`96.81%` of items); `Packaging` and `Sales` drive `76.24%` of all blocks.
- **Edits & reversals carry long waits:** `PO Modification` (`10.53%`, `99.99–100%` Human) shows a `+20.71`d median gap in dominant 3-way; `Cancel Invoice Receipt` (`2.72%`) shows `+20.10`d to `+70.45`d median gaps, though `867` of `5,930` (`14.6%`) cleared cases cancelled after `last_clear_at`.
- **Service receipts fragment variants:** `5,597` items with `Record Service Entry Sheet` (`164,478` events) generate `3,441` (`81.6%`) of `3-way, invoice after GR` variants with only a `+2.50`d median gap; `514` of `593` invoiced `2-way match` items invoice before PO creation.
- **Vendor targets & denominator trap:** `vendorID_0197` (`69.56%` edits, `157.01`d) and `vendorID_0524` (`62.46%` blocks) stand out, while `vendorID_0188` (`97.0%` Consignment) shows why invoice denominators matter (`50 / 108` blocked).

See full evidence and limits in [docs/findings.md](docs/findings.md) and column definitions in [docs/data_dictionary.md](docs/data_dictionary.md).

## Main Process Flow
Core transitions (`>= 15,000` non-self-loop occurrences between activities reaching `>= 10%` of eligible cases):

```mermaid
flowchart LR
    PR["Create Purchase Requisition Item"] -->|46,124| PO["Create Purchase Order Item"]
    PO -->|103,138| VI["Vendor creates invoice"]
    PO -->|77,125| GR["Record Goods Receipt"]
    PO -->|30,837| OC["Receive Order Confirmation"]
    OC -->|20,398| GR
    VI -->|110,130| GR
    VI -->|95,165| IR["Record Invoice Receipt"]
    GR -->|80,609| VI
    GR -->|112,106| IR
    GR -->|15,369| PB["Remove Payment Block"]
    IR -->|15,549| GR
    IR -->|37,616| PB
    IR -->|134,756| CL["Clear Invoice"]
    PB -->|49,419| CL
```

## Dashboard Preview
Screenshots (`results/figures/`) and PDF (`dashboard/dashboard_preview.pdf`) will be added once the Power BI report is finalized.

## Project Structure
```text
p2p_procurement_analytics/
├── src/               # Python extraction & validation scripts
├── sql/               # PostgreSQL schema, load, core model, analysis & BI views
├── results/
│   ├── tables/        # Summary CSV exports
│   └── figures/       # Dashboard & chart images
├── dashboard/         # 4-page Power BI PDF preview (PBIX kept local)
├── docs/              # Data dictionary & findings report
├── README.md
└── requirements.txt
```

## How to Run
1. Place the BPI Challenge 2019 `purchases.xes` file at `../private_data/raw/purchases.xes` (outside the repo).
2. Create and activate `.venv`, then run `pip install -r requirements.txt`.
3. Create PostgreSQL database: `createdb -U postgres p2p_analytics`.

```powershell
.venv\Scripts\python.exe src\extract_raw_events.py
.venv\Scripts\python.exe src\validate_source_data.py
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\01_create_tables.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\02_load_and_type.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\03_build_core_model.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\04_workflow_variants.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\05_cycle_time_bottlenecks.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\06_exceptions_and_rules.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\07_vendor_spend_diagnostics.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql\08_bi_reporting_views.sql
```

## Dataset Credit
BPI Challenge 2019 (Boudewijn van Dongen, 4TU.ResearchData).
