# Generates a Power BI Project (.pbip) for a portfolio project: a semantic model
# (model.bim) with Power Query CSV loads, relationships, DAX measures and what-if
# parameters, plus a starter report with named, empty pages. Open the .pbip in
# Power BI Desktop, set the DataFolder parameter if you moved the folder, Refresh,
# then build the visuals described in the project's powerbi/BUILD_GUIDE.md.
param([Parameter(Mandatory)][ValidateSet('fca','credit')][string]$Project)

$root = Split-Path $PSScriptRoot -Parent
# When run from inside a project repo (<project>\scripts), work on that project only
$inRepo = Test-Path (Join-Path $root 'sql')
function Get-ProjDir([string]$name) { if ($inRepo) { $root } else { Join-Path $root $name } }
$duck = (Get-Command duckdb -ErrorAction SilentlyContinue).Source
if (-not $duck) { $duck ="$env:LOCALAPPDATA\Microsoft\WinGet\Packages\DuckDB.cli_Microsoft.Winget.Source_8wekyb3d8bbwe\duckdb.exe" }

function Get-CsvSchema([string]$csv) {
  $p = $csv.Replace('\','/')
  & $duck -no-agent -csv -noheader -c "SELECT column_name, column_type FROM (DESCRIBE SELECT * FROM read_csv('$p'))" |
    ForEach-Object { $a = $_ -split ','; [pscustomobject]@{ Name = $a[0]; Type = $a[1] } }
}
$typeMap = @{ VARCHAR = @('string','type text'); BIGINT = @('int64','Int64.Type'); INTEGER = @('int64','Int64.Type')
              DOUBLE = @('double','type number'); DATE = @('dateTime','type date'); BOOLEAN = @('boolean','type logical') }

function New-CsvTable([string]$folder, [string]$name, [hashtable]$formats = @{}, [string[]]$hidden = @()) {
  $schema = Get-CsvSchema (Join-Path $folder "$name.csv")
  $cols = foreach ($c in $schema) {
    $t = $typeMap[$c.Type]; if (-not $t) { $t = $typeMap.VARCHAR }
    $col = [ordered]@{ name = $c.Name; dataType = $t[0]; sourceColumn = $c.Name; summarizeBy = 'none' }
    if ($formats.ContainsKey($c.Name)) { $col.formatString = $formats[$c.Name] }
    if ($hidden -contains $c.Name) { $col.isHidden = $true }
    $col
  }
  $typePairs = ($schema | ForEach-Object { $t = $typeMap[$_.Type]; if (-not $t) { $t = $typeMap.VARCHAR }; "{""$($_.Name)"", $($t[1])}" }) -join ', '
  $m = @(
    'let',
    "    Source = Csv.Document(File.Contents(DataFolder & ""$name.csv""), [Delimiter = "","", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),",
    '    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),',
    "    Typed = Table.TransformColumnTypes(Promoted, {$typePairs}, ""en-US"")",
    'in',
    '    Typed')
  [ordered]@{ name = $name; columns = @($cols); partitions = @([ordered]@{ name = $name; mode = 'import'; source = [ordered]@{ type = 'm'; expression = $m } }); measures = @() }
}
function New-WhatIf([string]$name, [double]$min, [double]$max, [double]$step, [double]$default, [string]$fmt) {
  [ordered]@{
    name = $name
    columns = @([ordered]@{ type = 'calculatedTableColumn'; name = $name; dataType = 'double'; isNameInferred = $true; isDataTypeInferred = $true; sourceColumn = '[Value]'; formatString = $fmt; summarizeBy = 'none' })
    partitions = @([ordered]@{ name = $name; mode = 'import'; source = [ordered]@{ type = 'calculated'; expression = "GENERATESERIES($min, $max, $step)" } })
    measures = @([ordered]@{ name = "$name Value"; expression = "SELECTEDVALUE('$name'[$name], $default)"; formatString = $fmt })
    annotations = @([ordered]@{ name = 'PBI_Id'; value = [guid]::NewGuid().ToString('N') })
  }
}
function M([string]$name, [string]$expr, [string]$fmt = '#,0', [string]$folder = '') {
  $o = [ordered]@{ name = $name; expression = $expr; formatString = $fmt }; if ($folder) { $o.displayFolder = $folder }; $o
}
function Rel([string]$ft, [string]$fc, [string]$tt, [string]$tc) {
  [ordered]@{ name = [guid]::NewGuid().ToString(); fromTable = $ft; fromColumn = $fc; toTable = $tt; toColumn = $tc }
}

$pct = '0.0%'
switch ($Project) {
  'fca' {
    $projDir = Get-ProjDir '01-fca-complaints-mi'; $title = 'FCA Complaints MI'
    $data = Join-Path $projDir 'data\processed'
    $fact = New-CsvTable $data 'fact_complaints' @{ pct_within_3d = $pct; pct_3d_to_8w = $pct; pct_upheld = $pct; pct_within_8w = $pct; opened = '#,0'; closed = '#,0' } @('firm_key','release','product','release_start')
    $fact.measures = @(
      (M 'Opened' 'SUM(fact_complaints[opened])' '#,0' 'Volumes'),
      (M 'Closed' 'SUM(fact_complaints[closed])' '#,0' 'Volumes'),
      (M 'Upheld (est.)' 'SUM(fact_complaints[upheld_est])' '#,0' 'Volumes'),
      (M 'Firms reporting' 'DISTINCTCOUNT(fact_complaints[firm_key])' '#,0' 'Volumes'),
      (M 'Uphold rate' "DIVIDE([Upheld (est.)], CALCULATE([Closed], FILTER(fact_complaints, NOT ISBLANK(fact_complaints[pct_upheld]))))" $pct 'Rates'),
      (M 'Closed within 8 weeks %' "DIVIDE(SUM(fact_complaints[closed_within_8w_est]), CALCULATE([Closed], FILTER(fact_complaints, NOT ISBLANK(fact_complaints[pct_within_3d]) || NOT ISBLANK(fact_complaints[pct_3d_to_8w]))))" $pct 'Rates'),
      (M 'Opened (previous half)' "VAR i = MAX(dim_release[release_index]) RETURN CALCULATE([Opened], REMOVEFILTERS(dim_release), dim_release[release_index] = i - 1)" '#,0' 'Trend'),
      (M 'Opened (same half last year)' "VAR i = MAX(dim_release[release_index]) RETURN CALCULATE([Opened], REMOVEFILTERS(dim_release), dim_release[release_index] = i - 2)" '#,0' 'Trend'),
      (M 'Opened change vs last year %' "DIVIDE([Opened] - [Opened (same half last year)], [Opened (same half last year)])" '+0.0%;-0.0%;0.0%' 'Trend'),
      (M 'Uphold rate (same half last year)' "VAR i = MAX(dim_release[release_index]) RETURN CALCULATE([Uphold rate], REMOVEFILTERS(dim_release), dim_release[release_index] = i - 2)" $pct 'Trend'),
      (M 'Uphold rate change (pts)' "([Uphold rate] - [Uphold rate (same half last year)]) * 100" '+0.0" pts";-0.0" pts"' 'Trend'),
      (M 'Latest release' "CALCULATE(MAX(dim_release[release]), dim_release[release_index] = MAX(dim_release[release_index]))" '' 'Labels')
    )
    $tables = @($fact,
      (New-CsvTable $data 'dim_release' @{} @()),
      (New-CsvTable $data 'dim_firm' @{} @('firm_key')),
      (New-CsvTable $data 'dim_product' @{} @('sort_order')),
      (New-CsvTable $data 'persistent_outliers' @{ avg_uphold_rate = $pct }),
      (New-CsvTable $data 'dq_results'))
    $rels = @((Rel 'fact_complaints' 'release' 'dim_release' 'release'), (Rel 'fact_complaints' 'firm_key' 'dim_firm' 'firm_key'), (Rel 'fact_complaints' 'product' 'dim_product' 'product'))
    $pages = 'Executive summary','Product trends','Firm league table','Persistent outliers','Data quality'
  }
  'credit' {
    $projDir = Get-ProjDir '03-credit-risk'; $title = 'Credit Risk Dashboard'
    $data = Join-Path $projDir 'data\processed'
    $acc = New-CsvTable $data 'accounts_scored' @{ utilisation = $pct; credit_limit = '#,0'; balance_latest = '#,0' } @('account_id')
    $acc.measures = @(
      (M 'Accounts' 'COUNTROWS(accounts_scored)' '#,0' 'Portfolio'),
      (M 'Defaults' 'SUM(accounts_scored[defaulted])' '#,0' 'Portfolio'),
      (M 'Default rate' 'DIVIDE([Defaults], [Accounts])' $pct 'Portfolio'),
      (M 'Credit limit' 'SUM(accounts_scored[credit_limit])' '#,0' 'Portfolio'),
      (M 'Drawn balance' 'SUMX(accounts_scored, MAX(accounts_scored[balance_latest], 0))' '#,0' 'Portfolio'),
      (M 'EAD' "SUMX(accounts_scored, VAR b = MAX(accounts_scored[balance_latest], 0) RETURN b + [CCF Value] * MAX(accounts_scored[credit_limit] - b, 0))" '#,0' 'Expected loss'),
      (M 'PD (stressed)' "MIN([Default rate] * [PD stress Value], 1)" $pct 'Expected loss'),
      (M 'Expected loss' "SUMX(VALUES(accounts_scored[risk_grade]), CALCULATE([PD (stressed)] * [LGD Value] * [EAD]))" '#,0' 'Expected loss'),
      (M 'EL % of EAD' 'DIVIDE([Expected loss], [EAD])' '0.00%' 'Expected loss'),
      (M 'Share of expected loss' "DIVIDE([Expected loss], CALCULATE([Expected loss], REMOVEFILTERS(accounts_scored)))" $pct 'Expected loss'),
      (M 'Share of accounts' "DIVIDE([Accounts], CALCULATE([Accounts], REMOVEFILTERS(accounts_scored)))" $pct 'Portfolio')
    )
    $tables = @($acc,
      (New-CsvTable $data 'driver_default_rates' @{ default_rate = $pct; relative_risk = '0.00x' }),
      (New-CsvTable $data 'scorecard_gini' @{ gini = '0.00' }),
      (New-CsvTable $data 'dq_results'),
      (New-WhatIf 'LGD' 0.4 1 0.05 0.75 $pct),
      (New-WhatIf 'CCF' 0 1 0.1 0.5 $pct),
      (New-WhatIf 'PD stress' 1 2 0.1 1 '0.0x'))
    $rels = @()
    $pages = 'Portfolio overview','Risk drivers','Scorecard and grades','Expected loss what-if','Data quality'
  }
}

$pbiDir = Join-Path $projDir 'powerbi'
$smDir = Join-Path $pbiDir "$title.SemanticModel"; $rpDir = Join-Path $pbiDir "$title.Report"
New-Item -ItemType Directory -Force $smDir, $rpDir | Out-Null
$folderLiteral = ($data.TrimEnd('\') + '\')
$model = [ordered]@{
  name = 'SemanticModel'; compatibilityLevel = 1567
  model = [ordered]@{
    culture = 'en-GB'; defaultPowerBIDataSourceVersion = 'powerBI_V3'; sourceQueryCulture = 'en-GB'
    dataAccessOptions = [ordered]@{ legacyRedirects = $true; returnErrorValuesAsNull = $true }
    tables = $tables; relationships = $rels
    expressions = @([ordered]@{ name = 'DataFolder'; kind = 'm'; expression = @("""$folderLiteral"" meta [IsParameterQuery = true, Type = ""Text"", IsParameterQueryRequired = true]") })
    annotations = @([ordered]@{ name = 'PBI_QueryOrder'; value = (ConvertTo-Json -Compress @(@('DataFolder') + @($tables | ForEach-Object { $_.name }))) })
  }
}
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText((Join-Path $smDir 'model.bim'), ($model | ConvertTo-Json -Depth 30), $utf8)
[IO.File]::WriteAllText((Join-Path $smDir 'definition.pbism'), '{"version":"1.0","settings":{}}', $utf8)
[IO.File]::WriteAllText((Join-Path $rpDir 'definition.pbir'), (ConvertTo-Json -Depth 5 ([ordered]@{ version = '1.0'; datasetReference = [ordered]@{ byPath = [ordered]@{ path = "../$title.SemanticModel" }; byConnection = $null } })), $utf8)
$i = 0
$sections = foreach ($p in $pages) { [ordered]@{ name = ('ReportSection{0:x8}' -f (Get-Random)); displayName = $p; displayOption = 1; filters = '[]'; height = 720; width = 1280; ordinal = $i; visualContainers = @() }; $i++ }
$report = [ordered]@{ config = '{"version":"5.43","activeSectionIndex":0}'; layoutOptimization = 0; resourcePackages = @(); sections = @($sections) }
[IO.File]::WriteAllText((Join-Path $rpDir 'report.json'), ($report | ConvertTo-Json -Depth 10), $utf8)
[IO.File]::WriteAllText((Join-Path $pbiDir "$title.pbip"), (ConvertTo-Json -Depth 5 ([ordered]@{ version = '1.0'; artifacts = @([ordered]@{ report = [ordered]@{ path = "$title.Report" } }); settings = [ordered]@{ enableAutoRecovery = $true } })), $utf8)
"Generated $pbiDir\$title.pbip  (tables: $($tables.Count), measures: $(($tables | ForEach-Object { $_.measures.Count } | Measure-Object -Sum).Sum))"
