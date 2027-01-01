-- Vendor concentration, spend-area comparisons, and within-area payment-block gaps.
CREATE TEMP VIEW v_vendor_summary AS
WITH vendor_agg AS (
    SELECT
        vendor_id,
        vendor_name,
        COUNT(*) AS raw_cases,
        COUNT(*) FILTER (WHERE analysis_eligible) AS eligible_cases,
        COUNT(*) FILTER (WHERE analysis_eligible AND item_category = 'Consignment') AS consignment_eligible_cases,
        COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based) AS invoice_eligible_cases,
        COUNT(*) FILTER (WHERE clearance_eligible) AS clearance_eligible_cases,
        ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS median_clearance_days,
        ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS p90_clearance_days,
        COUNT(*) FILTER (WHERE clearance_eligible AND item_category = '3-way, invoice before GR') AS dom_3way_clearance_n,
        ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days)
            FILTER (WHERE clearance_eligible AND item_category = '3-way, invoice before GR'))::NUMERIC, 2) AS dom_3way_median_clearance_days,
        COUNT(*) FILTER (WHERE analysis_eligible AND has_po_modification) AS po_mod_affected_n,
        ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND has_po_modification)::NUMERIC
            / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible), 0), 4) AS po_mod_rate,
        COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal) AS block_removal_affected_n,
        ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal)::NUMERIC
            / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based), 0), 4) AS block_removal_rate,
        COUNT(*) FILTER (WHERE analysis_eligible AND has_reversal) AS reversal_affected_n,
        ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND has_reversal)::NUMERIC
            / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible), 0), 4) AS reversal_rate
    FROM case_metrics
    WHERE vendor_id <> 'Unknown'
    GROUP BY vendor_id, vendor_name
),
ranked_vendors AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY eligible_cases DESC, vendor_id ASC) AS vendor_rank,
        *
    FROM vendor_agg
)
SELECT
    vendor_rank,
    (vendor_rank <= 25) AS is_top_25,
    vendor_id,
    vendor_name,
    raw_cases,
    eligible_cases,
    consignment_eligible_cases,
    invoice_eligible_cases,
    clearance_eligible_cases,
    median_clearance_days,
    p90_clearance_days,
    dom_3way_clearance_n,
    dom_3way_median_clearance_days,
    po_mod_affected_n,
    po_mod_rate,
    block_removal_affected_n,
    block_removal_rate,
    reversal_affected_n,
    reversal_rate
FROM ranked_vendors
ORDER BY vendor_rank ASC;

CREATE TEMP VIEW v_spend_area_summary AS
SELECT
    spend_area,
    COUNT(*) AS raw_cases,
    COUNT(*) FILTER (WHERE analysis_eligible) AS eligible_cases,
    COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based) AS invoice_eligible_cases,
    COUNT(*) FILTER (WHERE clearance_eligible) AS clearance_eligible_cases,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS median_clearance_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS p90_clearance_days,
    COUNT(*) FILTER (WHERE clearance_eligible AND item_category = '3-way, invoice before GR') AS dom_3way_clearance_n,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days)
        FILTER (WHERE clearance_eligible AND item_category = '3-way, invoice before GR'))::NUMERIC, 2) AS dom_3way_median_clearance_days,
    COUNT(*) FILTER (WHERE analysis_eligible AND has_po_modification) AS po_mod_affected_n,
    ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND has_po_modification)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible), 0), 4) AS po_mod_rate,
    COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal) AS block_removal_affected_n,
    ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based), 0), 4) AS block_removal_area_rate,
    ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal)::NUMERIC
        / NULLIF(SUM(COUNT(*) FILTER (WHERE analysis_eligible AND is_invoice_based AND has_payment_block_removal)) OVER (), 0), 4) AS block_removal_area_share,
    COUNT(*) FILTER (WHERE analysis_eligible AND has_reversal) AS reversal_affected_n,
    ROUND(COUNT(*) FILTER (WHERE analysis_eligible AND has_reversal)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE analysis_eligible), 0), 4) AS reversal_rate
FROM case_metrics
GROUP BY spend_area
ORDER BY eligible_cases DESC, spend_area ASC;

