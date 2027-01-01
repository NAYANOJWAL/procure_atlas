-- Rebuild derived analytical tables from typed base tables.
DROP TABLE IF EXISTS transitions, case_metrics CASCADE;

CREATE TABLE case_metrics AS
WITH case_ties AS (
    SELECT
        case_id,
        COUNT(*)::INTEGER AS tied_timestamp_groups,
        SUM(grp_size)::INTEGER AS tied_events_n
    FROM (
        SELECT case_id, COUNT(*) AS grp_size
        FROM events
        WHERE event_time IS NOT NULL
        GROUP BY case_id, event_time
        HAVING COUNT(*) > 1
    ) tg
    GROUP BY case_id
),
case_agg AS (
    SELECT
        c.case_id,
        COUNT(e.event_id) AS event_count,
        COUNT(DISTINCT e.activity) AS distinct_activity_count,
        COUNT(e.event_id) FILTER (WHERE e.has_timestamp_issue OR e.event_time IS NULL) AS timestamp_issue_count,
        MIN(e.event_time) AS min_event_at,
        MAX(e.event_time) AS max_event_at,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Create Purchase Order Item') AS creation_count,
        MIN(e.event_time) FILTER (WHERE e.activity = 'Create Purchase Order Item') AS created_at,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Record Goods Receipt') AS gr_count,
        MIN(e.event_time) FILTER (WHERE e.activity = 'Record Goods Receipt') AS first_gr_at,
        MAX(e.event_time) FILTER (WHERE e.activity = 'Record Goods Receipt') AS last_gr_at,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Record Invoice Receipt') AS invoice_count,
        MIN(e.event_time) FILTER (WHERE e.activity = 'Record Invoice Receipt') AS first_invoice_at,
        MAX(e.event_time) FILTER (WHERE e.activity = 'Record Invoice Receipt') AS last_invoice_at,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Clear Invoice') AS clearing_count,
        MIN(e.event_time) FILTER (WHERE e.activity = 'Clear Invoice') AS first_clear_at,
        MAX(e.event_time) FILTER (WHERE e.activity = 'Clear Invoice') AS last_clear_at,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Change Quantity') AS quantity_change_n,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Change Price') AS price_change_n,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Delete Purchase Order Item') AS po_deletion_n,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Cancel Goods Receipt') AS gr_reversal_n,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Cancel Invoice Receipt') AS invoice_reversal_n,
        COUNT(e.event_id) FILTER (WHERE e.activity = 'Remove Payment Block') AS payment_block_removal_n,
        -- ' > ' does not appear in any of the 42 activity names, so the sequence string splits cleanly.
        STRING_AGG(e.activity, ' > ' ORDER BY e.event_time, e.source_position) AS raw_variant
    FROM cases c
    LEFT JOIN events e USING (case_id)
    GROUP BY c.case_id
),
case_flags AS (
    SELECT
        c.case_id,
        c.document_id,
        c.item_id,
        c.item_category,
        c.item_type,
        c.vendor_id,
        c.vendor_name,
        c.company_id,
        c.spend_area,
        c.sub_spend_area,
        c.spend_classification,
        c.document_type,
        c.purch_doc_category,
        a.event_count,
        a.distinct_activity_count,
        a.timestamp_issue_count,
        a.min_event_at,
        a.max_event_at,
        a.creation_count,
        a.created_at,
        a.gr_count,
        a.first_gr_at,
        a.last_gr_at,
        a.invoice_count,
        a.first_invoice_at,
        a.last_invoice_at,
        a.clearing_count,
        a.first_clear_at,
        a.last_clear_at,
        a.quantity_change_n,
        a.price_change_n,
        a.po_deletion_n,
        a.gr_reversal_n,
        a.invoice_reversal_n,
        a.payment_block_removal_n,
        a.raw_variant,
        (c.item_category IN ('3-way, invoice after GR', '3-way, invoice before GR', '2-way match')) AS is_invoice_based,
        (c.item_category IN ('3-way, invoice after GR', '3-way, invoice before GR', 'Consignment')) AS requires_gr,
        (COALESCE(t.tied_timestamp_groups, 0) > 0) AS has_tie,
        COALESCE(t.tied_timestamp_groups, 0) AS tied_timestamp_groups,
        COALESCE(t.tied_events_n, 0) AS tied_events_n,
        -- Compute mutually exclusive filter status in UTC before deriving analysis_eligible.
        CASE
            WHEN c.item_category = 'Unresolved' THEN 'Unresolved category'
            WHEN a.creation_count <> 1 OR a.created_at IS NULL THEN 'Missing or multiple PO creation'
            WHEN a.timestamp_issue_count > 0 THEN 'Missing or invalid timestamp'
            WHEN a.created_at < TIMESTAMPTZ '2018-01-01 00:00:00+00'
                OR a.created_at >= TIMESTAMPTZ '2019-01-01 00:00:00+00' THEN 'Created outside 2018'
            WHEN a.min_event_at < TIMESTAMPTZ '2017-01-01 00:00:00+00'
                OR a.max_event_at >= TIMESTAMPTZ '2020-01-01 00:00:00+00' THEN 'Event outside 2017-2019 window'
            ELSE 'Eligible'
        END AS exclusion_reason
    FROM cases c
    JOIN case_agg a USING (case_id)
    LEFT JOIN case_ties t USING (case_id)
),
case_eligibility AS (
    SELECT
        *,
        (exclusion_reason = 'Eligible') AS analysis_eligible,
        (exclusion_reason = 'Eligible' AND is_invoice_based AND clearing_count > 0 AND last_clear_at >= created_at) AS clearance_eligible
    FROM case_flags
),
window_exceptions AS (
    -- Flag exception events inside [created_at, last_clear_at) only for clearance-eligible items.
    SELECT
        ce.case_id,
        BOOL_OR(e.activity = 'Change Quantity') AS has_window_quantity_change,
        BOOL_OR(e.activity = 'Change Price') AS has_window_price_change,
        BOOL_OR(e.activity = 'Delete Purchase Order Item') AS has_window_po_deletion,
        BOOL_OR(e.activity = 'Cancel Goods Receipt') AS has_window_gr_reversal,
        BOOL_OR(e.activity = 'Cancel Invoice Receipt') AS has_window_invoice_reversal,
        BOOL_OR(e.activity = 'Remove Payment Block') AS has_window_payment_block_removal
    FROM case_eligibility ce
    JOIN events e USING (case_id)
    WHERE ce.clearance_eligible = TRUE
      AND e.event_time >= ce.created_at
      AND e.event_time < ce.last_clear_at
      AND e.activity IN (
          'Change Quantity',
          'Change Price',
          'Delete Purchase Order Item',
          'Cancel Goods Receipt',
          'Cancel Invoice Receipt',
          'Remove Payment Block'
      )
    GROUP BY ce.case_id
)
SELECT
    case_id,
    document_id,
    item_id,
    item_category,
    item_type,
    vendor_id,
    vendor_name,
    company_id,
    spend_area,
    sub_spend_area,
    spend_classification,
    document_type,
    purch_doc_category,
    event_count,
    distinct_activity_count,
    timestamp_issue_count,
    min_event_at,
    max_event_at,
    creation_count,
    created_at,
    gr_count,
    first_gr_at,
    last_gr_at,
    invoice_count,
    first_invoice_at,
    last_invoice_at,
    clearing_count,
    first_clear_at,
    last_clear_at,
    quantity_change_n,
    price_change_n,
    po_deletion_n,
    gr_reversal_n,
    invoice_reversal_n,
    payment_block_removal_n,
    is_invoice_based,
    requires_gr,
    has_tie,
    tied_timestamp_groups,
    tied_events_n,
    exclusion_reason,
    analysis_eligible,
    analysis_eligible AS workflow_eligible,
    clearance_eligible,
    (analysis_eligible AND item_category = 'Consignment' AND gr_count > 0 AND last_gr_at >= created_at) AS receipt_eligible,
    CASE WHEN created_at IS NOT NULL THEN DATE_TRUNC('month', created_at AT TIME ZONE 'UTC')::DATE ELSE NULL END AS created_month,
    CASE WHEN analysis_eligible THEN raw_variant ELSE NULL END AS variant,
    CASE WHEN analysis_eligible THEN EXTRACT(EPOCH FROM (max_event_at - min_event_at)) / 86400.0 ELSE NULL END AS case_span_days,
    CASE
        WHEN clearance_eligible
            THEN EXTRACT(EPOCH FROM (last_clear_at - created_at)) / 86400.0
        ELSE NULL
    END AS clearance_days,
    CASE
        WHEN analysis_eligible AND item_category = 'Consignment' AND gr_count > 0 AND last_gr_at >= created_at
            THEN EXTRACT(EPOCH FROM (last_gr_at - created_at)) / 86400.0
        ELSE NULL
    END AS receipt_days,
    (quantity_change_n > 0) AS has_quantity_change,
    (price_change_n > 0) AS has_price_change,
    (po_deletion_n > 0) AS has_po_deletion,
    (gr_reversal_n > 0) AS has_gr_reversal,
    (invoice_reversal_n > 0) AS has_invoice_reversal,
    (payment_block_removal_n > 0) AS has_payment_block_removal,
    (quantity_change_n > 0 OR price_change_n > 0) AS has_po_modification,
    ((requires_gr AND gr_reversal_n > 0) OR (is_invoice_based AND invoice_reversal_n > 0)) AS has_reversal,
    COALESCE(we.has_window_quantity_change, FALSE) AS has_window_quantity_change,
    COALESCE(we.has_window_price_change, FALSE) AS has_window_price_change,
    COALESCE(we.has_window_po_deletion, FALSE) AS has_window_po_deletion,
    COALESCE(we.has_window_gr_reversal, FALSE) AS has_window_gr_reversal,
    COALESCE(we.has_window_invoice_reversal, FALSE) AS has_window_invoice_reversal,
    COALESCE(we.has_window_payment_block_removal, FALSE) AS has_window_payment_block_removal,
    (COALESCE(we.has_window_quantity_change, FALSE) OR COALESCE(we.has_window_price_change, FALSE)) AS has_window_po_modification,
    CASE item_category
        WHEN '3-way, invoice after GR' THEN 'Invoice after GR'
        WHEN '3-way, invoice before GR' THEN 'Clearance after GR'
        WHEN 'Consignment' THEN 'No invoice on consignment'
        WHEN '2-way match' THEN 'Not applicable (2-way)'
        ELSE 'Not applicable'
    END AS rule_name,
    CASE
        WHEN NOT analysis_eligible OR item_category = 'Unresolved' THEN 'Not evaluated'
        WHEN item_category = '2-way match' THEN 'Not applicable'
        WHEN item_category = '3-way, invoice after GR' THEN
            CASE
                WHEN first_invoice_at IS NULL OR first_gr_at IS NULL OR first_invoice_at = first_gr_at THEN 'Insufficient evidence'
                WHEN first_invoice_at < first_gr_at THEN 'Review required'
                ELSE 'No observed violation'
            END
        WHEN item_category = '3-way, invoice before GR' THEN
            CASE
                WHEN first_clear_at IS NULL OR first_gr_at IS NULL OR first_clear_at = first_gr_at THEN 'Insufficient evidence'
                WHEN first_clear_at < first_gr_at THEN 'Review required'
                ELSE 'No observed violation'
            END
        WHEN item_category = 'Consignment' THEN
            CASE
                WHEN invoice_count > 0 THEN 'Review required'
                ELSE 'No observed violation'
            END
    END AS rule_status
