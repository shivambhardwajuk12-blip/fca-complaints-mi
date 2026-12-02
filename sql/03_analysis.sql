-- =====================================================================
-- FCA complaints MI | 03  Analysis views (CTEs + window functions)
-- =====================================================================

-- A. Market trend by product: volumes, closed-weighted uphold and 8-week rates,
--    and half-on-half change using LAG().
CREATE OR REPLACE VIEW v_market_trend AS
WITH t AS (
    SELECT r.release, r.release_start, f.product,
           sum(f.opened)                                         AS opened,
           sum(f.closed)                                         AS closed,
           sum(f.upheld_est) / nullif(sum(f.closed) FILTER (WHERE f.pct_upheld IS NOT NULL), 0) AS uphold_rate,
           sum(f.closed_within_8w_est) / nullif(sum(f.closed) FILTER (WHERE f.pct_within_3d IS NOT NULL OR f.pct_3d_to_8w IS NOT NULL), 0) AS within_8w_rate,
           count(DISTINCT f.firm_key)                            AS firms_reporting
    FROM fact_complaints f JOIN dim_release r USING (release)
    GROUP BY ALL
)
SELECT *,
       opened / lag(opened) OVER w - 1                 AS opened_hoh_change,
       uphold_rate - lag(uphold_rate) OVER w           AS uphold_rate_hoh_pts
FROM t
WINDOW w AS (PARTITION BY product ORDER BY release_start);

-- B. Firm league table for the latest release: rank within product on uphold
--    rate (firms with >= 500 closed complaints so rates are meaningful).
CREATE OR REPLACE VIEW v_latest_firm_ranking AS
WITH latest AS (SELECT max(release_start) d FROM dim_release),
cur AS (
    SELECT f.*, d.firm_name, d.firm_group
    FROM fact_complaints f
    JOIN dim_release r USING (release)
    JOIN dim_firm d USING (firm_key)
    WHERE r.release_start = (SELECT d FROM latest) AND f.closed >= 500 AND f.pct_upheld IS NOT NULL
)
SELECT product, firm_name, firm_group, opened, closed, pct_upheld, pct_within_8w,
       rank() OVER (PARTITION BY product ORDER BY pct_upheld DESC)     AS uphold_rank_worst_first,
       count(*) OVER (PARTITION BY product)                             AS peers_in_product,
       pct_upheld - median(pct_upheld) OVER (PARTITION BY product)      AS uphold_vs_peer_median_pts
FROM cur;

-- C. Biggest movers: firms whose opened complaints rose most vs the same half a
--    year earlier (H1 vs H1, H2 vs H2) to strip out seasonality.
CREATE OR REPLACE VIEW v_firm_yoy_movers AS
WITH fp AS (
    SELECT r.release, r.release_start, f.firm_key, sum(f.opened) AS opened
    FROM fact_complaints f JOIN dim_release r USING (release)
    GROUP BY ALL
), yoy AS (
    SELECT *, lag(opened) OVER (PARTITION BY firm_key ORDER BY release_start) AS prev_any,
           lag(opened, 1) OVER (PARTITION BY firm_key, month(release_start) ORDER BY release_start) AS opened_year_ago
    FROM fp
)
SELECT y.release, d.firm_name, d.firm_group, y.opened_year_ago, y.opened,
       y.opened - y.opened_year_ago                         AS change_abs,
       y.opened / nullif(y.opened_year_ago, 0) - 1          AS change_pct
FROM yoy y JOIN dim_firm d USING (firm_key)
WHERE y.release_start = (SELECT max(release_start) FROM dim_release)
  AND y.opened_year_ago >= 1000;

-- D. Persistent outliers: firms in the worst uphold-rate quartile of their
--    product in at least 6 of the releases they reported in.
CREATE OR REPLACE VIEW v_persistent_outliers AS
WITH q AS (
    SELECT release, product, firm_key, pct_upheld,
           ntile(4) OVER (PARTITION BY release, product ORDER BY pct_upheld) AS quartile
    FROM fact_complaints WHERE closed >= 500 AND pct_upheld IS NOT NULL
)
SELECT d.firm_name, q.product,
       count(*)                                    AS releases_reported,
       count(*) FILTER (WHERE quartile = 4)        AS releases_in_worst_quartile,
       avg(pct_upheld)                             AS avg_uphold_rate
FROM q JOIN dim_firm d USING (firm_key)
GROUP BY ALL
HAVING count(*) FILTER (WHERE quartile = 4) >= 6
ORDER BY releases_in_worst_quartile DESC, avg_uphold_rate DESC;
