<#
.SYNOPSIS
  Rebuild per-source and merged pluginmaster.json files.

.DESCRIPTION
  Thin orchestrator. The heavy lifting lives in:
    scripts/lib/collect-plugins.ps1  — Part A: source collectors
    scripts/lib/build-outputs.ps1    — Part B: dedup, write, summary

  Source files in `sources/*.yml` are auto-discovered. Each declares its own
  `type:` (nexus / external-plugins / external-repos) and `out:` (filename of
  the per-source output). Optional `includeInUnion: false` keeps the source's
  entries out of the merged `all.json`.
  `sources/offline-repos.yml` and `sources/duplicate-sources.yml` are archives
  and are intentionally excluded from source enumeration.

  `config.yml` (repo root) controls minDalamudApiLevel /
  minTestingDalamudApiLevel + per-source enable toggles (with a `default:`
  flag for sources not explicitly listed). Filter is OR: an entry is kept
  when either the stable or the testing channel meets its threshold.
#>

param(
    [string]$ConfigYaml = "config.yml",
    [string]$SourcesDir = "sources",

    # InternalName(s) whose own release pipeline just published — republished in
    # full, fresh DownloadCount included, bypassing the republish gate. Matched
    # across every pool, not just the nexus one: that is what one would expect
    # from the flag, and dispatch runs are rare.
    #
    # Barely load-bearing in practice: a genuine release moves AssemblyVersion,
    # DownloadLink* and LastUpdate, so the entry is never frozen anyway. It
    # matters for a re-dispatch at an unchanged version — edited release notes,
    # a re-run of the release workflow, a re-uploaded asset.
    [string[]]$ForcePlugin = @(),

    # Adopt every fresh DownloadCount this run, gate off. Bulk escape hatch;
    # produces a large diff by design.
    [switch]$ForceAll
)

