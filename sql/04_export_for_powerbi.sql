-- =====================================================================
-- FCA complaints MI | 04  Export model tables for Power BI
-- Power BI loads these CSVs (see powerbi/ folder) - no database driver needed.
-- =====================================================================
COPY (SELECT f.*, r.release_start FROM fact_complaints f JOIN dim_release r USING (release))
    TO 'data/processed/fact_complaints.csv' (HEADER, DELIMITER ',');
COPY dim_release  TO 'data/processed/dim_release.csv'  (HEADER, DELIMITER ',');
COPY dim_firm     TO 'data/processed/dim_firm.csv'     (HEADER, DELIMITER ',');
COPY dim_product  TO 'data/processed/dim_product.csv'  (HEADER, DELIMITER ',');
COPY (SELECT * FROM v_market_trend)          TO 'data/processed/market_trend.csv'          (HEADER, DELIMITER ',');
COPY (SELECT * FROM v_latest_firm_ranking)   TO 'data/processed/latest_firm_ranking.csv'   (HEADER, DELIMITER ',');
COPY (SELECT * FROM v_firm_yoy_movers)       TO 'data/processed/firm_yoy_movers.csv'       (HEADER, DELIMITER ',');
COPY (SELECT * FROM v_persistent_outliers)   TO 'data/processed/persistent_outliers.csv'   (HEADER, DELIMITER ',');
COPY dq_results   TO 'data/processed/dq_results.csv'   (HEADER, DELIMITER ',');
