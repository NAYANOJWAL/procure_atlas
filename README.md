# ProcureAtlas — ERP Procurement Cycle-Time & Exception Analytics

ProcureAtlas analyzes purchase-to-pay event logs to understand procurement workflows, identify time-consuming process stages and examine how recorded exceptions relate to invoice clearance. Python handles data preparation, while PostgreSQL supports relational modelling and analytical queries. Reporting views support the planned Power BI dashboard.

## Business Questions

- How does the purchase-to-pay process actually operate across purchasing categories and workflow variants?
- Where do the longest observed durations occur between purchase order creation and recorded invoice clearance?
- Which recorded exceptions are associated with longer invoice clearance durations inside the measured clearance window?
- Which vendors and spend areas should receive operational review using appropriate item denominators?

## Dataset

ProcureAtlas uses the BPI Challenge 2019 ERP procurement event log (`../private_data/raw/purchases.xes`, stored outside Git). A purchasing document (`document_id`) may contain one or more line items (`item_id`), and ProcureAtlas analyzes data at the purchase-item grain (`case_id`). Items fall into four verified purchasing categories: `3-way, invoice before GR`, `3-way, invoice after GR`, `Consignment`, and `2-way match`.

| Measure | Count |
| :--- | ---: |
| Source dataset | BPI Challenge 2019 |
| Raw events | 1,595,923 |
| Purchase items | 251,734 |
| Purchasing documents | 76,349 |
| Recorded activities | 42 |
| Analysis-eligible items | 251,270 |

## System Architecture

![System Architecture](docs/system_architecture.png)

## Key Findings

- **Workflow variation:** Eligible items span 11,938 recorded workflow variants, with the top 10 covering 59.55% of eligible items.
- **PO-to-clearance duration:** Across 183,545 eligible cleared invoice-based items, the median observed duration from PO creation to last recorded invoice clearance is 77.64 days.
- **Major transition wait:** Reliably ordered adjacent `Record Invoice Receipt -> Clear Invoice` transitions show a median duration of 36.10 days.
- **Recorded payment-block removal incidence:** `Remove Payment Block` occurs in 23.58% of eligible invoice-based items (55,834 of 236,775), with Packaging and Sales accounting for 76.23% of affected items.
- **Within-spend-area comparison:** Comparing cleared `3-way, invoice before GR` items with versus without recorded payment-block removal during the clearance window across nine qualifying spend areas, individual median clearance gaps range from -1.45 to +8.05 days, compared with a pooled gap of +14.03 days across those same qualifying areas.

## Repository Structure

```text
p2p_procurement_analytics/
├── src/                    # XES extraction and CSV validation scripts
├── sql/                    # PostgreSQL schema, core model, analysis and verification scripts (01-09)
├── scripts/                # Architecture diagram generation script
├── results/
│   ├── tables/             # Analytical summary CSVs and data quality summary
│   └── figures/            # Reserved for future visual exports (not yet populated)
├── dashboard/              # Reserved for planned Power BI deliverables (not yet built)
├── docs/                   # Methodology, data dictionary, findings, references and architecture PNG
├── .gitignore
├── requirements.txt
└── README.md
```

## How to Run

1. Place `purchases.xes` externally at `../private_data/raw/purchases.xes`.
2. Create `.venv` and install pinned Python dependencies (`numpy`, `pandas`, `python-dateutil`, `tzdata`):

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

3. Create an empty PostgreSQL database named `p2p_analytics`. The commands below use `psql -w`, which requires preconfigured non-interactive PostgreSQL authentication (such as a password file or local trust authentication).
4. Run preparation and PostgreSQL scripts in numeric order (`01` drops and recreates staging/typed tables; `02` truncates before reload; `03` and `08` rebuild derived tables and views; `04`–`07` refresh CSV exports; `09` runs session verification checks):

```powershell
.\.venv\Scripts\python.exe src\extract_raw_events.py
.\.venv\Scripts\python.exe src\validate_source_data.py
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/01_create_tables.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/02_load_and_type.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/03_build_core_model.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/04_workflow_variants.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/05_cycle_time_bottlenecks.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/06_exceptions_and_rules.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/07_vendor_spend_diagnostics.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/08_bi_reporting_views.sql
psql -w -X -v ON_ERROR_STOP=1 -U postgres -d p2p_analytics -f sql/09_validate_results.sql
```

*(Diagram regeneration runs independently via `scripts/generate_architecture.py` in a separate Python environment with `matplotlib`.)*

## Documentation

- [Methodology](docs/methodology.md)
- [Data Dictionary](docs/data_dictionary.md)
- [Findings](docs/findings.md)
- [References](docs/references.md)