$ForcePlugin = @($ForcePlugin | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

$ErrorActionPreference = 'Stop'

if (-not (Get-Module -ListAvailable -Name powershell-yaml)) {
    Install-Module -Name powershell-yaml -Force -Scope CurrentUser -AllowClobber -SkipPublisherCheck | Out-Null
}
Import-Module powershell-yaml

. "$PSScriptRoot\lib\collect-plugins.ps1"
. "$PSScriptRoot\lib\build-outputs.ps1"
. "$PSScriptRoot\lib\categories.ps1"
. "$PSScriptRoot\lib\offline-repos.ps1"

# Puni.sh author feeds are discovered at build time and passed directly into
# the normal source collector. No generated YAML/JSON or temporary directory is
# needed for this runtime-only source.
$puniRuntimeSource = & "$PSScriptRoot\importPuniRepos.ps1"

# Aetheryte's catalogue is a discovery source, not an authority over the
# curated lists. Feed it the URLs already known here so the runtime import can
# skip our own NexusFFXIV feeds, Puni URLs and canonical duplicates before any
# repository is fetched.
$knownSourceUrls = @()
foreach ($sourceFile in @(Get-ChildItem -Path $SourcesDir -Filter '*.yml' -File -ErrorAction SilentlyContinue)) {
    $knownSourceUrls += [regex]::Matches((Get-Content -LiteralPath $sourceFile.FullName -Raw), 'https?://[^\s,)]+') |
        ForEach-Object { $_.Value.TrimEnd("'", '"', '`') }
}
try {
    $aetheryteRuntimeSource = & "$PSScriptRoot\importAetheryteSources.ps1" -KnownUrls $knownSourceUrls
} catch {
    Write-Warning "Aetheryte source discovery unavailable; continuing without it. $($_.Exception.Message)"
    $aetheryteRuntimeSource = [pscustomobject]@{
        Name = 'aetheryte-repos-runtime'
        Type = 'external-repos'
        Out = $null
        IncludeInUnion = $true
        Priority = 70
        ExternalRepos = @()
    }
}

# Dalamud rejects third-party repositories that replace an official plugin.
# Load the official PluginMaster once and use its InternalName set as a
# deny-list for every generated output. If unavailable, fail safe.
$officialPluginNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$officialMasterEntries = @()
try {
    $officialMaster = Invoke-RestMethod -Uri $DalamudMasterUrl -UseBasicParsing -TimeoutSec 30
    # PluginMaster currently returns one object whose properties are arrays
    # (rather than an array of plugin objects). Normalize both response shapes
    # before building the deny-list and report rows.
    $officialItems = @()
    $masterRoot = @($officialMaster)
    if ($masterRoot.Count -eq 1 -and @($masterRoot[0].InternalName).Count -gt 1) {
        $root = $masterRoot[0]
        $rowCount = @($root.InternalName).Count
        $officialItems = @(for ($i = 0; $i -lt $rowCount; $i++) {
            [pscustomobject]@{
                Name = @($root.Name)[$i]
                InternalName = @($root.InternalName)[$i]
                AssemblyVersion = @($root.AssemblyVersion)[$i]
                DalamudApiLevel = @($root.DalamudApiLevel)[$i]
                RepoUrl = @($root.RepoUrl)[$i]
            }
        })
    } else {
        $officialItems = @($masterRoot)
    }
    foreach ($official in $officialItems) {
        if ($official.InternalName) { [void]$officialPluginNames.Add([string]$official.InternalName) }
    }
    $officialMasterEntries = @($officialItems | ForEach-Object {
        [pscustomobject]@{
            Plugin = if ($_.Name) { [string]$_.Name } else { [string]$_.InternalName }
            InternalName = [string]$_.InternalName
            PluginVersion = if ($_.AssemblyVersion) { [string]$_.AssemblyVersion } else { '-' }
            ApiVersion = if ($null -ne $_.DalamudApiLevel) { [string]$_.DalamudApiLevel } else { '-' }
            RepositoryUrl = [string]$_.RepoUrl
        }
    })
    Write-Host ("Official PluginMaster: {0} plugin names loaded for exclusion" -f $officialPluginNames.Count)
} catch {
    Write-Warning "Could not load official PluginMaster for exclusion; no official entries will be removed. $($_.Exception.Message)"
}

# Durable cache for zip-fallback api-level lookups. Without it, each run
# re-downloads the same upstream zips, which inflates the upstream
# download_count and produces a "refresh" PR every cycle even when nothing
# real changed. See Get-ZipManifestApiLevel for the lookup logic.
Initialize-Snapshot

# ── Build config ─────────────────────────────────────────────────────────────
$buildConfig = $null
if (Test-Path $ConfigYaml) {
    try { $buildConfig = Get-Content $ConfigYaml -Raw | ConvertFrom-Yaml }
    catch { Write-Warning "Failed to parse $ConfigYaml — using defaults. $($_.Exception.Message)" }
}
$MinDalamudApiLevel        = if ($buildConfig -and $buildConfig.minDalamudApiLevel)        { [int]$buildConfig.minDalamudApiLevel }        else { 15 }
$MinTestingDalamudApiLevel = if ($buildConfig -and $buildConfig.minTestingDalamudApiLevel) { [int]$buildConfig.minTestingDalamudApiLevel } else { 15 }
$sourceDefault     = if ($buildConfig -and $buildConfig.sources -and $null -ne $buildConfig.sources.default) { [bool]$buildConfig.sources.default } else { $true }
$allEnabled        = if ($buildConfig -and $buildConfig.all -and $null -ne $buildConfig.all.enabled) { [bool]$buildConfig.all.enabled } else { $true }
$allOut            = if ($buildConfig -and $buildConfig.all -and $buildConfig.all.out) { [string]$buildConfig.all.out } else { "all.json" }
$fullEnabled       = if ($buildConfig -and $buildConfig.full -and $null -ne $buildConfig.full.enabled) { [bool]$buildConfig.full.enabled } else { $true }
$fullOut           = if ($buildConfig -and $buildConfig.full -and $buildConfig.full.out) { [string]$buildConfig.full.out } else { "full-repo.json" }
$offlineEnabled    = if ($buildConfig -and $buildConfig.offline -and $null -ne $buildConfig.offline.enabled) { [bool]$buildConfig.offline.enabled } else { $true }
$offlineGraceRuns  = if ($buildConfig -and $buildConfig.offline -and $buildConfig.offline.graceRuns) { [int]$buildConfig.offline.graceRuns } else { 10 }

$offlineReposPath = Join-Path $SourcesDir "offline-repos.yml"
$offlineStatePath = "cache/offline-repos-state.json"
if ($offlineEnabled) {
    Initialize-OfflineRepos -ReposPath $offlineReposPath -StatePath $offlineStatePath -GraceRuns $offlineGraceRuns
}

function IsSourceEnabled([string]$basename) {
    if (-not $buildConfig -or -not $buildConfig.sources) { return $sourceDefault }
    $val = $buildConfig.sources.$basename
    if ($null -eq $val) { return $sourceDefault }
    return [bool]$val
}

Write-Host "Config: minDalamudApiLevel=$MinDalamudApiLevel; minTestingDalamudApiLevel=$MinTestingDalamudApiLevel; sources.default=$sourceDefault; all.enabled=$allEnabled"

# ── Enumerate sources/*.yml ──────────────────────────────────────────────────
if (-not (Test-Path $SourcesDir)) {
    throw "Sources directory '$SourcesDir' not found."
}
$sourceFiles = @(Get-ChildItem -Path $SourcesDir -Filter "*.yml" -File |
    Where-Object { $_.Name -notin @("offline-repos.yml", "duplicate-sources.yml") } | Sort-Object Name)
$sourceFiles += [pscustomobject]@{
    Name = 'puni-repos-runtime.yml'
    FullName = $null
    RuntimeYaml = $puniRuntimeSource
    IsRuntime = $true
}
$sourceFiles += [pscustomobject]@{
    Name = 'aetheryte-repos-runtime.yml'
    FullName = $null
    RuntimeYaml = $aetheryteRuntimeSource
    IsRuntime = $true
}

# Per-source results accumulated for the union + summary.
$processed = @()  # array of @{ basename; type; out; entries; deduped; filtered; enabled; includeInUnion }

Write-Host ""
Write-Host "=== Stage 1: Collect sources ==="

foreach ($file in $sourceFiles) {
    $basename = $file.Name
    # The runtime-discovered Puni source is intentionally outside the tracked
    # source tree and must not depend on a config toggle or filename collision.
    $enabled  = ($file.IsRuntime -eq $true) -or (IsSourceEnabled $basename)
    Write-Host ""
    Write-Host "==> $basename"

    if (-not $enabled) {
        Write-Host "  (skipped — config.sources.$basename = false)"
        $processed += @{ basename = $basename; enabled = $false; deduped = @(); filtered = 0 }
        continue
    }

    $yaml = $null
    if ($file.IsRuntime -eq $true) {
        $yaml = $file.RuntimeYaml
    } else {
        try { $yaml = Get-Content $file.FullName -Raw | ConvertFrom-Yaml }
        catch { Write-Warning "Failed to parse $basename — skipping. $($_.Exception.Message)"; continue }
    }
    if (-not $yaml) { Write-Warning "$basename is empty — skipping."; continue }

    $type = [string]$yaml.type
    $out  = if ($file.IsRuntime -eq $true) { $null } else { [string]$yaml.out }
    if (-not $type) { Write-Warning "$basename has no 'type' — skipping."; continue }
    if (-not $out -and $file.IsRuntime -ne $true) { Write-Warning "$basename has no 'out' — skipping."; continue }
    $includeInUnion = if ($null -eq $yaml.includeInUnion) { $true } else { [bool]$yaml.includeInUnion }
    $sourcePriority = if ($null -ne $yaml.priority) { [int]$yaml.priority } else { 0 }

    $offlineSection = [IO.Path]::GetFileNameWithoutExtension($basename)
    $sourcePath = $file.FullName
    if ($offlineEnabled -and -not $file.IsRuntime -and $type -in @("external-repos", "external-repos-gen")) {
        foreach ($offlineUrl in @(Get-OfflineUrls $offlineSection)) {
            if (Test-OfflineDisabled -Section $offlineSection -Url $offlineUrl) {
                Write-Host ("  DisabledOffline -> {0}" -f $offlineUrl)
                continue
            }
            if (Test-RepositoryReachable $offlineUrl) {
                Restore-OfflineRepository -Section $offlineSection -Url $offlineUrl -SourcePath $sourcePath
                $yaml.externalRepos = @($yaml.externalRepos) + $offlineUrl
            } else {
                # The URL is already archived, but this recovery probe is still
                # a real failed check. Keep its failure history and lastFailure
                # timestamp current without re-running the archive transition.
                Register-OfflineFailure -Section $offlineSection -Url $offlineUrl -SourcePath $sourcePath -AlreadyArchived
            }
        }
        # A pull request may re-introduce an URL that is already archived, or
        # duplicate it in another external-repository source. Remove every
        # such active occurrence before probing so it cannot reset/bypass the
        # archived failure counter. The original archive section remains the
        # source of truth for a later automatic restore.
        $activeUrls = @($yaml.externalRepos)
        $keptUrls = @()
        foreach ($url in $activeUrls) {
            $offlineOwner = Get-OfflineSectionForUrl $url
            if ($offlineOwner) {
                Set-UrlInSourceFile -Path $sourcePath -Url $url -Present $false
                if ($offlineOwner -ne $offlineSection) {
                    $script:OfflineChanges += "REMOVED-DUPLICATE [$offlineSection; archived=$offlineOwner] $url"
                }
                continue
            }
            $keptUrls += $url
        }
        $yaml.externalRepos = @($keptUrls | Sort-Object -Unique)
    }

    switch ($type) {
        "nexus" {
            $r = Collect-NexusPool -Yaml $yaml
        }
        "external-plugins" {
            $r = Collect-ExternalPluginPool -Yaml $yaml
        }
        "external-repos" {
            $r = Collect-RepoUrlsPool -Yaml $yaml -SectionLabel $basename -OfficialNames $officialPluginNames -OfficialSourceUrl $DalamudMasterUrl -SourcePriority $sourcePriority
        }
        default {
            Write-Warning "Unknown source type '$type' in $basename — skipping."
            continue
        }
    }

    if ($officialPluginNames.Count -gt 0) {
        $r.entries = @(Remove-OfficialEntries -Entries $r.entries -SourceLabel $DalamudMasterUrl -OfficialNames $officialPluginNames)
    }

    if ($offlineEnabled -and -not $file.IsRuntime -and $type -in @("external-repos", "external-repos-gen")) {
        foreach ($url in @($r.reachable)) { Register-OfflineSuccess -Section $offlineSection -Url $url }
        foreach ($url in @($r.unreachable)) { Register-OfflineFailure -Section $offlineSection -Url $url -SourcePath $sourcePath }
    }

    # Republish gate. Must run BEFORE anything is written to $out, and the result
    # is assigned back into $r.entries so both the per-source file and the union
    # pool below see the same objects — that is what keeps all-repo.json
    # consistent with the per-source output for free. The @() wrap matters: a
    # single-element array would otherwise unroll.
    $sourceMetadata = @{}
    foreach ($entry in @($r.entries)) {
        if ($entry.InternalName) {
            $sourceMetadata[[string]$entry.InternalName] = @{
                Url = if ($entry.__ReportSourceUrl) { [string]$entry.__ReportSourceUrl } else { $null }
                Priority = $sourcePriority
            }
        }
    }
    $published = if ($file.IsRuntime -eq $true) { @{} } else { Get-PublishedEntryMap $out }
    $keep = Resolve-PublishedEntries -NewEntries $r.entries -Published $published `
                                     -ForceNames $ForcePlugin -ForceAll:$ForceAll
    $r.entries = @($keep.entries)
    # Reattach provenance after the republish gate. Reusing an unchanged
    # published object returns the clean JSON object without internal metadata;
    # the merged union still needs the trusted-source signal.
    foreach ($entry in @($r.entries)) {
        if (-not $entry.InternalName) { continue }
        $meta = $sourceMetadata[[string]$entry.InternalName]
        if (-not $meta) { continue }
        if (-not $entry.PSObject.Properties['__ReportSourceUrl'] -and $meta.Url) {
            Add-Member -InputObject $entry -NotePropertyName __ReportSourceUrl -NotePropertyValue $meta.Url
        }
        if (-not $entry.PSObject.Properties['__SourcePriority']) {
            Add-Member -InputObject $entry -NotePropertyName __SourcePriority -NotePropertyValue $meta.Priority
        }
        if (-not $entry.PSObject.Properties['__SourcePuni'] -and $meta.Url) {
            Add-Member -InputObject $entry -NotePropertyName __SourcePuni -NotePropertyValue (Test-IsPuniSource $meta.Url)
        }
        if (-not $entry.PSObject.Properties['__SourcePuniAuthor'] -and $meta.Url) {
            Add-Member -InputObject $entry -NotePropertyName __SourcePuniAuthor -NotePropertyValue (Test-IsPuniAuthor -SourceUrl $meta.Url -Entry $entry)
        }
    }
    $deduped = Get-Deduped $r.entries
    $officialLeaks = @($deduped | Where-Object {
        $_.InternalName -and $officialPluginNames.Contains([string]$_.InternalName)
    })
    if ($officialLeaks.Count -gt 0) {
        throw ("Official PluginMaster invariant violated in {0}: {1} entries would be published." -f $basename, $officialLeaks.Count)
    }
    if ($file.IsRuntime -ne $true) { Write-Pluginmaster $deduped $out }
    $processed += @{
        basename       = $basename
        type           = $type
        out            = $out
        entries        = $r.entries
        deduped        = $deduped
        filtered       = $r.filtered
        frozen         = $keep.frozen
        enabled        = $true
        includeInUnion = $includeInUnion
    }
}

# ── Curated union (all.json) ─────────────────────────────────────────────────
Write-Host ""
Write-Host "=== Stage 3: Build merged outputs ==="
$unionPool = @()
foreach ($p in $processed) {
    if ($p.enabled -and $p.includeInUnion) { $unionPool += $p.entries }
}
$union = Build-FullUnion -NexusEntries @() -ExternalPluginEntries @() -CommonRepoEntries $unionPool
if ($allEnabled) { Write-Pluginmaster $union.entries $allOut }

# ── Full union (curated + auto-discovered sources) ───────────────────────────
$fullPool = @()
foreach ($p in $processed) {
    if ($p.enabled) { $fullPool += $p.entries }
}
$fullUnion = Build-FullUnion -NexusEntries @() -ExternalPluginEntries @() -CommonRepoEntries $fullPool
if ($fullEnabled) { Write-Pluginmaster $fullUnion.entries $fullOut }

# Category feeds are derived from the complete deduplicated pool. They are
# additive outputs: no existing root feed is filtered or changed.
$categoryOverrides = Get-CategoryOverrides -Path (Join-Path (Get-Location) 'config/category-overrides.yml')
$categoryFeeds = Get-CategoryFeedEntries -Entries $fullUnion.entries -Overrides $categoryOverrides
$categoryDir = Join-Path (Get-Location) 'category-repos'
New-Item -ItemType Directory -Path $categoryDir -Force | Out-Null
$categoryRows = @()
foreach ($category in $categoryFeeds.Keys) {
    $categoryPath = Join-Path $categoryDir ("{0}.json" -f $category)
    Write-Pluginmaster $categoryFeeds[$category] $categoryPath
    $categoryCount = @($categoryFeeds[$category]).Count
    $categoryRows += [pscustomobject]@{ Name = $category; Count = $categoryCount; File = ("category-repos/{0}.json" -f $category) }
}

# ── Summary ──────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host "=== Stage 4: Summary ==="
$outputs = @()
foreach ($p in $processed) {
    if ($p.enabled) {
        $outputName = if (-not [string]::IsNullOrWhiteSpace([string]$p.out)) { [string]$p.out } else { "$($p.basename) (runtime source)" }
        $outputs += @{ name = $outputName; count = @($p.deduped).Count; enabled = $true; frozen = $p.frozen }
    } else {
        $outputs += @{ name = $p.basename; count = 0; enabled = $false }
    }
}
$dupesRemoved = $union.before - $union.after
$outputs += @{ name = $allOut; count = $union.after; enabled = $allEnabled; extra = "($dupesRemoved duplicates removed)" }
$fullDupesRemoved = $fullUnion.before - $fullUnion.after
$outputs += @{ name = $fullOut; count = $fullUnion.after; enabled = $fullEnabled; extra = "($fullDupesRemoved duplicates removed)" }
foreach ($category in @($categoryRows)) {
    $outputs += @{ name = $category.File; count = $category.Count; enabled = $true }
}
Write-BuildSummary -Outputs $outputs

$totalFiltered = ($processed | ForEach-Object { $_.filtered } | Measure-Object -Sum).Sum
if ($totalFiltered -gt 0) {
    Write-Host ""
    Write-Host ("Total filtered out (DalamudApiLevel < {0} AND TestingDalamudApiLevel < {1}): {2}" -f $MinDalamudApiLevel, $MinTestingDalamudApiLevel, $totalFiltered)
    Write-Host "  Source                              Count  Status"
    Write-Host "  ----------------------------------  -----  ------"
    foreach ($p in $processed) {
        if ($p.filtered -gt 0) { Write-Host ("  {0,-34}  {1,5}  FILTERED" -f $p.basename, $p.filtered) }
    }
}
if ($script:ZipReports.Count -gt 0) {
    Write-Host ""
    Write-Host "Zip fallback status:"
    Write-Host "  Plugin                         Status          API  URL"
    Write-Host "  -----------------------------  --------------  ---  ---"
    foreach ($z in ($script:ZipReports | Sort-Object Plugin, Url)) {
        Write-Host ("  {0,-29}  {1,-14}  {2,3}  {3}" -f $z.Plugin, $z.Status, $z.Api, $z.Url)
    }
}
if ($script:ZipFallbackRescued -gt 0) {
    Write-Host ""
    Write-Host ("Zip fallback rescued {0} entries (API level read from embedded manifest)." -f $script:ZipFallbackRescued)
    Write-Host ("  Snapshot hits: {0}; fresh zip downloads: {1}." -f $script:SnapshotHits, $script:ZipDownloads)
}

# A -ForcePlugin that matched nothing usually means a typo in a plugin's release
# workflow dispatch. Surface it instead of silently doing nothing.
foreach ($name in $ForcePlugin) {
    if (-not $script:ForceMatched.ContainsKey($name)) {
        Write-Host ("::warning::-ForcePlugin '{0}' matched no entry in any source pool." -f $name)
    }
}

Prune-Snapshot
Save-Snapshot
if ($offlineEnabled) {
    Save-OfflineRepos
    Save-OfflineState
    Write-OfflineSummary
}

# Persist the data model separately from the human-readable transcript. The
# renderer can now change CLI/HTML formatting without touching collection code.
$reportPath = Join-Path (Get-Location) "build-report.json"
$dedupByPlugin = @{}
foreach ($dedup in @($script:ReportDeduplication)) {
    $dedupByPlugin[[string]$dedup.Plugin] = $dedup
}
$zipReportRows = foreach ($zip in @($script:ZipReports)) {
    $dedup = if ($dedupByPlugin.ContainsKey([string]$zip.Plugin)) { $dedupByPlugin[[string]$zip.Plugin] } else { $null }
    $winnerVersion = if ($dedup -and $dedup.Winner -and $dedup.Winner.Version) { [string]$dedup.Winner.Version } else { '' }
    $winnerUrl = if ($dedup -and $dedup.Winner -and $dedup.Winner.Url) { [string]$dedup.Winner.Url } else { '' }
    [pscustomobject]@{
        Plugin = $zip.Plugin
        Channel = $zip.Channel
        Version = $zip.Version
        Missing = $zip.Missing
        SourceUrl = $zip.SourceUrl
        Status = $zip.Status
        Resolution = if ($zip.Resolution) { [string]$zip.Resolution } elseif ($zip.Status -eq 'CACHE') { 'CACHE' } else { 'FRESH' }
        Api = $zip.Api
        DedupStatus = if ($dedup) { 'DUPLIKAT' } else { 'EINZELN' }
        DedupCandidates = if ($dedup) { @($dedup.Candidates).Count } else { 1 }
        WinnerVersion = $winnerVersion
        WinnerUrl = $winnerUrl
        Url = $zip.Url
    }
}
$sourceRows = @(
    $script:ReportSources |
        Group-Object { Get-CanonicalSourceUrl $_.Url } |
        ForEach-Object {
            $_.Group | Sort-Object @{ Expression = { if ($_.Status -eq 'OK') { 0 } else { 1 } } }, Count -Descending | Select-Object -First 1
        }
)
$offlineStateRows = @(
    foreach ($stateEntry in @($script:OfflineState.GetEnumerator())) {
        [pscustomobject]@{
            Key = [string]$stateEntry.Key
            Failures = [int]$stateEntry.Value.failures
            FirstFailure = [string]$stateEntry.Value.firstFailure
            LastFailure = [string]$stateEntry.Value.lastFailure
            Disabled = ($stateEntry.Value.disabled -eq $true)
            DisabledReason = [string]$stateEntry.Value.disabledReason
        }
    }
)
$structuredReport = [ordered]@{
    GeneratedAt = (Get-Date).ToUniversalTime().ToString('o')
    Sources = $sourceRows
    Deduplication = @($script:ReportDeduplication)
    ApiResolution = @($script:ReportApiResolution)
    ZipFallback = @($zipReportRows)
    OfficialExclusions = @($script:OfficialRemoved)
    OfficialMaster = @($officialMasterEntries)
    OfflineState = $offlineStateRows
    Outputs = @($outputs | ForEach-Object { [pscustomobject]@{ Name = $_.name; Count = $_.count; Status = if ($_.enabled) { 'OK' } else { 'SKIPPED' } } })
    Categories = @($categoryRows)
    Summary = [ordered]@{
        Filtered = [int]$totalFiltered
        ZipFallbackRescued = $script:ZipFallbackRescued
        SnapshotHits = $script:SnapshotHits
        ZipDownloads = $script:ZipDownloads
        Sources = $sourceRows.Count
        DeduplicationGroups = @($script:ReportDeduplication).Count
        ApiResolutionEntries = @($script:ReportApiResolution).Count
        OfficialExclusions = @($script:OfficialRemoved).Count
        OfficialCatalog = $officialPluginNames.Count
        MinDalamudApiLevel = $MinDalamudApiLevel
        MinTestingDalamudApiLevel = $MinTestingDalamudApiLevel
        Outputs = @($outputs).Count
        Categories = @($categoryRows).Count
    }
}
($structuredReport | ConvertTo-Json -Depth 20) + "`n" | Set-Content -LiteralPath $reportPath -Encoding UTF8 -NoNewline
& "$PSScriptRoot/CreateReport.ps1" -ReportPath $reportPath -Format Html -OutputPath (Join-Path (Get-Location) "build-report.html")