FROM case_eligibility ce
LEFT JOIN window_exceptions we USING (case_id);

ALTER TABLE case_metrics ADD PRIMARY KEY (case_id);
CREATE INDEX idx_case_metrics_cat_elig ON case_metrics (item_category, analysis_eligible);

-- Build step-level transitions only for analysis_eligible cases.
CREATE TABLE transitions AS
WITH ordered_events AS (
    SELECT
        e.case_id,
        cm.item_category,
        e.event_id,
        e.source_position,
        e.activity,
        e.event_time,
        COUNT(*) OVER (PARTITION BY e.case_id, e.event_time) AS ts_multiplicity
    FROM events e
    JOIN case_metrics cm USING (case_id)
    WHERE cm.analysis_eligible = TRUE
),
paired AS (
    SELECT
        case_id,
        item_category,
        ROW_NUMBER() OVER w AS step_no,
        event_id AS from_event_id,
        LEAD(event_id) OVER w AS to_event_id,
        source_position AS from_position,
        LEAD(source_position) OVER w AS to_position,
        activity AS from_activity,
        LEAD(activity) OVER w AS to_activity,
        event_time AS from_time,
        LEAD(event_time) OVER w AS to_time,
        ts_multiplicity AS from_ts_multiplicity,
        LEAD(ts_multiplicity) OVER w AS to_ts_multiplicity
    FROM ordered_events
    WINDOW w AS (PARTITION BY case_id ORDER BY event_time, source_position)
)
SELECT
    case_id,
    item_category,
    step_no,
    from_event_id,
    to_event_id,
    from_position,
    to_position,
    from_activity,
    to_activity,
    from_activity || ' -> ' || to_activity AS pair,
    from_time,
    to_time,
    (from_ts_multiplicity = 1 AND to_ts_multiplicity = 1) AS order_certain,
    EXTRACT(EPOCH FROM (to_time - from_time)) AS elapsed_seconds,
    -- Mask duration when either endpoint has tied timestamps because step ordering is uncertain.
    CASE
        WHEN from_ts_multiplicity = 1 AND to_ts_multiplicity = 1
            THEN EXTRACT(EPOCH FROM (to_time - from_time)) / 86400.0
        ELSE NULL
    END AS elapsed_days
