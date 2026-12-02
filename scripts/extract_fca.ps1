# Flattens the FCA firm-level complaints workbooks (2019 H1 - 2026 H1) into one long CSV.
# The workbook layout changed several times (sheet names, header row, extra columns),
# so each sheet is located by name pattern and each column by its header text.
# Output: data/fca_complaints_long.csv  (release, metric, firm, firm_group, joint_report, reporting_period, product, value)
param(
  [string]$RawDir = "$PSScriptRoot\..\data\raw",
  [string]$OutCsv = "$PSScriptRoot\..\data\fca_complaints_long.csv"
)
$metrics = [ordered]@{
  opened        = '^(\(1\.3\) )?Opened$'
  closed        = '^(\(1\.4\) )?Closed$'
  pct_within_3d = 'Closed 3 Days$|within 3 days$|closed in 3 days$'
  pct_3d_to_8w  = '3 Days to 8 Weeks|after 3 days|>3 days'
  pct_upheld    = 'Upheld$|upheld$'
}
$products = 'Banking and credit cards','Decumulation & pensions','Home finance','Insurance & pure protection','Investments'

$xl = New-Object -ComObject Excel.Application
$xl.DisplayAlerts = $false
$rows = New-Object System.Collections.Generic.List[string]
$rows.Add('release,metric,firm,firm_group,joint_report,reporting_period,product,value')
function Q([object]$s) { '"' + ([string]$s).Trim().Replace('"','""') + '"' }

foreach ($file in Get-ChildItem $RawDir -Filter 'firm-level-complaints-data-*.xlsx' | Sort-Object Name) {
  $release = ($file.BaseName -replace 'firm-level-complaints-data-','').ToUpper() -replace '-',' '   # e.g. "2019 H1"
  $wb = $xl.Workbooks.Open($file.FullName, 0, $true)
  foreach ($m in $metrics.Keys) {
    $ws = $null
    foreach ($s in $wb.Worksheets) { if ($s.Name.Trim() -match $metrics[$m]) { $ws = $s; break } }
    if (-not $ws) { Write-Warning "$release : no sheet for $m"; continue }
    $v = $ws.UsedRange.Value2
    $nr = $v.GetLength(0); $nc = $v.GetLength(1)
    # find header row = first row containing 'Firm Name'
    $hr = 0; $col = @{}
    for ($r = 1; $r -le [Math]::Min(15,$nr) -and -not $hr; $r++) {
      for ($c = 1; $c -le $nc; $c++) { if ([string]$v[$r,$c] -match '^\s*Firm Name\s*$') { $hr = $r; break } }
    }
    for ($c = $nc; $c -ge 1; $c--) {   # reverse so the FIRST matching column wins
      $h = ([string]$v[$hr,$c]).Trim()
      if ($h -match '^Firm Name$') { $col.firm = $c }
      elseif ($h -match '^(Firm )?Group$') { $col.group = $c }
      elseif ($h -match '^Joint Report') { $col.joint = $c }
      elseif ($h -match '^Reporting [Pp]eriod$') { $col.period = $c }
      else { foreach ($p in $products) { if ($h -eq $p) { $col[$p] = $c } } }
    }
    $n = 0
    for ($r = $hr + 1; $r -le $nr; $r++) {
      $firm = [string]$v[$r,$col.firm]
      if (-not $firm.Trim() -or $firm -match 'Return to contents') { continue }
      foreach ($p in $products) {
        if (-not $col.ContainsKey($p)) { continue }
        $val = $v[$r,$col[$p]]
        if ($null -eq $val -or ([string]$val).Trim() -in @('','-')) { continue }
        $d = 0.0
        if (-not [double]::TryParse(([string]$val).Replace(',','').Replace('%',''), [ref]$d)) { continue }
        if (([string]$val) -match '%') { $d = $d / 100 }   # text percentages -> fraction
        $rows.Add((@($release, $m, (Q $firm), (Q $v[$r,$col.group]), (Q $v[$r,$col.joint]), (Q $v[$r,$col.period]), (Q $p), $d.ToString([Globalization.CultureInfo]::InvariantCulture)) -join ','))
        $n++
      }
    }
    Write-Host ("{0} {1,-14} sheet='{2}' header_row={3} values={4}" -f $release, $m, $ws.Name, $hr, $n)
  }
  $wb.Close($false)
}
$xl.Quit()
New-Item -ItemType Directory -Force (Split-Path $OutCsv) | Out-Null
[IO.File]::WriteAllLines($OutCsv, $rows, [Text.UTF8Encoding]::new($false))
Write-Host "Wrote $($rows.Count - 1) rows to $OutCsv"
