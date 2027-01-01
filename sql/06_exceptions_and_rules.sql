-- Exceptions, clearance-time comparisons, conformance rules, and resource mix summaries.
-- Full-history lifetime exception incidence across eligible cases, plus post-clearance counts.
CREATE TEMP VIEW v_exception_summary AS
WITH after_clearance_counts AS (
    -- Count exception events occurring strictly after last Clear Invoice on clearance-eligible cases.
    SELECT
        e.activity,
        COUNT(DISTINCT e.case_id) AS after_clearance_affected_n,
        COUNT(*) AS after_clearance_events_n
    FROM events e
    JOIN case_metrics cm USING (case_id)
    WHERE cm.clearance_eligible = TRUE
      AND e.event_time > cm.last_clear_at
      AND e.activity IN (
          'Change Quantity',
          'Change Price',
          'Delete Purchase Order Item',
          'Cancel Goods Receipt',
          'Cancel Invoice Receipt',
          'Remove Payment Block'
      )
    GROUP BY e.activity
),
marker_stats AS (
    SELECT 1 AS sort_order, 'PO Modification (Price or Qty)'::TEXT AS marker, NULL::TEXT AS activity_key,
        'analysis_eligible'::TEXT AS scope_rule, COUNT(*) AS eligible_n,
        COUNT(*) FILTER (WHERE has_po_modification) AS affected_n,
        SUM(quantity_change_n + price_change_n) AS event_n,
        COUNT(*) FILTER (WHERE clearance_eligible AND has_po_modification) AS clearance_eligible_affected_n
    FROM case_metrics WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 2, 'Change Quantity', 'Change Quantity', 'analysis_eligible', COUNT(*),
        COUNT(*) FILTER (WHERE has_quantity_change), SUM(quantity_change_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_quantity_change)
    FROM case_metrics WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 3, 'Change Price', 'Change Price', 'analysis_eligible', COUNT(*),
        COUNT(*) FILTER (WHERE has_price_change), SUM(price_change_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_price_change)
    FROM case_metrics WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 4, 'Delete Purchase Order Item', 'Delete Purchase Order Item', 'analysis_eligible', COUNT(*),
        COUNT(*) FILTER (WHERE has_po_deletion), SUM(po_deletion_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_po_deletion)
    FROM case_metrics WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 5, 'Cancel Goods Receipt', 'Cancel Goods Receipt', 'analysis_eligible AND requires_gr', COUNT(*),
        COUNT(*) FILTER (WHERE has_gr_reversal), SUM(gr_reversal_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_gr_reversal)
    FROM case_metrics WHERE analysis_eligible = TRUE AND requires_gr = TRUE
    UNION ALL
    SELECT 6, 'Cancel Invoice Receipt', 'Cancel Invoice Receipt', 'analysis_eligible AND is_invoice_based', COUNT(*),
        COUNT(*) FILTER (WHERE has_invoice_reversal), SUM(invoice_reversal_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_invoice_reversal)
    FROM case_metrics WHERE analysis_eligible = TRUE AND is_invoice_based = TRUE
    UNION ALL
    SELECT 7, 'Remove Payment Block', 'Remove Payment Block', 'analysis_eligible AND is_invoice_based', COUNT(*),
        COUNT(*) FILTER (WHERE has_payment_block_removal), SUM(payment_block_removal_n),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_payment_block_removal)
    FROM case_metrics WHERE analysis_eligible = TRUE AND is_invoice_based = TRUE
    UNION ALL
    SELECT 8, 'Combined Applicable Reversal', NULL, 'analysis_eligible AND (requires_gr OR is_invoice_based)', COUNT(*),
        COUNT(*) FILTER (WHERE has_reversal),
        SUM(CASE WHEN requires_gr THEN gr_reversal_n ELSE 0 END + CASE WHEN is_invoice_based THEN invoice_reversal_n ELSE 0 END),
        COUNT(*) FILTER (WHERE clearance_eligible AND has_reversal)
    FROM case_metrics WHERE analysis_eligible = TRUE AND (requires_gr = TRUE OR is_invoice_based = TRUE)
)
SELECT
    m.marker,
    m.scope_rule,
    m.eligible_n,
    m.affected_n,
    m.event_n,
    ROUND(m.affected_n::NUMERIC / NULLIF(m.eligible_n, 0), 4) AS rate,
    m.clearance_eligible_affected_n,
    CASE WHEN m.activity_key IS NOT NULL THEN COALESCE(ac.after_clearance_affected_n, 0) ELSE NULL END AS after_clearance_affected_n,
    CASE WHEN m.activity_key IS NOT NULL THEN COALESCE(ac.after_clearance_events_n, 0) ELSE NULL END AS after_clearance_events_n
FROM marker_stats m
LEFT JOIN after_clearance_counts ac ON ac.activity = m.activity_key
ORDER BY m.sort_order ASC;

