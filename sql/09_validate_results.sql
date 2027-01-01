-- Repeatable verification checks for derived tables and Power BI reporting views.
DROP TABLE IF EXISTS pg_temp.validation_checks;

CREATE TEMP TABLE validation_checks AS
WITH counts AS (
    SELECT
        (SELECT COUNT(*) FROM raw_items) AS raw_items_n,
        (SELECT COUNT(*) FROM raw_events) AS raw_events_n,
        (SELECT COUNT(*) FROM cases) AS cases_n,
        (SELECT COUNT(*) FROM events) AS events_n,
        (
            SELECT COUNT(*)
            FROM events e
            JOIN case_metrics cm USING (case_id)
            WHERE cm.analysis_eligible = TRUE
        ) AS eligible_events_n,
        (
            SELECT COALESCE(SUM(cat_n), 0)
            FROM (
                SELECT COUNT(*) AS cat_n
                FROM case_metrics
                WHERE analysis_eligible = TRUE
                  AND item_category IN ('3-way, invoice before GR', '3-way, invoice after GR', 'Consignment', '2-way match')
                GROUP BY item_category
            ) cat_counts
        ) AS eligible_cat_sum_n,
        (SELECT COUNT(*) FROM bi_items) AS bi_items_n,
        (SELECT COUNT(*) FROM bi_events) AS bi_events_n,
        (SELECT COUNT(*) FROM bi_transitions) AS bi_transitions_n,
        (SELECT COUNT(*) FROM bi_ref_variant_coverage) AS bi_ref_var_n,
        (SELECT COUNT(*) FROM bi_ref_within_area_gap) AS bi_ref_gap_n,
        (
            SELECT COUNT(*)
            FROM bi_ref_within_area_gap
            WHERE (with_block_n + without_block_n) <> total_dom_clearance_n
        ) AS within_area_mismatch_n
),
cm_stats AS (
    SELECT
        COUNT(*) AS cm_total_n,
        COUNT(*) FILTER (WHERE analysis_eligible IS TRUE AND exclusion_reason = 'Eligible')
            + COUNT(*) FILTER (WHERE analysis_eligible IS FALSE AND exclusion_reason <> 'Eligible') AS partition_valid_n,
        COUNT(*) FILTER (WHERE analysis_eligible = TRUE) AS eligible_n,
        SUM(case_span_days * 86400.0) FILTER (WHERE analysis_eligible = TRUE) AS span_seconds_sum,
        COUNT(*) FILTER (WHERE clearance_eligible = TRUE AND (clearance_days IS NULL OR clearance_days < 0)) AS clearance_invalid_n,
        COUNT(*) FILTER (WHERE COALESCE(clearance_eligible, FALSE) = FALSE AND clearance_days IS NOT NULL) AS non_clearance_non_null_n,
        COUNT(*) FILTER (WHERE receipt_eligible = TRUE AND (receipt_days IS NULL OR receipt_days < 0)) AS receipt_invalid_n,
        COUNT(*) FILTER (WHERE COALESCE(receipt_eligible, FALSE) = FALSE AND receipt_days IS NOT NULL) AS non_receipt_non_null_n,
        COUNT(*) FILTER (
            WHERE (has_window_quantity_change IS TRUE AND has_quantity_change IS NOT TRUE)
               OR (has_window_price_change IS TRUE AND has_price_change IS NOT TRUE)
               OR (has_window_po_deletion IS TRUE AND has_po_deletion IS NOT TRUE)
               OR (has_window_gr_reversal IS TRUE AND has_gr_reversal IS NOT TRUE)
               OR (has_window_invoice_reversal IS TRUE AND has_invoice_reversal IS NOT TRUE)
               OR (has_window_payment_block_removal IS TRUE AND has_payment_block_removal IS NOT TRUE)
               OR (has_window_po_modification IS TRUE AND has_po_modification IS NOT TRUE)
        ) AS window_implies_bad_n,
        COUNT(*) FILTER (
            WHERE COALESCE(clearance_eligible, FALSE) = FALSE
              AND (
                  has_window_quantity_change IS TRUE OR has_window_price_change IS TRUE
                  OR has_window_po_deletion IS TRUE OR has_window_gr_reversal IS TRUE
                  OR has_window_invoice_reversal IS TRUE OR has_window_payment_block_removal IS TRUE
                  OR has_window_po_modification IS TRUE
              )
        ) AS non_clearance_window_bad_n,
        COUNT(*) FILTER (
            WHERE has_window_po_modification IS DISTINCT FROM (
                COALESCE(has_window_quantity_change, FALSE) OR COALESCE(has_window_price_change, FALSE)
            )
        ) AS window_po_mod_mismatch_n
    FROM case_metrics
),
tr_stats AS (
    SELECT
        COUNT(*) AS transitions_n,
        COUNT(*) FILTER (WHERE elapsed_seconds IS NULL OR elapsed_seconds < 0 OR elapsed_days < 0) AS negative_or_null_dur_n,
        COUNT(*) FILTER (WHERE COALESCE(order_certain, FALSE) = FALSE AND elapsed_days IS NOT NULL) AS uncertain_non_null_days_n,
        COUNT(*) FILTER (WHERE order_certain = TRUE AND (elapsed_days IS NULL OR elapsed_days < 0 OR elapsed_days = 'NaN'::NUMERIC)) AS order_certain_invalid_days_n,
        SUM(elapsed_seconds) AS elapsed_seconds_sum
    FROM transitions
),
tm_stats AS (
    SELECT
        COUNT(*) FILTER (
            WHERE (cm.analysis_eligible = TRUE AND (cm.event_count - 1) <> COALESCE(t.trans_n, 0))
               OR (COALESCE(cm.analysis_eligible, FALSE) = FALSE AND COALESCE(t.trans_n, 0) > 0)
        ) AS mismatched_transitions_n
    FROM case_metrics cm
    LEFT JOIN (
        SELECT case_id, COUNT(*) AS trans_n
        FROM transitions
        GROUP BY case_id
    ) t USING (case_id)
),
metrics AS (
    SELECT c.*, cm.*, tr.*, tm.*
    FROM counts c
    CROSS JOIN cm_stats cm
    CROSS JOIN tr_stats tr
    CROSS JOIN tm_stats tm
),
raw_checks AS (
    SELECT 'typed_items_eq_raw_items'::TEXT AS check_name, cases_n::NUMERIC AS observed_num, raw_items_n::NUMERIC AS expected_num, NULL::NUMERIC AS tolerance FROM metrics
    UNION ALL SELECT 'typed_events_eq_raw_events', events_n, raw_events_n, NULL FROM metrics
    UNION ALL SELECT 'case_metrics_eq_typed_items', cm_total_n, cases_n, NULL FROM metrics
    UNION ALL SELECT 'eligible_plus_excluded_eq_case_metrics', partition_valid_n, cm_total_n, NULL FROM metrics
    UNION ALL SELECT 'eligible_reconciles_across_categories', eligible_cat_sum_n, eligible_n, NULL FROM metrics
    UNION ALL SELECT 'transitions_eq_eligible_events_minus_cases', transitions_n, eligible_events_n - eligible_n, NULL FROM metrics
    UNION ALL SELECT 'mismatched_transition_count_per_item', mismatched_transitions_n, 0, NULL FROM metrics
    UNION ALL SELECT 'negative_or_null_transition_durations', negative_or_null_dur_n, 0, NULL FROM metrics
    UNION ALL SELECT 'uncertain_transitions_non_null_days', uncertain_non_null_days_n, 0, NULL FROM metrics
    UNION ALL SELECT 'order_certain_transitions_invalid_days', order_certain_invalid_days_n, 0, NULL FROM metrics
    UNION ALL SELECT 'transition_vs_case_span_seconds_abs_diff', ABS(elapsed_seconds_sum - span_seconds_sum), 0, 0.001 FROM metrics
    UNION ALL SELECT 'clearance_eligible_invalid_days', clearance_invalid_n, 0, NULL FROM metrics
    UNION ALL SELECT 'non_clearance_eligible_non_null_days', non_clearance_non_null_n, 0, NULL FROM metrics
    UNION ALL SELECT 'receipt_eligible_invalid_days', receipt_invalid_n, 0, NULL FROM metrics
    UNION ALL SELECT 'non_receipt_eligible_non_null_days', non_receipt_non_null_n, 0, NULL FROM metrics
    UNION ALL SELECT 'window_flags_imply_full_history_flags', window_implies_bad_n, 0, NULL FROM metrics
    UNION ALL SELECT 'non_clearance_eligible_true_window_flags', non_clearance_window_bad_n, 0, NULL FROM metrics
    UNION ALL SELECT 'window_po_modification_flag_mismatch', window_po_mod_mismatch_n, 0, NULL FROM metrics
    UNION ALL SELECT 'bi_items_eq_case_metrics', bi_items_n, cm_total_n, NULL FROM metrics
    UNION ALL SELECT 'bi_events_eq_events', bi_events_n, events_n, NULL FROM metrics
    UNION ALL SELECT 'bi_transitions_eq_transitions', bi_transitions_n, transitions_n, NULL FROM metrics
    UNION ALL SELECT 'all_five_reporting_views_accessible',
        (CASE WHEN bi_items_n > 0 THEN 1 ELSE 0 END)
        + (CASE WHEN bi_events_n > 0 THEN 1 ELSE 0 END)
        + (CASE WHEN bi_transitions_n > 0 THEN 1 ELSE 0 END)
        + (CASE WHEN bi_ref_var_n > 0 THEN 1 ELSE 0 END)
        + (CASE WHEN bi_ref_gap_n > 0 THEN 1 ELSE 0 END),
        5, NULL FROM metrics
    UNION ALL SELECT 'within_area_affected_plus_unaffected_mismatch', within_area_mismatch_n, 0, NULL FROM metrics
)
SELECT
    check_name,
    COALESCE(
        CASE WHEN tolerance IS NOT NULL THEN ROUND(observed_num, 9)::TEXT ELSE observed_num::TEXT END,
        'NULL'
    ) AS observed_value,
    COALESCE(
        CASE WHEN tolerance IS NOT NULL THEN '<= ' || tolerance::TEXT ELSE expected_num::TEXT END,
        'NULL'
    ) AS expected_value,
    CASE
        WHEN observed_num IS NULL OR expected_num IS NULL THEN 'FAIL'
        WHEN tolerance IS NOT NULL AND ABS(observed_num - expected_num) <= tolerance THEN 'PASS'
        WHEN tolerance IS NULL AND observed_num = expected_num THEN 'PASS'
        ELSE 'FAIL'
    END AS status
FROM raw_checks;

SELECT check_name, observed_value, expected_value, status
FROM pg_temp.validation_checks;

DO $$
DECLARE
    v_fail_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_fail_count
    FROM pg_temp.validation_checks
    WHERE status <> 'PASS';

    IF v_fail_count > 0 THEN
        RAISE EXCEPTION 'Final validation failed: % critical check(s) did not pass.', v_fail_count;
    END IF;
END $$;
