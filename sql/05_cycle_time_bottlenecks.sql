-- Cycle-time performance, step bottleneck durations, and happy-path timing breakdowns.
CREATE TEMP VIEW v_performance_summary AS
WITH scoped_durations AS (
    SELECT 'case_span_days'::TEXT AS metric_type, 'Overall'::TEXT AS scope, case_span_days AS days, 1 AS sort_group
    FROM case_metrics
    WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 'case_span_days'::TEXT, item_category, case_span_days, 1
    FROM case_metrics
    WHERE analysis_eligible = TRUE
    UNION ALL
    SELECT 'clearance_days'::TEXT, 'Overall (Invoice-based)'::TEXT, clearance_days, 2
    FROM case_metrics
    WHERE clearance_eligible = TRUE
    UNION ALL
    SELECT 'clearance_days'::TEXT, item_category, clearance_days, 2
    FROM case_metrics
    WHERE clearance_eligible = TRUE
      AND item_category IN ('3-way, invoice before GR', '3-way, invoice after GR', '2-way match')
    UNION ALL
    SELECT 'receipt_days'::TEXT, 'Consignment'::TEXT, receipt_days, 3
    FROM case_metrics
    WHERE receipt_eligible = TRUE
      AND item_category = 'Consignment'
)
SELECT
    metric_type,
    scope,
    COUNT(*) AS eligible_n,
    ROUND(AVG(days)::NUMERIC, 2) AS mean_days,
    ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days)::NUMERIC, 2) AS median_days,
    ROUND(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY days)::NUMERIC, 2) AS p90_days
FROM scoped_durations
GROUP BY sort_group, metric_type, scope
ORDER BY sort_group ASC,
    CASE WHEN scope LIKE 'Overall%' THEN 0 ELSE 1 END,
    eligible_n DESC,
    scope ASC;

CREATE TEMP VIEW v_bottleneck_summary AS
WITH scoped_transitions AS (
    SELECT 'Overall'::TEXT AS scope, case_id, from_activity, to_activity, pair, order_certain, elapsed_days
    FROM transitions
    UNION ALL
    SELECT item_category AS scope, case_id, from_activity, to_activity, pair, order_certain, elapsed_days
    FROM transitions
)
SELECT
    scope,
    from_activity,
    to_activity,
    pair,
    COUNT(*) AS total_occurrences,
    COUNT(*) FILTER (WHERE order_certain) AS order_certain_occurrences,
    COUNT(*) FILTER (WHERE NOT order_certain) AS tie_excluded_occurrences,
    COUNT(DISTINCT case_id) AS total_cases,
    COUNT(DISTINCT case_id) FILTER (WHERE order_certain) AS order_certain_cases,
    -- Exclude tied endpoints when aggregating step durations because step order is uncertain.
    ROUND(AVG(elapsed_days) FILTER (WHERE order_certain)::NUMERIC, 2) AS mean_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY elapsed_days) FILTER (WHERE order_certain))::NUMERIC, 2) AS median_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY elapsed_days) FILTER (WHERE order_certain))::NUMERIC, 2) AS p90_days
FROM scoped_transitions
GROUP BY scope, from_activity, to_activity, pair
ORDER BY
    CASE WHEN scope = 'Overall' THEN 0 ELSE 1 END,
    scope ASC,
    order_certain_occurrences DESC,
    median_days DESC NULLS LAST;

