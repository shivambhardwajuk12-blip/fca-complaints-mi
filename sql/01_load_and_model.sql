-- =====================================================================
-- FCA complaints MI | 01  Load + star-schema model
-- Engine: DuckDB (PostgreSQL-style SQL). Run from the project folder:
--   duckdb fca.duckdb -c ".read sql/01_load_and_model.sql"
-- Input: data/fca_complaints_long.csv  (built by scripts/extract_fca.ps1)
-- =====================================================================

-- 1. Raw long table: one row per release x metric x firm x product
CREATE OR REPLACE TABLE stg_complaints AS
SELECT
    release,
    metric,
    -- normalise firm names: FCA changes case/spacing between releases
    regexp_replace(upper(trim(firm)), '\s+', ' ', 'g')        AS firm_key,
    trim(firm)                                                 AS firm_name_raw,
    nullif(upper(trim(firm_group)), '')                        AS firm_group,
    lower(trim(joint_report)) IN ('yes', 'y')                  AS is_joint_report,
    reporting_period,
    product,
    value::DOUBLE                                              AS value
FROM read_csv('data/fca_complaints_long.csv', header = true, all_varchar = true);

-- 2. Release dimension (half-year, with a sortable start date)
CREATE OR REPLACE TABLE dim_release AS
WITH r AS (
    SELECT DISTINCT
        release,
        make_date(split_part(release, ' ', 1)::INT,
                  CASE WHEN split_part(release, ' ', 2) = 'H1' THEN 1 ELSE 7 END, 1) AS release_start,
        split_part(release, ' ', 1)::INT AS release_year,
        split_part(release, ' ', 2)      AS half
    FROM stg_complaints
)
-- release_index (1..n) lets DAX step back one half (-1) or one year (-2) simply
SELECT *, row_number() OVER (ORDER BY release_start) AS release_index FROM r;

-- 3. Firm dimension: latest display name + group per firm key
CREATE OR REPLACE TABLE dim_firm AS
WITH ranked AS (
    SELECT s.firm_key, s.firm_name_raw, s.firm_group, r.release_start,
           row_number() OVER (PARTITION BY s.firm_key ORDER BY r.release_start DESC) AS rn
    FROM stg_complaints s JOIN dim_release r USING (release)
)
SELECT firm_key,
       firm_name_raw                         AS firm_name,
       coalesce(firm_group, 'NO GROUP')      AS firm_group
FROM ranked WHERE rn = 1;

-- 4. Product dimension
CREATE OR REPLACE TABLE dim_product AS
SELECT * FROM (VALUES
    ('Banking and credit cards',     'Banking & credit cards', 1),
    ('Decumulation & pensions',      'Pensions & decumulation', 2),
    ('Home finance',                 'Home finance (mortgages)', 3),
    ('Insurance & pure protection',  'Insurance & protection', 4),
    ('Investments',                  'Investments', 5)
) t(product, product_label, sort_order);

-- 5. Fact table: one row per release x firm x product, metrics pivoted to columns.
--    Percentages are stored as fractions (0-1). Counts are derived from closed x %.
--    A firm can appear twice in a release (joint reports / restated rows), so we
--    aggregate: SUM for volumes, closed-weighted average for percentages.
CREATE OR REPLACE TABLE fact_complaints AS
WITH wide AS (
    SELECT release, firm_key, product,
           sum(value) FILTER (WHERE metric = 'opened')         AS opened,
           sum(value) FILTER (WHERE metric = 'closed')         AS closed,
           -- percentages above 100% are publication errors (see 02_quality_checks) -> excluded
           avg(value) FILTER (WHERE metric = 'pct_within_3d' AND value <= 1) AS pct_within_3d,
           avg(value) FILTER (WHERE metric = 'pct_3d_to_8w'  AND value <= 1) AS pct_3d_to_8w,
           avg(value) FILTER (WHERE metric = 'pct_upheld'    AND value <= 1) AS pct_upheld,
           bool_or(is_joint_report)                             AS is_joint_report
    FROM stg_complaints
    GROUP BY ALL
)
SELECT
    w.*,
    least(coalesce(pct_within_3d, 0) + coalesce(pct_3d_to_8w, 0), 1)       AS pct_within_8w,
    round(closed * pct_upheld)                                              AS upheld_est,
    round(closed * least(coalesce(pct_within_3d,0) + coalesce(pct_3d_to_8w,0), 1)) AS closed_within_8w_est
FROM wide w;

SELECT 'stg_complaints' AS tbl, count(*) AS n FROM stg_complaints
UNION ALL SELECT 'dim_release', count(*) FROM dim_release
UNION ALL SELECT 'dim_firm', count(*) FROM dim_firm
UNION ALL SELECT 'fact_complaints', count(*) FROM fact_complaints;