-- Clearance-window payment-block comparison inside [created_at, last_clear_at) by spend area.
CREATE TEMP VIEW v_within_area_gap AS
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
    -- Require >=500 cases in both arms to avoid unstable small-sample median comparisons.
    (COUNT(*) FILTER (WHERE has_window_payment_block_removal) >= 500
     AND COUNT(*) FILTER (WHERE NOT has_window_payment_block_removal) >= 500) AS meets_500_filter
FROM case_metrics
WHERE item_category = '3-way, invoice before GR'
  AND clearance_eligible = TRUE
  AND spend_area <> 'Unknown'
GROUP BY spend_area
ORDER BY meets_500_filter DESC, total_dom_clearance_n DESC, spend_area ASC;

\copy (SELECT * FROM v_vendor_summary) TO 'results/tables/vendor_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_spend_area_summary) TO 'results/tables/spend_area_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_within_area_gap) TO 'results/tables/within_area_gap.csv' WITH (FORMAT csv, HEADER true)

-- Verification queries
SELECT
    vendor_rank,
    vendor_id,
    vendor_name,
    eligible_cases,
    consignment_eligible_cases,
    invoice_eligible_cases,
    clearance_eligible_cases,
    dom_3way_clearance_n,
    dom_3way_median_clearance_days,
    po_mod_rate,
    block_removal_rate
FROM v_vendor_summary
WHERE is_top_25 = TRUE
ORDER BY vendor_rank ASC;

SELECT * FROM v_spend_area_summary;

SELECT
    SUM(raw_cases) AS total_raw_cases,
    SUM(eligible_cases) AS total_eligible_cases,
    SUM(block_removal_affected_n) AS total_block_removal_cases,
    SUM(block_removal_affected_n) FILTER (WHERE spend_area IN ('Packaging', 'Sales')) AS packaging_sales_block_cases,
    ROUND(
        SUM(block_removal_affected_n) FILTER (WHERE spend_area IN ('Packaging', 'Sales'))::NUMERIC
        / NULLIF(SUM(block_removal_affected_n), 0),
        4
    ) AS packaging_sales_exact_share,
    SUM(block_removal_area_share) AS sum_block_removal_area_share
FROM v_spend_area_summary;

SELECT * FROM v_within_area_gap;

WITH dom_clearance AS (
    SELECT
        cm.case_id,
        cm.spend_area,
        cm.clearance_days,
        cm.has_window_payment_block_removal,
        COALESCE(g.meets_500_filter, FALSE) AS in_qualifying_area
    FROM case_metrics cm
    LEFT JOIN v_within_area_gap g USING (spend_area)
    WHERE cm.item_category = '3-way, invoice before GR'
      AND cm.clearance_eligible = TRUE
),
scoped_comp AS (
    SELECT 'All clearance-eligible dom 3-way'::TEXT AS scope, clearance_days, has_window_payment_block_removal
    FROM dom_clearance
    UNION ALL
    SELECT 'Qualifying areas (meets_500_filter = TRUE)', clearance_days, has_window_payment_block_removal
    FROM dom_clearance
    WHERE in_qualifying_area = TRUE
)
SELECT
    scope,
    COUNT(*) AS total_dom_clearance_n,
    COUNT(*) FILTER (WHERE has_window_payment_block_removal) AS with_block_n,
    COUNT(*) FILTER (WHERE NOT has_window_payment_block_removal) AS without_block_n,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE has_window_payment_block_removal))::NUMERIC, 2) AS with_median_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT has_window_payment_block_removal))::NUMERIC, 2) AS without_median_days,
    ROUND(((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE has_window_payment_block_removal))
         - (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE NOT has_window_payment_block_removal)))::NUMERIC, 2) AS median_gap_days
FROM scoped_comp
GROUP BY scope
ORDER BY total_dom_clearance_n DESC;

SELECT
    SUM(total_dom_clearance_n) FILTER (WHERE meets_500_filter) AS filtered_areas_dom_clearance_n,
    (SELECT COUNT(*) FROM case_metrics WHERE clearance_eligible = TRUE AND item_category = '3-way, invoice before GR') AS all_dom_clearance_n,
    ROUND(
        SUM(total_dom_clearance_n) FILTER (WHERE meets_500_filter)::NUMERIC
        / NULLIF((SELECT COUNT(*) FROM case_metrics WHERE clearance_eligible = TRUE AND item_category = '3-way, invoice before GR'), 0),
        6
    ) AS covered_share
FROM v_within_area_gap;