FROM paired
WHERE to_event_id IS NOT NULL;

ALTER TABLE transitions ADD PRIMARY KEY (case_id, from_position);
CREATE INDEX idx_transitions_cat_cert_pair ON transitions (item_category, order_certain, pair);

-- Verification queries
SELECT COUNT(*) AS total_case_metrics FROM case_metrics;

SELECT exclusion_reason, COUNT(*) AS case_count
FROM case_metrics
GROUP BY exclusion_reason
ORDER BY case_count DESC;

SELECT
    COUNT(*) FILTER (WHERE analysis_eligible) AS analysis_eligible_n,
    COUNT(*) FILTER (WHERE clearance_eligible) AS clearance_eligible_n,
    COUNT(*) FILTER (WHERE receipt_eligible) AS receipt_eligible_n,
    COUNT(*) FILTER (WHERE analysis_eligible AND has_tie) AS eligible_with_tie_n
FROM case_metrics;

SELECT
    COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND clearing_count > 0 AND last_clear_at < created_at) AS invoice_clear_before_created_n,
    COUNT(*) FILTER (WHERE analysis_eligible AND item_category = 'Consignment' AND gr_count > 0 AND last_gr_at < created_at) AS consignment_gr_before_created_n
FROM case_metrics;

SELECT rule_name, rule_status, COUNT(*) AS case_count
FROM case_metrics
GROUP BY rule_name, rule_status
ORDER BY rule_name, case_count DESC;

WITH trans_agg AS (
    SELECT case_id, COUNT(*) AS transition_count, SUM(elapsed_seconds) AS sum_elapsed_seconds
    FROM transitions
    GROUP BY case_id
)
SELECT
    COUNT(*) FILTER (WHERE (cm.event_count - 1) <> COALESCE(ta.transition_count, 0)) AS mismatched_transition_cases,
    SUM(COALESCE(ta.sum_elapsed_seconds, 0)) AS total_transition_seconds,
    SUM(cm.case_span_days * 86400.0) AS total_case_span_seconds,
    SUM(COALESCE(ta.sum_elapsed_seconds, 0)) - SUM(cm.case_span_days * 86400.0) AS seconds_diff
FROM case_metrics cm
LEFT JOIN trans_agg ta USING (case_id)
WHERE cm.analysis_eligible = TRUE;
