-- Clear tables and reset identity sequence so re-running never duplicates rows.
TRUNCATE TABLE events, cases, raw_events, raw_items RESTART IDENTITY;

\copy raw_items FROM '../private_data/prepared/items_raw.csv' WITH (FORMAT csv, HEADER true)
\copy raw_events FROM '../private_data/prepared/events_raw.csv' WITH (FORMAT csv, HEADER true)

INSERT INTO cases (
    case_id, document_id, item_id, source_item_category, item_category, item_type,
    goods_receipt_required, gr_based_invoice_verification, vendor_id, vendor_name,
    company_id, spend_area, sub_spend_area, spend_classification,
    document_type, purch_doc_category, source_system
)
SELECT
    case_id,
    document_id,
    item_id,
    item_category AS source_item_category,
    -- Evaluate Consignment first and require matching boolean flags before standardizing.
    CASE
        WHEN item_category = 'Consignment' AND item_type = 'Consignment'
            AND LOWER(goods_receipt_flag) = 'true' AND LOWER(gr_based_inv_verif_flag) = 'false'
            THEN 'Consignment'
        WHEN item_category = '2-way match' AND item_type = 'Limit'
            AND LOWER(goods_receipt_flag) = 'false' AND LOWER(gr_based_inv_verif_flag) = 'false'
            THEN '2-way match'
        WHEN item_category = '3-way match, invoice after GR'
            AND LOWER(goods_receipt_flag) = 'true' AND LOWER(gr_based_inv_verif_flag) = 'true'
            THEN '3-way, invoice after GR'
        WHEN item_category = '3-way match, invoice before GR'
            AND LOWER(goods_receipt_flag) = 'true' AND LOWER(gr_based_inv_verif_flag) = 'false'
            THEN '3-way, invoice before GR'
        ELSE 'Unresolved'
    END AS item_category,
    item_type,
    goods_receipt_flag::BOOLEAN,
    gr_based_inv_verif_flag::BOOLEAN,
    vendor_id,
    vendor_name,
    company_id,
    COALESCE(NULLIF(TRIM(spend_area), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(sub_spend_area), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(spend_classification), ''), 'Unknown'),
    document_type,
    purch_doc_category,
    source_system
FROM raw_items;

INSERT INTO events (
    case_id, source_position, activity, raw_timestamp, event_time,
    has_timestamp_issue, resource, resource_type, recorded_value
)
SELECT
    case_id,
    source_position::INTEGER,
    activity,
    COALESCE(raw_timestamp, ''),
    CASE
        WHEN NULLIF(TRIM(raw_timestamp), '') IS NOT NULL THEN TRIM(raw_timestamp)::TIMESTAMPTZ
        ELSE NULL
    END AS event_time,
    (NULLIF(TRIM(raw_timestamp), '') IS NULL) AS has_timestamp_issue,
    resource,
    CASE
        WHEN LEFT(resource, 5) = 'user_' THEN 'Human'
        WHEN LEFT(resource, 6) = 'batch_' THEN 'Batch'
        ELSE 'Unknown'
    END AS resource_type,
    NULLIF(TRIM(recorded_value), '')::NUMERIC
FROM raw_events;

SELECT 'raw_items' AS table_name, COUNT(*) AS row_count FROM raw_items
UNION ALL SELECT 'cases', COUNT(*) FROM cases
UNION ALL SELECT 'raw_events', COUNT(*) FROM raw_events
UNION ALL SELECT 'events', COUNT(*) FROM events;

SELECT item_category, COUNT(*) AS case_count FROM cases GROUP BY item_category ORDER BY case_count DESC;
SELECT resource_type, COUNT(*) AS event_count FROM events GROUP BY resource_type ORDER BY event_count DESC;
SELECT COUNT(*) AS timestamp_issue_events FROM events WHERE has_timestamp_issue = TRUE;

SELECT 'vendor_id' AS column_name,
    COUNT(*) FILTER (WHERE vendor_id = 'NONE') AS none_count,
    COUNT(*) FILTER (WHERE vendor_id = 'UNKNOWN') AS upper_unknown_count,
    COUNT(*) FILTER (WHERE vendor_id = 'Unknown') AS title_unknown_count,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(vendor_id), '') IS NULL) AS empty_count
FROM cases
UNION ALL
SELECT 'company_id',
    COUNT(*) FILTER (WHERE company_id = 'NONE'),
    COUNT(*) FILTER (WHERE company_id = 'UNKNOWN'),
    COUNT(*) FILTER (WHERE company_id = 'Unknown'),
    COUNT(*) FILTER (WHERE NULLIF(TRIM(company_id), '') IS NULL)
FROM cases
UNION ALL
SELECT 'spend_area',
    COUNT(*) FILTER (WHERE spend_area = 'NONE'),
    COUNT(*) FILTER (WHERE spend_area = 'UNKNOWN'),
    COUNT(*) FILTER (WHERE spend_area = 'Unknown'),
    COUNT(*) FILTER (WHERE NULLIF(TRIM(spend_area), '') IS NULL)
FROM cases;
