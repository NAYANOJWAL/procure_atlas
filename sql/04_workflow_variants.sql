-- Build temporary views so multi-line CTEs export cleanly via single-line \copy.
CREATE TEMP VIEW v_activity_summary AS
WITH ordered_eligible AS (
    SELECT
        e.case_id,
        e.activity,
        ROW_NUMBER() OVER (PARTITION BY e.case_id ORDER BY e.event_time, e.source_position) AS rn_first,
        ROW_NUMBER() OVER (PARTITION BY e.case_id ORDER BY e.event_time DESC, e.source_position DESC) AS rn_last
    FROM events e
    JOIN case_metrics cm USING (case_id)
    WHERE cm.analysis_eligible = TRUE
),
endpoint_counts AS (
    SELECT
        activity,
        COUNT(*) FILTER (WHERE rn_first = 1) AS first_activity_n,
        COUNT(*) FILTER (WHERE rn_last = 1) AS last_activity_n
    FROM ordered_eligible
    GROUP BY activity
),
activity_counts AS (
    SELECT
        e.activity,
        COUNT(*) AS raw_event_n,
        COUNT(DISTINCT e.case_id) AS raw_case_n,
        COUNT(*) FILTER (WHERE cm.analysis_eligible) AS eligible_event_n,
        COUNT(DISTINCT e.case_id) FILTER (WHERE cm.analysis_eligible) AS eligible_case_n
    FROM events e
    JOIN case_metrics cm USING (case_id)
    GROUP BY e.activity
)
SELECT
    a.activity,
    a.raw_event_n,
    a.raw_case_n,
    a.eligible_event_n,
    a.eligible_case_n,
    COALESCE(ep.first_activity_n, 0) AS first_activity_n,
    COALESCE(ep.last_activity_n, 0) AS last_activity_n
FROM activity_counts a
LEFT JOIN endpoint_counts ep USING (activity)
ORDER BY a.raw_event_n DESC, a.activity ASC;

CREATE TEMP VIEW v_category_summary AS
SELECT
    item_category,
    COUNT(*) AS raw_cases,
    COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER () AS raw_share,
    COUNT(*) FILTER (WHERE analysis_eligible) AS eligible_cases,
    COUNT(*) FILTER (WHERE analysis_eligible)::NUMERIC
        / NULLIF(SUM(COUNT(*) FILTER (WHERE analysis_eligible)) OVER (), 0) AS eligible_share,
    COUNT(*) FILTER (WHERE clearance_eligible) AS clearance_eligible_cases,
    COUNT(*) FILTER (WHERE receipt_eligible) AS receipt_eligible_cases
FROM case_metrics
GROUP BY item_category
ORDER BY raw_cases DESC, item_category ASC;

CREATE TEMP VIEW v_variant_summary AS
WITH scoped_cases AS (
    SELECT 'Overall'::TEXT AS scope, variant, has_tie
    FROM case_metrics
    WHERE workflow_eligible = TRUE
    UNION ALL
    SELECT item_category AS scope, variant, has_tie
    FROM case_metrics
    WHERE workflow_eligible = TRUE
),
grouped_variants AS (
    SELECT
        scope,
        variant,
        COUNT(*) AS case_n,
        COUNT(*) FILTER (WHERE has_tie) AS tied_case_n
    FROM scoped_cases
    GROUP BY scope, variant
)
SELECT
    scope,
    variant,
    case_n,
    tied_case_n,
    case_n::NUMERIC / SUM(case_n) OVER (PARTITION BY scope) AS share,
    ROW_NUMBER() OVER (PARTITION BY scope ORDER BY case_n DESC, variant ASC) AS variant_rank,
    SUM(case_n) OVER (
        PARTITION BY scope
        ORDER BY case_n DESC, variant ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )::NUMERIC / SUM(case_n) OVER (PARTITION BY scope) AS cumulative_share
FROM grouped_variants
ORDER BY scope ASC, variant_rank ASC;

CREATE TEMP VIEW v_transition_summary AS
WITH eligible_total AS (
    SELECT COUNT(*) AS total_eligible_cases
    FROM case_metrics
    WHERE analysis_eligible = TRUE
),
activity_reach AS (
    SELECT
        e.activity,
        COUNT(DISTINCT e.case_id) AS eligible_case_reach
    FROM events e
    JOIN case_metrics cm USING (case_id)
    WHERE cm.analysis_eligible = TRUE
    GROUP BY e.activity
),
grouped_transitions AS (
    SELECT
        from_activity,
        to_activity,
        pair,
        COUNT(*) AS occurrence_n,
        COUNT(DISTINCT case_id) AS case_n,
        COUNT(*) FILTER (WHERE order_certain) AS order_certain_n,
        COUNT(*) FILTER (WHERE NOT order_certain) AS uncertain_tie_n
    FROM transitions
    GROUP BY from_activity, to_activity, pair
)
SELECT
    t.from_activity,
    t.to_activity,
    t.pair,
    t.occurrence_n,
    t.case_n,
    t.order_certain_n,
    t.uncertain_tie_n,
    (t.from_activity = t.to_activity) AS is_self_loop,
    -- Keep readable process-map threshold: non-self-loop, >=15k edges, >=10% case reach on both nodes.
    (
        t.from_activity <> t.to_activity
        AND t.occurrence_n >= 15000
        AND rf.eligible_case_reach >= et.total_eligible_cases * 0.10
        AND rt.eligible_case_reach >= et.total_eligible_cases * 0.10
    ) AS meets_map_threshold
FROM grouped_transitions t
CROSS JOIN eligible_total et
JOIN activity_reach rf ON rf.activity = t.from_activity
JOIN activity_reach rt ON rt.activity = t.to_activity
ORDER BY t.occurrence_n DESC, t.from_activity ASC, t.to_activity ASC;

