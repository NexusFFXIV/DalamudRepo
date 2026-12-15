param([string]$OutputDirectory = 'site')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/categories.ps1"
. "$PSScriptRoot/lib/site.ps1"
$root = (Get-Location).Path
$out = Join-Path $root $OutputDirectory
New-Item -ItemType Directory -Force -Path (Join-Path $out 'data') | Out-Null
$entries = @(Get-Content -LiteralPath (Join-Path $root 'full-repo.json') -Raw -Encoding UTF8 | ConvertFrom-Json)
$overrides = Get-CategoryOverrides -Path (Join-Path $root 'config/category-overrides.yml')

$catalog = foreach ($entry in $entries) {
    $copy = [ordered]@{}
    foreach ($p in $entry.PSObject.Properties) { $copy[$p.Name] = $p.Value }
    if ([string]::IsNullOrWhiteSpace([string]$copy['RepoUrl'])) {
        $fallbacks = @($copy['SourceRepoUrl'], $copy['DownloadLinkInstall'],
            $copy['DownloadLinkUpdate'], $copy['DownloadLinkTesting'])
        foreach ($fallback in $fallbacks) {
            $repo = Get-RepositoryUrlFromArtifactUrl ([string]$fallback)
            if ($repo) { $copy['RepoUrl'] = $repo; break }
        }
    }
    $copy['Categories'] = @(Get-PluginCategories $entry $overrides)
    [pscustomobject]$copy
}
($catalog | ConvertTo-Json -Depth 20) + "`n" | Set-Content -LiteralPath (Join-Path $out 'data/plugins.json') -Encoding UTF8 -NoNewline
if (Test-Path (Join-Path $root 'build-report.json')) { Copy-Item (Join-Path $root 'build-report.json') (Join-Path $out 'data/report.json') -Force }
if (Test-Path (Join-Path $root 'build-report.html')) {
    Copy-Item (Join-Path $root 'build-report.html') (Join-Path $out 'latest-report.html') -Force
}
if (Test-Path (Join-Path $root 'sources/sources.json')) {
    Copy-Item (Join-Path $root 'sources/sources.json') (Join-Path $out 'data/sources.json') -Force
} elseif (Test-Path (Join-Path $root 'build-report.json')) {
    $report = Get-Content -LiteralPath (Join-Path $root 'build-report.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -ne $report.Sources) {
        ($report.Sources | ConvertTo-Json -Depth 20) + "`n" | Set-Content -LiteralPath (Join-Path $out 'data/sources.json') -Encoding UTF8 -NoNewline
    }
}
