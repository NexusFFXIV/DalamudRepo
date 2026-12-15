param(
    [string]$ReportPath = 'build-report.json',
    [string]$StatusPath = 'STATUS.md',
    [string]$ReportOutputPath = 'REPORT.md'
)
$ErrorActionPreference = 'Stop'
$report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$s = $report.Summary
$generated = [string]$report.GeneratedAt
$fullOutput = @($report.Outputs | Where-Object Name -eq 'full-repo.json' | Select-Object -First 1)
$fullCount = if ($fullOutput.Count -gt 0) { $fullOutput[0].Count } else { 0 }
$status = @(
    '# NexusFFXIV DalamudRepo – Status'
    ''
    "Generated: ``$generated``"
    ''
    "- Sources: **$($s.Sources)**"
    "- Plugins in full-repo: **$fullCount**"
    "- Category feeds: **$($s.Categories)**"
    "- Official exclusions: **$($s.OfficialExclusions)**"
    "- Filtered by API: **$($s.Filtered)**"
    ''
    'The repository is refreshed once per day, with immediate rebuilds for release dispatches and source changes. Generated PRs are reviewed manually; the workflow does not approve or merge them.'
)
$status -join "`n" | Set-Content -LiteralPath $StatusPath -Encoding UTF8
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# NexusFFXIV DalamudRepo – Build Report')
$lines.Add('')
$lines.Add("Generated: ``$generated``")
$lines.Add('')
$lines.Add('## Outputs')
$lines.Add('')
$lines.Add('| File | Entries | Status |')
$lines.Add('|---|---:|---|')
foreach ($o in @($report.Outputs)) { $lines.Add("| ``$($o.Name)`` | $($o.Count) | $($o.Status) |") }
$lines.Add('')
$lines.Add('## Category feeds')
$lines.Add('')
$lines.Add('| Category | Entries | File |')
$lines.Add('|---|---:|---|')
foreach ($c in @($report.Categories)) { $lines.Add("| $($c.Name) | $($c.Count) | ``$($c.File)`` |") }
$lines.Add('')
$lines.Add('## Source health')
$lines.Add('')
$lines.Add('| Source | Status | Candidates |')
$lines.Add('|---|---|---:|')
foreach ($source in @($report.Sources)) { $lines.Add("| $($source.Url) | $($source.Status) | $($source.Count) |") }
$lines.Add('')
$lines.Add('## Deduplication')
$lines.Add('')
$lines.Add("Deduplication groups: **$($s.DeduplicationGroups)**. The winner order remains version, Puni/author provenance, upstream provenance, source priority, then deterministic input order.")
$lines.Add('')
$lines.Add('| Plugin | Winner version | Winner source priority | Winner reason |')
$lines.Add('|---|---|---:|---|')
foreach ($d in @($report.Deduplication | Select-Object -First 50)) {
    $winner = $d.Winner
    $lines.Add("| $($d.Plugin) | $($winner.Version) | $($winner.SourcePriority) | $($winner.Reason) |")
}
$lines.Add('')
$lines.Add('Full machine-readable details remain in ``build-report.json`` and the HTML report.')
$lines -join "`n" | Set-Content -LiteralPath $ReportOutputPath -Encoding UTF8