CREATE TEMP VIEW v_variant_coverage_summary AS
SELECT
    scope,
    SUM(case_n) AS eligible_cases,
    COUNT(*) AS unique_variants,
    COUNT(*) FILTER (WHERE case_n = 1) AS singleton_variants,
    ROUND(COALESCE(MAX(share) FILTER (WHERE variant_rank = 1), 0), 4) AS top_1_share,
    ROUND(COALESCE(SUM(share) FILTER (WHERE variant_rank <= 5), 0), 4) AS top_5_share,
    ROUND(COALESCE(SUM(share) FILTER (WHERE variant_rank <= 10), 0), 4) AS top_10_share,
    MIN(variant_rank) FILTER (WHERE cumulative_share >= 0.80) AS variants_for_80pct
FROM v_variant_summary
GROUP BY scope
ORDER BY CASE WHEN scope = 'Overall' THEN 0 ELSE 1 END, eligible_cases DESC;

CREATE TEMP VIEW v_service_entry_summary AS
WITH ses_by_case AS (
    SELECT
        cm.case_id,
        cm.variant,
        cm.clearance_eligible,
        cm.clearance_days,
        BOOL_OR(e.activity = 'Record Service Entry Sheet') AS has_service_entry_sheet,
        COUNT(*) FILTER (WHERE e.activity = 'Record Service Entry Sheet') AS ses_event_n
    FROM case_metrics cm
    JOIN events e USING (case_id)
    WHERE cm.analysis_eligible = TRUE
      AND cm.item_category = '3-way, invoice after GR'
    GROUP BY cm.case_id, cm.variant, cm.clearance_eligible, cm.clearance_days
)
SELECT
    has_service_entry_sheet,
    COUNT(*) AS eligible_items,
    SUM(ses_event_n) AS service_entry_events,
    COUNT(DISTINCT variant) AS distinct_variants,
    COUNT(*) FILTER (WHERE clearance_eligible) AS clearance_eligible_items,
    ROUND(COUNT(*) FILTER (WHERE clearance_eligible)::NUMERIC / NULLIF(COUNT(*), 0), 4) AS clearance_coverage,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS median_clearance_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY clearance_days) FILTER (WHERE clearance_eligible))::NUMERIC, 2) AS p90_clearance_days
FROM ses_by_case
GROUP BY has_service_entry_sheet
ORDER BY has_service_entry_sheet DESC;

CREATE TEMP VIEW v_two_way_invoice_summary AS
WITH two_way_cases AS (
    SELECT
        cm.case_id,
        cm.created_at,
        BOOL_OR(e.activity = 'Vendor creates invoice') AS has_vendor_invoice,
        BOOL_OR(e.activity = 'Record Invoice Receipt') AS has_invoice_receipt,
        MIN(e.event_time) FILTER (WHERE e.activity = 'Vendor creates invoice') AS first_vendor_invoice_at
    FROM case_metrics cm
    JOIN events e USING (case_id)
    WHERE cm.analysis_eligible = TRUE
      AND cm.item_category = '2-way match'
    GROUP BY cm.case_id, cm.created_at
)
SELECT
    COUNT(*) AS eligible_two_way_items,
    COUNT(*) FILTER (WHERE has_vendor_invoice) AS with_vendor_invoice_items,
    COUNT(*) FILTER (WHERE has_invoice_receipt) AS with_invoice_receipt_items,
    COUNT(*) FILTER (WHERE first_vendor_invoice_at < created_at) AS vendor_invoice_before_po_items,
    COUNT(*) FILTER (WHERE first_vendor_invoice_at = created_at) AS vendor_invoice_at_po_items,
    COUNT(*) FILTER (WHERE first_vendor_invoice_at > created_at) AS vendor_invoice_after_po_items,
    ROUND(
        COUNT(*) FILTER (WHERE first_vendor_invoice_at < created_at)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE has_vendor_invoice), 0),
        4
    ) AS before_po_share
FROM two_way_cases;

\copy (SELECT * FROM v_activity_summary) TO 'results/tables/activity_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_category_summary) TO 'results/tables/category_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_variant_summary) TO '../private_data/prepared/variant_summary_full.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_variant_summary WHERE variant_rank <= 25) TO 'results/tables/variant_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_variant_coverage_summary) TO 'results/tables/variant_coverage_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_transition_summary) TO 'results/tables/transition_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_service_entry_summary) TO 'results/tables/service_entry_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_two_way_invoice_summary) TO 'results/tables/two_way_invoice_summary.csv' WITH (FORMAT csv, HEADER true)

-- Verification queries
SELECT
    item_category,
    raw_cases,
    ROUND(raw_share, 4) AS raw_share,
    eligible_cases,
    ROUND(eligible_share, 4) AS eligible_share,
    clearance_eligible_cases,
    receipt_eligible_cases
FROM v_category_summary;

SELECT * FROM v_variant_coverage_summary;

SELECT
    scope,
    variant_rank,
    case_n,
    tied_case_n,
    ROUND(share * 100, 2) AS share_pct,
    variant
FROM v_variant_summary
WHERE variant_rank <= 5
ORDER BY CASE WHEN scope = 'Overall' THEN 0 ELSE 1 END, scope ASC, variant_rank ASC;

SELECT
    from_activity,
    to_activity,
    occurrence_n,
    case_n,
    order_certain_n,
    uncertain_tie_n
FROM v_transition_summary
WHERE meets_map_threshold = TRUE
ORDER BY occurrence_n DESC, from_activity ASC, to_activity ASC;

SELECT * FROM v_service_entry_summary;

SELECT * FROM v_two_way_invoice_summary;
