# FCA Complaints MI Dashboard (SQL + Power BI)

**Business question:** Which UK banks and insurers are getting worse on complaint volumes, uphold rates and closing complaints within 8 weeks, and in which products? The framing is the FCA's **Consumer Duty** rules: persistent high uphold rates are evidence that customers are not getting good outcomes.

![Dashboard preview](powerbi/screenshots/executive-summary.png)

> 🔗 **Live dashboard:** _link added once published_ &nbsp;|&nbsp; Built with **SQL (DuckDB)** and **Power BI** (star schema, DAX)

## Key findings (15 half-year releases, 2019 H1 to 2026 H1)

1. **Complaint volumes fell by 70% from the PPI peak and then flattened.** Opened complaints were 5.9m in 2019 H2, the half-year of the PPI claims deadline. They have stayed between 1.65m and 1.78m every half-year since 2021 H2.
2. **Firms still uphold more than half of complaints.** The market uphold rate rose from 53% (2019 H2) to a peak of **62% in 2022 H1**. It has eased only to **55% in 2026 H1**.
3. **Investments is the fastest-growing product.** Opened complaints rose **34% half-on-half** to 53.6k in 2026 H1. Every other product moved by less than 10%.
4. **Some firms were problems for all 7½ years.** Six firm and product pairs, including British Gas Services (insurance, about 97% upheld) and Scottish Widows (investments, about 85%), sat in their product's **worst uphold-rate quartile in all 15 releases**.
5. **Big banks are behind the latest increases.** Lloyds Bank (+37k, +46%) and Nationwide (+35k, +53%) had the largest year-on-year rises in opened complaints in 2026 H1.

## What this project demonstrates

| Skill | Where |
|---|---|
| Extracting messy, changing source files | [`scripts/extract_fca.ps1`](scripts/extract_fca.ps1): 15 workbooks whose sheet names, header rows and column sets change between releases, flattened into one long table |
| Data modelling | [`sql/01_load_and_model.sql`](sql/01_load_and_model.sql): star schema (`fact_complaints`, `dim_release`, `dim_firm`, `dim_product`), name normalisation, pivoting with `FILTER` |
| Data quality | [`sql/02_quality_checks.sql`](sql/02_quality_checks.sql): 6 automated checks (percentages above 100%, duplicate reporters, firms renamed across releases) |
| Advanced SQL | [`sql/03_analysis.sql`](sql/03_analysis.sql): CTEs, `LAG`, `RANK`, `NTILE`, `MEDIAN() OVER`, same-half-last-year comparisons |
| Power BI | [`powerbi/`](powerbi/): Power BI Project (.pbip) with relationships and 12 DAX measures (time comparison using an index column, weighted rates) |

## Data quality notes
| Check | Rows | Handling |
|---|---|---|
| Percentages above 100% (publication errors) | 2 | Excluded from rate calculations |
| % within 3 days + % 3 days to 8 weeks > 100% | 6 | Capped at 100% |
| Firm reported twice in one release | 11 | Volumes summed, rates averaged |
| Same firm, different name spelling across releases | 6 | Matched on a normalised key |

Uphold and 8-week counts are **estimates** (closed × published %), because the FCA publishes percentages rather than counts.

## How to reproduce
```powershell
# 1. Raw data: FCA firm-level complaints workbooks (already in data/raw)
# 2. Flatten them (needs Excel installed)
.\scripts\extract_fca.ps1
# 3. Build the model, checks, analysis and Power BI extracts
foreach ($f in Get-ChildItem sql\*.sql | Sort-Object Name) { duckdb fca.duckdb -c ".read sql/$($f.Name)" }
# 4. Open powerbi\FCA Complaints MI.pbip in Power BI Desktop and click Refresh
```

**Source:** [FCA complaints data](https://www.fca.org.uk/data/complaints-data), Open Government Licence v3.0. Covers firms reporting 500+ complaints in a half-year (or 1,000+ a year).
