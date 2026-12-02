# Finishing the Power BI report (about 2–3 hours)

The data model, relationships and DAX measures are already built. You only add the visuals.

## 0. Open and refresh
1. Double-click **`FCA Complaints MI.pbip`** to open it in Power BI Desktop.
2. If you moved the folder, go to **Home → Transform data → Edit parameters** and set `DataFolder` to the new `...\data\processed\` path (keep the trailing `\`).
3. Click **Refresh**. You should see 6 tables in the Data pane.
4. In **Model view**, check that `fact_complaints` is linked to `dim_release`, `dim_firm` and `dim_product`.
5. Click `dim_product[product_label]` → **Column tools → Sort by column → `sort_order`**. Do the same for `dim_release[release]`, sorted by `release_index`.

## Page 1 – Executive summary
- **4 cards:** `Opened`, `Uphold rate`, `Closed within 8 weeks %`, `Firms reporting`
- **Slicer:** `dim_release[release]` (single select, defaulting to 2026 H1)
- **Line chart:** X = `dim_release[release]`, Y = `Opened`. Add a text box saying "PPI deadline Aug 2019".
- **Clustered bar:** Y = `dim_product[product_label]`, X = `Uphold rate`
- **Text box** with the headline finding: *"Complaints are down 70% from the PPI peak, but firms still uphold 55% of them."*

## Page 2 – Product trends
- **Small-multiples line chart:** X = `dim_release[release]`, Y = `Uphold rate`, Small multiples = `dim_product[product_label]`
- **Matrix:** rows = `dim_product[product_label]`, columns = `dim_release[release_year]`, values = `Opened`
- **Card:** `Opened change vs last year %`

## Page 3 – Firm league table
- **Slicers:** `dim_release[release]` and `dim_product[product_label]`
- **Table:** `dim_firm[firm_name]`, `dim_firm[firm_group]`, `Opened`, `Closed`, `Uphold rate`, `Uphold rate change (pts)`, `Closed within 8 weeks %`
- **Conditional formatting** on `Uphold rate`: background colour scale from white to red
- Add a filter of `Closed` ≥ 500 so tiny firms don't top the table

## Page 4 – Persistent outliers
- **Table** from `persistent_outliers`: firm, product, releases in worst quartile, average uphold rate
- **Bar chart:** `firm_name` by `releases_in_worst_quartile`

## Page 5 – Data quality
- **Table** of `dq_results`, plus a text box explaining each fix (copy it from the README)

## Finish
- **View → Themes**: pick one dark-blue theme and use it everywhere
- **File → Save as → .pbix** (to upload to NovyPro or share)
- Screenshot each page into `powerbi/screenshots/` (`executive-summary.png` is used in the README)
