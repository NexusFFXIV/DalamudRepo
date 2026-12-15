param([string]$OutputDirectory = 'site')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/categories.ps1"
. "$PSScriptRoot/lib/site.ps1"
$root = (Get-Location).Path
$out = Join-Path $root $OutputDirectory
New-Item -ItemType Directory -Force -Path (Join-Path $out 'data') | Out-Null
$entries = @(Get-Content -LiteralPath (Join-Path $root 'full-repo.json') -Raw -Encoding UTF8 | ConvertFrom-Json)
$overrides = Get-CategoryOverrides -Path (Join-Path $root 'config/category-overrides.yml')
$report = $null
$reportPath = Join-Path $root 'build-report.json'
if (Test-Path -LiteralPath $reportPath) {
    $report = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 | ConvertFrom-Json
}

# The web catalogue can show the original feed and the feeds that actually
# contain a plugin. These are site-only fields; root Dalamud feeds are unchanged.
$sourceFeeds = @{}
foreach ($resolution in @($report.Deduplication)) {
    $plugin = [string]$resolution.Plugin
    $winner = [string]$resolution.Winner.Url
    if ($plugin -and $winner -and -not $sourceFeeds.ContainsKey($plugin)) {
        $sourceFeeds[$plugin] = $winner
    }
}
$feedDefinitions = @(
    @{ Id = 'pluginmaster'; File = 'pluginmaster.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/pluginmaster.json' },
    @{ Id = 'common'; File = 'common-repo.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/common-repo.json' },
    @{ Id = 'external'; File = 'external-repo.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/external-repo.json' },
    @{ Id = 'all'; File = 'all-repo.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json' },
    @{ Id = 'gen'; File = 'gen-repo.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/gen-repo.json' },
    @{ Id = 'full'; File = 'full-repo.json'; Url = 'https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/full-repo.json' }
)
foreach ($categoryFile in @(Get-ChildItem -LiteralPath (Join-Path $root 'category-repos') -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
    $category = [IO.Path]::GetFileNameWithoutExtension($categoryFile.Name)
    $feedDefinitions += @{ Id = $category; File = "category-repos/$($categoryFile.Name)"; Url = "https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/$($categoryFile.Name)" }
}
$feedMembers = @{}
$artifactDateCache = @{}
foreach ($feed in $feedDefinitions) {
    $feedPath = Join-Path $root $feed.File
    if (-not (Test-Path -LiteralPath $feedPath)) { continue }
    foreach ($feedEntry in @(Get-Content -LiteralPath $feedPath -Raw -Encoding UTF8 | ConvertFrom-Json)) {
        $key = [string]($feedEntry.InternalName ?? $feedEntry.Name)
        if (-not $key) { continue }
        if (-not $feedMembers.ContainsKey($key)) { $feedMembers[$key] = @() }
        $feedMembers[$key] += [ordered]@{ Id = $feed.Id; File = $feed.File; Url = $feed.Url }
    }
}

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
    $lastUpdate = Get-PluginLastUpdateTimestamp $entry
    if ($lastUpdate -gt 0) {
        $copy['LastUpdate'] = $lastUpdate
    } else {
        foreach ($artifact in @($copy['DownloadLinkInstall'], $copy['DownloadLinkUpdate'], $copy['DownloadLinkTesting'])) {
            $artifactUrl = [string]$artifact
            if ([string]::IsNullOrWhiteSpace($artifactUrl)) { continue }
            if (-not $artifactDateCache.ContainsKey($artifactUrl)) {
                $artifactDateCache[$artifactUrl] = Get-ArtifactLastModifiedTimestamp $artifactUrl
            }
            $lastUpdate = [long]$artifactDateCache[$artifactUrl]
            if ($lastUpdate -gt 0) {
                $copy['LastUpdate'] = $lastUpdate
                break
            }
        }
    }
    $copy['Categories'] = @(Get-PluginCategories $entry $overrides)
    $pluginKey = [string]($copy['InternalName'] ?? $copy['Name'])
    if ($sourceFeeds.ContainsKey($pluginKey)) { $copy['SourceFeedUrl'] = $sourceFeeds[$pluginKey] }
    $copy['FeedMembership'] = @($feedMembers[$pluginKey])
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