CREATE TEMP VIEW v_happy_path_steps AS
WITH scoped_cases AS (
    SELECT 'Overall'::TEXT AS scope, case_id, variant, has_tie, case_span_days
    FROM case_metrics
    WHERE workflow_eligible = TRUE
    UNION ALL
    SELECT item_category AS scope, case_id, variant, has_tie, case_span_days
    FROM case_metrics
    WHERE workflow_eligible = TRUE
      AND item_category IN ('3-way, invoice before GR', '3-way, invoice after GR')
),
variant_counts AS (
    SELECT
        scope,
        variant,
        COUNT(*) AS total_variant_cases,
        COUNT(*) FILTER (WHERE has_tie) AS tied_variant_cases,
        COUNT(*) FILTER (WHERE NOT has_tie) AS untied_variant_cases,
        ROW_NUMBER() OVER (PARTITION BY scope ORDER BY COUNT(*) DESC, variant ASC) AS rn
    FROM scoped_cases
    GROUP BY scope, variant
),
top_variants AS (
    SELECT scope, variant, total_variant_cases, tied_variant_cases, untied_variant_cases
    FROM variant_counts
    WHERE rn = 1
),
untied_top_cases AS (
    SELECT
        tv.scope,
        tv.variant,
        tv.total_variant_cases,
        tv.tied_variant_cases,
        tv.untied_variant_cases,
        sc.case_id,
        sc.case_span_days
    FROM top_variants tv
    JOIN scoped_cases sc
      ON sc.scope = tv.scope
     AND sc.variant = tv.variant
    WHERE sc.has_tie = FALSE
),
untied_span_summary AS (
    SELECT
        scope,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY case_span_days)::NUMERIC, 2) AS untied_total_case_span_median
    FROM untied_top_cases
    GROUP BY scope
)
SELECT
    u.scope,
    u.variant,
    u.total_variant_cases,
    u.tied_variant_cases,
    u.untied_variant_cases,
    t.step_no,
    t.from_activity,
    t.to_activity,
    t.pair,
    COUNT(*) AS untied_case_n,
    ROUND(AVG(t.elapsed_days)::NUMERIC, 2) AS mean_days,
    ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY t.elapsed_days)::NUMERIC, 2) AS median_days,
    ROUND(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY t.elapsed_days)::NUMERIC, 2) AS p90_days,
    s.untied_total_case_span_median
FROM untied_top_cases u
JOIN transitions t USING (case_id)
JOIN untied_span_summary s USING (scope)
GROUP BY
    u.scope, u.variant, u.total_variant_cases, u.tied_variant_cases,
    u.untied_variant_cases, t.step_no, t.from_activity, t.to_activity,
    t.pair, s.untied_total_case_span_median
ORDER BY
    CASE u.scope
        WHEN 'Overall' THEN 0
        WHEN '3-way, invoice before GR' THEN 1
        ELSE 2
    END,
    t.step_no ASC;

\copy (SELECT * FROM v_performance_summary) TO 'results/tables/performance_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_bottleneck_summary) TO 'results/tables/bottleneck_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM v_happy_path_steps) TO 'results/tables/happy_path_steps.csv' WITH (FORMAT csv, HEADER true)

-- Verification queries
SELECT * FROM v_performance_summary;

SELECT
    pair,
    total_occurrences,
    order_certain_occurrences,
    tie_excluded_occurrences,
    order_certain_cases,
    mean_days,
    median_days,
    p90_days
FROM v_bottleneck_summary
WHERE scope = 'Overall'
  AND order_certain_occurrences >= 10000
ORDER BY median_days DESC
LIMIT 15;

SELECT * FROM v_happy_path_steps;

SELECT
    scope,
    MAX(untied_variant_cases) AS untied_variant_cases,
    SUM(median_days) AS sum_of_step_medians,
    MAX(untied_total_case_span_median) AS untied_total_case_span_median,
    SUM(median_days) - MAX(untied_total_case_span_median) AS diff_days
FROM v_happy_path_steps
GROUP BY scope
ORDER BY CASE scope WHEN 'Overall' THEN 0 WHEN '3-way, invoice before GR' THEN 1 ELSE 2 END;

SELECT
    COUNT(*) AS clearance_eligible_n,
    COUNT(*) FILTER (WHERE clearance_days > 90) AS gt_90_days_n,
    COUNT(*) FILTER (WHERE clearance_days > 180) AS gt_180_days_n,
    COUNT(*) FILTER (WHERE clearance_days > 365) AS gt_365_days_n,
    ROUND(MAX(clearance_days)::NUMERIC, 2) AS max_clearance_days
FROM case_metrics
WHERE clearance_eligible = TRUE;
