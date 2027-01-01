-- Rebuild curated Power BI views without exposing raw timestamps, user IDs, or recorded values.
DROP VIEW IF EXISTS bi_ref_within_area_gap, bi_ref_variant_coverage, bi_transitions, bi_events, bi_items CASCADE;

CREATE VIEW bi_items AS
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
    created_month,
    event_count,
    distinct_activity_count,
    gr_count,
    invoice_count,
    clearing_count,
    is_invoice_based,
    requires_gr,
    analysis_eligible,
    workflow_eligible,
    clearance_eligible,
    receipt_eligible,
    exclusion_reason,
    has_tie,
    case_span_days,
    clearance_days,
    receipt_days,
    variant,
    rule_name,
    rule_status,
    has_quantity_change,
    has_price_change,
    has_po_deletion,
    has_gr_reversal,
    has_invoice_reversal,
    has_payment_block_removal,
    has_po_modification,
    has_reversal,
    has_window_quantity_change,
    has_window_price_change,
    has_window_po_deletion,
    has_window_gr_reversal,
    has_window_invoice_reversal,
    has_window_payment_block_removal,
    has_window_po_modification,
    quantity_change_n,
    price_change_n,
    po_deletion_n,
    gr_reversal_n,
    invoice_reversal_n,
    payment_block_removal_n
FROM case_metrics;

CREATE VIEW bi_events AS
SELECT
    event_id,
    case_id,
    activity,
    resource_type
FROM events;

CREATE VIEW bi_transitions AS
SELECT
    case_id,
    step_no,
    pair,
    order_certain,
    -- Mask duration on tied endpoints where step sequence cannot be established.
    CASE WHEN order_certain THEN elapsed_days ELSE NULL END AS elapsed_days
FROM transitions;

-- Fixed-scope reference views kept separate so BI does not blend incompatible grains.
CREATE VIEW bi_ref_variant_coverage AS
WITH scoped_cases AS (
    SELECT 'Overall'::TEXT AS scope, variant
    FROM case_metrics
    WHERE workflow_eligible = TRUE
    UNION ALL
    SELECT item_category AS scope, variant
    FROM case_metrics
    WHERE workflow_eligible = TRUE
),
grouped_variants AS (
    SELECT
        scope,
        variant,
        COUNT(*) AS case_n
    FROM scoped_cases
    GROUP BY scope, variant
),
ranked_variants AS (
    SELECT
        scope,
        variant,
        case_n,
        case_n::NUMERIC / SUM(case_n) OVER (PARTITION BY scope) AS share,
        ROW_NUMBER() OVER (PARTITION BY scope ORDER BY case_n DESC, variant ASC) AS variant_rank,
        SUM(case_n) OVER (
            PARTITION BY scope
            ORDER BY case_n DESC, variant ASC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )::NUMERIC / SUM(case_n) OVER (PARTITION BY scope) AS cumulative_share
    FROM grouped_variants
)
SELECT
    scope,
    SUM(case_n) AS eligible_cases,
    COUNT(*) AS unique_variants,
    COUNT(*) FILTER (WHERE case_n = 1) AS singleton_variants,
    ROUND(COALESCE(MAX(share) FILTER (WHERE variant_rank = 1), 0), 4) AS top_1_share,
    ROUND(COALESCE(SUM(share) FILTER (WHERE variant_rank <= 5), 0), 4) AS top_5_share,
    ROUND(COALESCE(SUM(share) FILTER (WHERE variant_rank <= 10), 0), 4) AS top_10_share,
    MIN(variant_rank) FILTER (WHERE cumulative_share >= 0.80) AS variants_for_80pct
FROM ranked_variants
GROUP BY scope
ORDER BY CASE WHEN scope = 'Overall' THEN 0 ELSE 1 END, eligible_cases DESC;

CREATE VIEW bi_ref_within_area_gap AS
SELECT
    spend_area,
    COUNT(*) AS total_dom_clearance_n,
    COUNT(*) FILTER (WHERE has_window_payment_block_removal) AS with_block_n,
    COUNT(*) FILTER (WHERE NOT has_window_payment_block_removal) AS without_block_n,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE has_window_payment_block_removal))::NUMERIC, 2) AS with_median_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT has_window_payment_block_removal))::NUMERIC, 2) AS without_median_days,
    CASE
        WHEN COUNT(*) FILTER (WHERE has_window_payment_block_removal) > 0 AND COUNT(*) FILTER (WHERE NOT has_window_payment_block_removal) > 0 THEN
            ROUND(((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE has_window_payment_block_removal))
                 - (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT has_window_payment_block_removal)))::NUMERIC, 2)
        ELSE NULL
    END AS median_gap_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE has_window_payment_block_removal))::NUMERIC, 2) AS with_p90_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT has_window_payment_block_removal))::NUMERIC, 2) AS without_p90_days,
    (COUNT(*) FILTER (WHERE has_window_payment_block_removal) >= 500
     AND COUNT(*) FILTER (WHERE NOT has_window_payment_block_removal) >= 500) AS meets_500_filter
FROM case_metrics
WHERE item_category = '3-way, invoice before GR'
  AND clearance_eligible = TRUE
  AND spend_area <> 'Unknown'
GROUP BY spend_area
ORDER BY meets_500_filter DESC, total_dom_clearance_n DESC, spend_area ASC;

-- Verification queries
SELECT 'bi_items' AS view_name, COUNT(*) AS row_count FROM bi_items
UNION ALL SELECT 'bi_events', COUNT(*) FROM bi_events
UNION ALL SELECT 'bi_transitions', COUNT(*) FROM bi_transitions
UNION ALL SELECT 'bi_ref_variant_coverage', COUNT(*) FROM bi_ref_variant_coverage
UNION ALL SELECT 'bi_ref_within_area_gap', COUNT(*) FROM bi_ref_within_area_gap;

SELECT * FROM bi_ref_variant_coverage;

SELECT * FROM bi_ref_within_area_gap WHERE meets_500_filter = TRUE;