-- Clearance-window exception comparisons using events inside [created_at, last_clear_at).
CREATE TEMP VIEW v_exception_comparison AS
WITH flagged_cases AS (
    SELECT 'Change Quantity'::TEXT AS marker, item_category, clearance_days, has_window_quantity_change AS flag_val
    FROM case_metrics WHERE clearance_eligible = TRUE
    UNION ALL
    SELECT 'Change Price', item_category, clearance_days, has_window_price_change
    FROM case_metrics WHERE clearance_eligible = TRUE
    UNION ALL
    SELECT 'PO Modification (Price or Qty)', item_category, clearance_days, has_window_po_modification
    FROM case_metrics WHERE clearance_eligible = TRUE
    UNION ALL
    SELECT 'Delete Purchase Order Item', item_category, clearance_days, has_window_po_deletion
    FROM case_metrics WHERE clearance_eligible = TRUE
    UNION ALL
    -- Cancel Goods Receipt applies only to GR-requiring invoice categories.
    SELECT 'Cancel Goods Receipt', item_category, clearance_days, has_window_gr_reversal
    FROM case_metrics WHERE clearance_eligible = TRUE AND requires_gr = TRUE
    UNION ALL
    SELECT 'Cancel Invoice Receipt', item_category, clearance_days, has_window_invoice_reversal
    FROM case_metrics WHERE clearance_eligible = TRUE
    UNION ALL
    SELECT 'Remove Payment Block', item_category, clearance_days, has_window_payment_block_removal
    FROM case_metrics WHERE clearance_eligible = TRUE
)
SELECT
    marker,
    item_category,
    COUNT(*) FILTER (WHERE flag_val) AS with_n,
    COUNT(*) FILTER (WHERE NOT flag_val) AS without_n,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE flag_val))::NUMERIC, 2) AS with_median_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT flag_val))::NUMERIC, 2) AS without_median_days,
    CASE
        WHEN COUNT(*) FILTER (WHERE flag_val) > 0 AND COUNT(*) FILTER (WHERE NOT flag_val) > 0 THEN
            ROUND(((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE flag_val))
                 - (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT flag_val)))::NUMERIC, 2)
        ELSE NULL
    END AS median_gap_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE flag_val))::NUMERIC, 2) AS with_p90_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT flag_val))::NUMERIC, 2) AS without_p90_days
FROM flagged_cases
GROUP BY marker, item_category
ORDER BY item_category ASC, marker ASC;

CREATE TEMP VIEW v_rule_summary AS
SELECT
    item_category,
    rule_name,
    rule_status,
    COUNT(*) AS case_n,
    ROUND(COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER (PARTITION BY item_category), 4) AS category_share
FROM case_metrics
GROUP BY item_category, rule_name, rule_status
ORDER BY item_category ASC, case_n DESC;

CREATE TEMP VIEW v_resource_summary AS
SELECT
    e.activity,
    e.resource_type,
    COUNT(*) AS event_n,
    SUM(COUNT(*)) OVER (PARTITION BY e.activity) AS activity_total_n,
    ROUND(COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER (PARTITION BY e.activity), 4) AS share
FROM events e
JOIN case_metrics cm USING (case_id)
WHERE cm.analysis_eligible = TRUE
GROUP BY e.activity, e.resource_type
ORDER BY activity_total_n DESC, e.activity ASC, event_n DESC;

\copy (SELECT * FROM v_exception_summary) TO 'results/tables/exception_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_exception_comparison) TO 'results/tables/exception_comparison.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_rule_summary) TO 'results/tables/rule_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_resource_summary) TO 'results/tables/resource_summary.csv' WITH (FORMAT csv, HEADER true)

-- Verification queries
SELECT * FROM v_exception_summary;

SELECT 'Change Quantity'::TEXT AS marker, COUNT(*) AS raw_total_cases, COUNT(*) FILTER (WHERE has_quantity_change) AS raw_affected_n, SUM(quantity_change_n) AS raw_event_n FROM case_metrics
UNION ALL SELECT 'Change Price', COUNT(*), COUNT(*) FILTER (WHERE has_price_change), SUM(price_change_n) FROM case_metrics
UNION ALL SELECT 'Delete Purchase Order Item', COUNT(*), COUNT(*) FILTER (WHERE has_po_deletion), SUM(po_deletion_n) FROM case_metrics
UNION ALL SELECT 'Cancel Goods Receipt', COUNT(*), COUNT(*) FILTER (WHERE has_gr_reversal), SUM(gr_reversal_n) FROM case_metrics
UNION ALL SELECT 'Cancel Invoice Receipt', COUNT(*), COUNT(*) FILTER (WHERE has_invoice_reversal), SUM(invoice_reversal_n) FROM case_metrics
UNION ALL SELECT 'Remove Payment Block', COUNT(*), COUNT(*) FILTER (WHERE has_payment_block_removal), SUM(payment_block_removal_n) FROM case_metrics;

SELECT *
FROM v_exception_comparison
WHERE item_category IN ('3-way, invoice before GR', '3-way, invoice after GR');

SELECT * FROM v_rule_summary;

SELECT *
FROM v_resource_summary
WHERE activity IN (
    'Create Purchase Order Item',
    'Record Goods Receipt',
    'Record Invoice Receipt',
    'Clear Invoice',
    'Remove Payment Block',
    'Change Quantity',
    'Change Price',
    'Cancel Invoice Receipt'
);
