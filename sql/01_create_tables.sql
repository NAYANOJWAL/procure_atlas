-- Drop typed tables before staging tables to satisfy foreign key dependencies.
DROP TABLE IF EXISTS events, cases, raw_events, raw_items CASCADE;

-- Raw staging tables match CSV headers as TEXT to avoid load failures before typing.
CREATE TABLE raw_items (
    case_id TEXT,
    document_id TEXT,
    item_id TEXT,
    item_category TEXT,
    item_type TEXT,
    goods_receipt_flag TEXT,
    gr_based_inv_verif_flag TEXT,
    vendor_id TEXT,
    vendor_name TEXT,
    company_id TEXT,
    spend_area TEXT,
    sub_spend_area TEXT,
    spend_classification TEXT,
    document_type TEXT,
    purch_doc_category TEXT,
    source_system TEXT,
    extra_attrs TEXT
);

CREATE TABLE raw_events (
    case_id TEXT,
    source_position TEXT,
    activity TEXT,
    raw_timestamp TEXT,
    resource TEXT,
    event_user TEXT,
    recorded_value TEXT,
    extra_attrs TEXT
);

CREATE TABLE cases (
    case_id TEXT PRIMARY KEY,
    document_id TEXT NOT NULL,
    item_id TEXT NOT NULL,
    source_item_category TEXT NOT NULL,
    item_category TEXT NOT NULL,
    item_type TEXT NOT NULL,
    goods_receipt_required BOOLEAN NOT NULL,
    gr_based_invoice_verification BOOLEAN NOT NULL,
    vendor_id TEXT NOT NULL,
    vendor_name TEXT NOT NULL,
    company_id TEXT NOT NULL,
    spend_area TEXT NOT NULL,
    sub_spend_area TEXT NOT NULL,
    spend_classification TEXT NOT NULL,
    document_type TEXT NOT NULL,
    purch_doc_category TEXT NOT NULL,
    source_system TEXT NOT NULL
);

CREATE TABLE events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    case_id TEXT NOT NULL REFERENCES cases(case_id),
    source_position INTEGER NOT NULL,
    activity TEXT NOT NULL,
    raw_timestamp TEXT NOT NULL,
    event_time TIMESTAMPTZ,
    has_timestamp_issue BOOLEAN NOT NULL,
    resource TEXT NOT NULL,
    resource_type TEXT NOT NULL,
    recorded_value NUMERIC,
    -- Preserve exact XML event order within each case when timestamps tie.
    UNIQUE (case_id, source_position)
);

-- Support ordered event retrieval per case across 1.6M event rows.
CREATE INDEX idx_events_case_time ON events (case_id, event_time, source_position);
