-- =====================================================================
-- FCA complaints MI | 02  Data quality checks
-- Each check returns the number of offending rows; 0 = pass.
-- =====================================================================
CREATE OR REPLACE TABLE dq_results AS
SELECT 'Percentages outside 0-100%' AS check_name,
       count(*) AS failures
FROM stg_complaints
WHERE metric LIKE 'pct_%' AND (value < 0 OR value > 1)

UNION ALL
SELECT 'Negative complaint volumes', count(*)
FROM stg_complaints WHERE metric IN ('opened','closed') AND value < 0

UNION ALL
SELECT '% within 3 days + % 3d-8w above 100% (rounding tolerance 1pt)', count(*)
FROM fact_complaints WHERE pct_within_3d + pct_3d_to_8w > 1.01

UNION ALL
SELECT 'Uphold rate reported but no closed volume', count(*)
FROM fact_complaints WHERE pct_upheld IS NOT NULL AND closed IS NULL

UNION ALL
SELECT 'Firm reported in a release more than once (merged in fact table)', count(*)
FROM (SELECT release, firm_key, product, metric, count(*) c
      FROM stg_complaints GROUP BY ALL HAVING count(*) > 1)

UNION ALL
SELECT 'Firm keys whose display name differs across releases (case/spacing)', count(*)
FROM (SELECT firm_key FROM stg_complaints GROUP BY 1 HAVING count(DISTINCT firm_name_raw) > 1);

SELECT * FROM dq_results;
