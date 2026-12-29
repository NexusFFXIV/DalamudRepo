# Part A — source collectors.
#
# Each Collect-* function takes an already-parsed yaml hashtable, fetches
# its source pool, applies the API-level filter (OR over DalamudApiLevel
# and TestingDalamudApiLevel — see Test-MeetsApi), emits structured
# logging, and returns @{ entries = @(...); filtered = <int> }.
#
# Relies on script-scope vars set by the orchestrator: $MinDalamudApiLevel,
# $MinTestingDalamudApiLevel.

# Upstream Dalamud master plugin list — source for `type: external-plugins`
# entries (we pull individual plugins out of it by InternalName).
$DalamudMasterUrl = "https://kamori.goats.dev/Plugin/PluginMaster"

# Durable cache file for zip-fallback api-level lookups. Kept under cache/
# (separate from sources/ which is for plugin source definitions) so it's
# obviously a build artifact.
$SnapshotPath = "cache/snapshot.json"
$SourceFeedCachePath = "cache/source-feeds"
$script:RepoDedupHeaderWritten = $false

function Get-SourceFeedCacheFile {
    param([string]$Url)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes((Get-CanonicalSourceUrl $Url))) }
    finally { $sha.Dispose() }
    $name = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    return (Join-Path $SourceFeedCachePath "$name.json")
}

function Save-SourceFeedCache {
    param([string]$Url, $Items)
    New-Item -ItemType Directory -Force -Path $SourceFeedCachePath | Out-Null
    (@($Items) | ConvertTo-Json -Depth 30) + "`n" | Set-Content -LiteralPath (Get-SourceFeedCacheFile $Url) -Encoding UTF8 -NoNewline
}

function Load-SourceFeedCache {
    param([string]$Url)
    $path = Get-SourceFeedCacheFile $Url
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { return @(Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
}

function ConvertTo-RepoFeedItems {
    param($Payload)
    if ($null -eq $Payload) { return @() }
    if ($Payload -is [System.Array]) { return @($Payload) }
    if ($Payload.PSObject.Properties['Plugins']) { return @($Payload.Plugins) }
    if ($Payload.PSObject.Properties['plugins']) { return @($Payload.plugins) }
    if ($Payload.PSObject.Properties['Manifests']) { return @($Payload.Manifests) }
    if ($Payload.PSObject.Properties['manifests']) { return @($Payload.manifests) }
    return @($Payload)
}

function Invoke-RepoFeedRequest {
    param([Parameter(Mandatory)][string]$Url)
    try {
        $http = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30 -SkipHttpErrorCheck
    } catch {
        return [pscustomobject]@{ Status = 'RequestError'; Items = @(); Reachable = $false }
    }
    $statusCode = [int]$http.StatusCode
    if ($statusCode -lt 200 -or $statusCode -ge 300) {
        $statusText = if ($http.StatusDescription) { [string]$http.StatusDescription } else { 'HTTP' }
        return [pscustomobject]@{ Status = ("{0}{1}" -f $statusCode, ($statusText -replace '[^A-Za-z0-9]', '')); Items = @(); Reachable = $false }
    }
    try {
        $jsonText = if ($http.Content -is [byte[]]) {
            [Text.Encoding]::UTF8.GetString($http.Content)
        } else {
            [string]$http.Content
        }
        if ($jsonText.Length -gt 0 -and $jsonText[0] -eq [char]0xFEFF) { $jsonText = $jsonText.Substring(1) }
        $payload = $jsonText | ConvertFrom-Json -ErrorAction Stop
        $items = @(ConvertTo-RepoFeedItems $payload)
        return [pscustomobject]@{ Status = if ($items.Count) { 'OK' } else { 'EMPTY' }; Items = $items; Reachable = $true }
    } catch {
        return [pscustomobject]@{ Status = 'EMPTY'; Items = @(); Reachable = $true }
    }
}

function Get-CanonicalSourceUrl {
    param([string]$Url)
    if (-not $Url) { return '' }
    $text = $Url.Trim()
    if ($text -match '^https?://github\.com/([^/]+)/([^/]+)/raw/([^/]+)(/.*)?$') {
        $suffix = if ($Matches[4]) { $Matches[4] } else { '' }
        return ('https://raw.githubusercontent.com/{0}/{1}/{2}{3}' -f $Matches[1], $Matches[2], $Matches[3], $suffix).TrimEnd('/')
    }
    try {
        $uri = [uri]$text
        $builder = [System.UriBuilder]$uri
        $builder.Host = $uri.Host.ToLowerInvariant()
        $builder.Path = $uri.AbsolutePath.TrimEnd('/')
        return $builder.Uri.AbsoluteUri.TrimEnd('/')
    } catch {
        return $text.TrimEnd('/')
    }
}

function Invoke-GhApi {
    param([string]$Path)
    $raw = gh api $Path --paginate
    if ($LASTEXITCODE -ne 0) {
        throw "gh api $Path failed with exit code $LASTEXITCODE"
    }
    return $raw | ConvertFrom-Json
}

function Get-HttpErrorLabel {
    param([Parameter(Mandatory)]$ErrorRecord)
    $response = $ErrorRecord.Exception.Response
    if ($response -and $response.StatusCode) {
        return ("{0}{1}" -f [int]$response.StatusCode, $response.StatusCode.ToString())
    }
    return "RequestError"
}

function Get-LatestRelease {
    param($Releases, [bool]$Prerelease)
    $filtered = @($Releases | Where-Object { -not $_.draft -and $_.prerelease -eq $Prerelease })
    if ($filtered.Count -eq 0) { return $null }
    return $filtered | Sort-Object -Property published_at -Descending | Select-Object -First 1
}

function Get-AssetUrl {
    param($Release, [string]$Pattern)
    $asset = $Release.assets | Where-Object { $_.name -like $Pattern } | Select-Object -First 1
    if (-not $asset) { return $null }
    return $asset.browser_download_url
}

function Get-ManifestFromRelease {
    param($Release, [string]$InternalName)
    $url = Get-AssetUrl -Release $Release -Pattern "$InternalName.json"
    if (-not $url) {
        Write-Warning "Release $($Release.tag_name) has no '$InternalName.json' asset — skipping."
        return $null
    }
    $tmp = New-TemporaryFile
    try {
        Invoke-WebRequest -Uri $url -OutFile $tmp.FullName -UseBasicParsing -ErrorAction Stop 2>$null
        return Get-Content $tmp.FullName -Raw | ConvertFrom-Json
    } finally {
        Remove-Item $tmp.FullName -ErrorAction SilentlyContinue
    }
}

function Get-CumulativeDownloads {
    param($Releases)
    $sum = 0
    foreach ($r in $Releases) {
        if ($r.draft) { continue }
        foreach ($a in $r.assets) {
            if ($a.name -like '*.zip') { $sum += $a.download_count }
        }
    }
    return $sum
}

# =============================================================================
# Snapshot cache for badly-formatted upstream entries
# =============================================================================
#
# Purpose
# -------
# Some upstream pluginmaster entries omit DalamudApiLevel /
# TestingDalamudApiLevel. When we hit one we have to download the linked zip
# and read the level out of the embedded <InternalName>.json. Every zip GET
# counts toward the upstream release's download_count — without a cache, each
# workflow run would inflate that counter, the next run would see the new
# value, and a "refresh" PR would open every cycle for no real reason.
#
# The cache exists for that single purpose: avoid unnecessary zip downloads.
# Nothing else. It does not mirror upstream data, it is not a backup of the
# pluginmaster, it doesn't store anything we'd serve to consumers.
#
# Layers
# ------
#   * $script:ZipApiLevelCache — per-run dedup, keyed by URL.
#   * $script:Snapshot         — durable cross-run cache (one entry per
#                                plugin, keyed by InternalName), persisted
#                                to cache/snapshot.json.
#
# Snapshot value schema (per plugin):
#   { InternalName, AssemblyVersion, DalamudApiLevel,
#                   TestingAssemblyVersion, TestingDalamudApiLevel }
#
# Resolve priority per channel (prod and testing run independently):
#   1. Upstream entry has the level                  → use it, no cache touch
#   2. Snapshot has matching AssemblyVersion + level → use it (snapshot hit)
#   3. Download the zip                              → use, store in snapshot
#
# AssemblyVersion mismatch between cache and upstream invalidates the cached
# level for that channel and falls through to steps 1/3 — which is why a
# version bump doesn't automatically cause a zip download (upstream may have
# fixed its formatting between releases).
#
# Per-channel write/cleanup rules
# -------------------------------
# Cache fields are stored/dropped per channel, never all-or-nothing:
#   * channel resolved via fallback this run     → its fields are stored
#   * channel where upstream provides the level  → its fields drop to null
#   * channel that doesn't exist on this plugin  → its fields stay null
# When both channels end up null the whole entry is removed.
#
# Edge case matrix (one row per plugin shape we've thought about):
#
#   Plugin shape                              | Outcome
#   ------------------------------------------|----------------------------------
#   prod-only, upstream broken                | cache holds prod fields
#   prod-only, upstream fixed                 | cache entry deleted
#   testing-only fresh plugin, upstream broken| cache holds testing fields
#   testing-only fresh plugin, upstream fixed | cache entry deleted
#   both channels broken                      | cache holds both
#   both channels, only prod fixed            | cache holds testing only
#   both channels, only testing fixed         | cache holds prod only
#   both channels fully fixed                 | cache entry deleted
#   AV bumped on a channel, level missing     | cache ignored, fresh resolve
#   AV bumped, upstream now provides level    | cache ignored, used directly
#   testing channel newly added (broken)      | cache gains testing fields
#   testing channel removed by upstream       | cache testing fields drop
#   zip download failed                       | level stays null, not cached
#                                             | (no "failure cache")
#
# Counters surfaced in the orchestrator summary:
#   $script:SnapshotHits       - resolves served from snapshot
#   $script:ZipDownloads       - actual HTTP fetches
#   $script:ZipFallbackRescued - entries kept that would have been filtered
#                                otherwise
# =============================================================================
$script:ZipApiLevelCache = @{}
$script:ZipFallbackRescued = 0
$script:SnapshotHits = 0
$script:ZipDownloads = 0
$script:ZipReports = @()
$script:SnapshotSeen = @{}
$script:ReportSources = @()
$script:ReportDeduplication = @()
$script:ReportApiResolution = @()
$script:ApiResolutionSeen = @{}

$script:Snapshot = @{}

function Initialize-Snapshot {
    $script:Snapshot = @{}
    if (Test-Path $SnapshotPath) {
        try {
            $loaded = Get-Content $SnapshotPath -Raw | ConvertFrom-Json -AsHashtable
            if ($loaded) {
                $legacy = @($loaded.GetEnumerator() | Where-Object {
                    $v = $_.Value
                    $v -is [System.Collections.IDictionary] -and
                    (-not $v.Contains('DownloadUrl') -or -not $v.Contains('TestingDownloadUrl'))
                }).Count -gt 0
                if ($legacy) {
                    Write-Warning "Legacy snapshot schema detected; resetting snapshot cache once."
                    $script:Snapshot = @{}
                } else {
                    $script:Snapshot = $loaded
                }
            }
        } catch {
            Write-Warning "Failed to parse snapshot at $SnapshotPath — starting fresh. $($_.Exception.Message)"
        }
    }
}

function Save-Snapshot {
    # Create the cache dir on demand — fresh clones / first runs after a
    # rename won't have it yet.
    $parent = Split-Path $SnapshotPath -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    # Sort by InternalName for stable, diff-friendly output across runs.
    $sorted = [ordered]@{}
    foreach ($k in ($script:Snapshot.Keys | Sort-Object)) { $sorted[$k] = $script:Snapshot[$k] }
    ($sorted | ConvertTo-Json -Depth 5) + "`n" | Set-Content -Path $SnapshotPath -Encoding UTF8 -NoNewline
}

function Prune-Snapshot {
    # Remove entries for plugins that no longer occur in any current source.
    # Resolve-EntryApiLevels already removes channels that became complete in
    # repo metadata; this pass handles plugins removed entirely from sources.
    foreach ($key in @($script:Snapshot.Keys)) {
        if (-not $script:SnapshotSeen.ContainsKey([string]$key)) {
            $script:Snapshot.Remove($key) | Out-Null
        }
    }
}

function Get-ZipManifestApiLevel {
    # Pure: download the zip, read DalamudApiLevel from the embedded
    # manifest, return it (or $null on any failure). All caching happens at
    # the caller (Resolve-EntryApiLevels) — this function just does the I/O.
    # The URL-keyed in-process map is the one piece of dedup that lives here,
    # to cover the (rare) case of two entries pointing at the same zip in
    # one run.
    param(
        [string]$Url,
        [string]$InternalName,
        [string]$Channel = '',
        [string]$Version = '',
        [string]$Missing = 'API',
        [string]$SourceUrl = '',
        [switch]$IncludeVersion
    )
    if (-not $Url -or -not $InternalName) { return $null }
    if ($script:ZipApiLevelCache.ContainsKey($Url)) {
        $cachedResult = $script:ZipApiLevelCache[$Url]
        if ($IncludeVersion -and $cachedResult -isnot [System.Collections.IDictionary] -and $cachedResult.PSObject.Properties['Api']) { return $cachedResult }
        if (-not $IncludeVersion) { return $cachedResult }
    }

    $script:ZipDownloads++
    $result = $null
    $resultVersion = $null
    $status = "DOWNLOAD_ERROR"
    $tmp = $null
    try {
        $tmp = New-TemporaryFile
        $probe = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -TimeoutSec 30 -SkipHttpErrorCheck
        if ([int]$probe.StatusCode -lt 200 -or [int]$probe.StatusCode -ge 300) {
            $statusText = if ($probe.StatusDescription) { [string]$probe.StatusDescription } else { "HTTP" }
            $status = ("{0}{1}" -f [int]$probe.StatusCode, ($statusText -replace '[^A-Za-z0-9]', ''))
            $script:ZipApiLevelCache[$Url] = $null
            $script:ZipReports += [pscustomobject]@{ Plugin = $InternalName; Channel = $Channel; Version = ''; Missing = $Missing; SourceUrl = $SourceUrl; Status = $status; Api = "-"; Url = $Url; Resolution = 'FRESH' }
            $failure = [pscustomobject]@{ Api = $null; Version = $null; Status = $status }
            $script:ZipApiLevelCache[$Url] = $failure
            if ($IncludeVersion) { return $failure }
            return $null
        }
        Invoke-WebRequest -Uri $Url -OutFile $tmp.FullName -UseBasicParsing -TimeoutSec 30 -SkipHttpErrorCheck
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        $zip = [System.IO.Compression.ZipFile]::OpenRead($tmp.FullName)
        try {
            $entry = $zip.Entries | Where-Object { $_.Name -ieq "$InternalName.json" } | Select-Object -First 1
            if ($entry) {
                $reader = New-Object System.IO.StreamReader($entry.Open())
                try {
                    try { $manifest = $reader.ReadToEnd() | ConvertFrom-Json } catch { $manifest = $null; $status = "PARSE_ERROR" }
                    if ($manifest -and $manifest.AssemblyVersion) { $resultVersion = [string]$manifest.AssemblyVersion }
                    if ($manifest -and $null -ne $manifest.DalamudApiLevel) {
                        $result = [int]$manifest.DalamudApiLevel
                        $status = "OK"
                    } elseif ($status -ne "PARSE_ERROR") { $status = "API_MISSING" }
                } finally { $reader.Dispose() }
            } else {
                $status = "API_MISSING"
            }
        } finally { $zip.Dispose() }
    } catch {
        Write-Verbose "Zip fallback failed for $Url ($InternalName): $($_.Exception.Message)"
    } finally {
        if ($tmp) { Remove-Item $tmp.FullName -ErrorAction SilentlyContinue }
    }
    $script:ZipReports += [pscustomobject]@{ Plugin = $InternalName; Channel = $Channel; Version = if ($resultVersion) { $resultVersion } else { '' }; Missing = $Missing; SourceUrl = $SourceUrl; Status = $status; Api = if ($null -ne $result) { $result } else { "-" }; Url = $Url; Resolution = 'FRESH' }
    $metadata = [pscustomobject]@{ Api = $result; Version = $resultVersion; Status = $status }
    $script:ZipApiLevelCache[$Url] = $metadata
    if ($IncludeVersion) { return $metadata }
    return $result
}

function Resolve-EntryApiLevels {
    # Resolves DalamudApiLevel + TestingDalamudApiLevel for one upstream
    # entry, falling back to the snapshot cache and then to the zip
    # manifest. Full design notes (priority order, per-channel write rules,
    # edge case matrix) live in the snapshot-cache header block above.
    param($Entry)
    if (-not $Entry -or -not $Entry.InternalName) {
        return [pscustomobject]@{ DalamudApiLevel = $null; TestingDalamudApiLevel = $null }
    }
    $script:SnapshotSeen[[string]$Entry.InternalName] = $true
    $sourceUrl = if ($Entry.__ReportSourceUrl) { [string]$Entry.__ReportSourceUrl } else { [string]$Entry.RepoUrl }
    $cached  = $script:Snapshot[$Entry.InternalName]
    $prodAv  = if ($Entry.AssemblyVersion)        { [string]$Entry.AssemblyVersion }        else { $null }
    $prodUrl = if ($Entry.DownloadLinkInstall) { [string]$Entry.DownloadLinkInstall } else { [string]$Entry.DownloadLinkUpdate }
    $prodLvl = $Entry.DalamudApiLevel
    $testAv  = if ($Entry.TestingAssemblyVersion) { [string]$Entry.TestingAssemblyVersion } else { $null }
    $testUrl = [string]$Entry.DownloadLinkTesting
    $testLvl = $Entry.TestingDalamudApiLevel

    $prodFromFallback = $false
    $testFromFallback = $false
    $prodZipVersion = $null
    $testZipVersion = $null
    $prodSource = if ($null -ne $prodLvl) { 'repo' } else { 'unresolved' }
    $testSource = if ($null -ne $testLvl) { 'repo' } else { 'unresolved' }

    if (($null -eq $prodLvl -or -not $prodAv) -and $prodUrl) {
        $missingProd = @(); if (-not $prodAv) { $missingProd += 'VERSION' }; if ($null -eq $prodLvl) { $missingProd += 'API' }; $missingProd = $missingProd -join ' + '
        if ($cached -and ((($prodAv -and [string]$cached.AssemblyVersion -eq $prodAv) -or (-not $prodAv -and $cached.AssemblyVersion))) -and ([string]$cached.DownloadUrl -eq $prodUrl) -and ($null -ne $cached.DalamudApiLevel)) {
            $prodLvl = [int]$cached.DalamudApiLevel
            if (-not $prodAv -and $cached.AssemblyVersion) { $prodAv = [string]$cached.AssemblyVersion }
            $script:SnapshotHits++
            $prodSource = 'zip (cached)'
            $script:ZipReports += [pscustomobject]@{ Plugin = $Entry.InternalName; Channel = 'Stable'; Version = if ($cached.AssemblyVersionFromZip) { [string]$cached.AssemblyVersionFromZip } else { '' }; Missing = $missingProd; SourceUrl = $sourceUrl; Status = 'CACHE'; Api = $prodLvl; Url = $prodUrl; Resolution = 'CACHE' }
            Write-Host ("    [cache] {0} prod {1} api={2}" -f $Entry.InternalName, $prodAv, $prodLvl)
        } else {
            $prodMeta = Get-ZipManifestApiLevel -Url $prodUrl -InternalName $Entry.InternalName -Channel 'Stable' -Version $prodAv -Missing $missingProd -SourceUrl $sourceUrl -IncludeVersion
            $prodLvl = $prodMeta.Api
            if ($prodMeta.Version) { $prodZipVersion = [string]$prodMeta.Version; if (-not $prodAv) { $prodAv = $prodZipVersion } }
            if ($null -ne $prodLvl) {
                $script:ZipFallbackRescued++
                $prodSource = if ($Entry.DalamudApiLevel -ne $null) { 'repo + zip' } else { 'zip' }
                Write-Host ("    [zip]   {0} prod {1} api={2}" -f $Entry.InternalName, $prodAv, $prodLvl)
            } else {
            }
        }
        $prodFromFallback = $true
    }

    # Testing is optional. Only resolve it when the current repository entry
    # still advertises a testing channel; stale testing snapshot data must not
    # resurrect a channel that upstream removed.
    if (($null -eq $testLvl -or -not $testAv) -and ($testAv -or $testUrl)) {
        $missingTest = @(); if (-not $testAv) { $missingTest += 'VERSION' }; if ($null -eq $testLvl) { $missingTest += 'API' }; $missingTest = $missingTest -join ' + '
        if ($cached -and ((($testAv -and [string]$cached.TestingAssemblyVersion -eq $testAv) -or (-not $testAv -and $cached.TestingAssemblyVersion))) -and ([string]$cached.TestingDownloadUrl -eq $testUrl) -and ($null -ne $cached.TestingDalamudApiLevel)) {
            $testLvl = [int]$cached.TestingDalamudApiLevel
            if (-not $testAv -and $cached.TestingAssemblyVersion) { $testAv = [string]$cached.TestingAssemblyVersion }
            $script:SnapshotHits++
            $testSource = 'zip (cached)'
            $script:ZipReports += [pscustomobject]@{ Plugin = $Entry.InternalName; Channel = 'Testing'; Version = if ($cached.TestingAssemblyVersionFromZip) { [string]$cached.TestingAssemblyVersionFromZip } else { '' }; Missing = $missingTest; SourceUrl = $sourceUrl; Status = 'CACHE'; Api = $testLvl; Url = $testUrl; Resolution = 'CACHE' }
            Write-Host ("    [cache] {0} test {1} api={2}" -f $Entry.InternalName, $testAv, $testLvl)
        } else {
            $testMeta = Get-ZipManifestApiLevel -Url $testUrl -InternalName $Entry.InternalName -Channel 'Testing' -Version $testAv -Missing $missingTest -SourceUrl $sourceUrl -IncludeVersion
            $testLvl = $testMeta.Api
            if ($testMeta.Version) { $testZipVersion = [string]$testMeta.Version; if (-not $testAv) { $testAv = $testZipVersion } }
            if ($null -ne $testLvl) {
                $script:ZipFallbackRescued++
                $testSource = if ($Entry.TestingDalamudApiLevel -ne $null) { 'repo + zip' } else { 'zip' }
                Write-Host ("    [zip]   {0} test {1} api={2}" -f $Entry.InternalName, $testAv, $testLvl)
            } else {
            }
        }
        $testFromFallback = $true
    }

    # Per-channel decision: each channel's cache fields are kept only when
    # we actually needed the fallback path to resolve that channel. Upstream
    # providing the level directly (or the channel not existing at all) is
    # enough to drop just that channel's cache — independent of the other.
    # The cache exists purely to avoid re-downloading zips, so any channel
    # that no longer needs a zip lookup has no reason to stay cached.
    $keepProd = $prodFromFallback -and ($null -ne $prodLvl)
    $keepTest = $testFromFallback -and ($null -ne $testLvl)

    if ($keepProd -or $keepTest) {
        $script:Snapshot[$Entry.InternalName] = [ordered]@{
            InternalName           = $Entry.InternalName
            AssemblyVersion        = if ($keepProd) { $prodAv }       else { $null }
            DalamudApiLevel        = if ($keepProd) { [int]$prodLvl } else { $null }
            DownloadUrl            = if ($keepProd) { $prodUrl }      else { $null }
            AssemblyVersionFromZip = if ($keepProd) { $prodZipVersion } else { $null }
            TestingAssemblyVersion = if ($keepTest) { $testAv }       else { $null }
            TestingDalamudApiLevel = if ($keepTest) { [int]$testLvl } else { $null }
            TestingDownloadUrl     = if ($keepTest) { $testUrl }      else { $null }
            TestingAssemblyVersionFromZip = if ($keepTest) { $testZipVersion } else { $null }
        }
    } elseif ($cached) {
        $script:Snapshot.Remove($Entry.InternalName) | Out-Null
    }

    return [pscustomobject]@{
        DalamudApiLevel        = $prodLvl
        TestingDalamudApiLevel = $testLvl
        StableSource           = $prodSource
        TestingSource          = $testSource
        StableVersion          = $prodAv
        TestingVersion         = $testAv
    }
}

function Test-MeetsApi {
    # An entry passes if either the stable OR the testing channel meets its
    # respective minimum API level. This way a plugin whose stable build is
    # behind but whose testing build keeps up doesn't get dropped from
    # testing-eligible scopes. Resolve-EntryApiLevels handles the
    # snapshot/zip fallback for missing levels — see that function for the
    # full lookup order.
    param($Entry)
    if (-not $Entry) { return $false }
    $resolved = Resolve-EntryApiLevels $Entry
    $reportKey = "{0}|{1}|{2}" -f $Entry.InternalName, $Entry.AssemblyVersion, $Entry.TestingAssemblyVersion
    if (-not $script:ApiResolutionSeen.ContainsKey($reportKey)) {
        $script:ApiResolutionSeen[$reportKey] = $true
        $prodUrl = if ($Entry.DownloadLinkInstall) { [string]$Entry.DownloadLinkInstall } else { [string]$Entry.DownloadLinkUpdate }
        $testUrl = [string]$Entry.DownloadLinkTesting
        $prodSource = [string]$resolved.StableSource
        $testSource = [string]$resolved.TestingSource
        $prodZip = @($script:ZipReports | Where-Object Url -eq $prodUrl | Select-Object -Last 1).Status
        $testZip = @($script:ZipReports | Where-Object Url -eq $testUrl | Select-Object -Last 1).Status
        $script:ReportApiResolution += [pscustomobject]@{
            Plugin = $Entry.InternalName
            SourceUrl = if ($Entry.__ReportSourceUrl) { $Entry.__ReportSourceUrl } else { $Entry.RepoUrl }
            StableVersion = if ($resolved.StableVersion) { [string]$resolved.StableVersion } elseif ($Entry.AssemblyVersion) { [string]$Entry.AssemblyVersion } else { $null }
            TestingVersion = if ($resolved.TestingVersion) { [string]$resolved.TestingVersion } elseif ($Entry.TestingAssemblyVersion) { [string]$Entry.TestingAssemblyVersion } else { $null }
            StableApi = $resolved.DalamudApiLevel; StableSource = $prodSource; StableZipStatus = if ($prodSource -like 'zip*') { $prodZip } else { '' }
            TestingApi = $resolved.TestingDalamudApiLevel; TestingSource = $testSource; TestingZipStatus = if ($testSource -like 'zip*') { $testZip } else { '' }
        }
    }
    $prodOk = $false
    $testOk = $false
    if ($null -ne $resolved.DalamudApiLevel) {
        try { $prodOk = ([int]$resolved.DalamudApiLevel) -ge $MinDalamudApiLevel } catch {}
    }
    if ($null -ne $resolved.TestingDalamudApiLevel) {
        try { $testOk = ([int]$resolved.TestingDalamudApiLevel) -ge $MinTestingDalamudApiLevel } catch {}
    }
    return ($prodOk -or $testOk)
}

function Warn-OnVersionMismatch {
    # Flags an entry whose advertised version disagrees with the release tag its
    # download link points at.
    #
    # Dalamud decides whether an update exists by comparing the AssemblyVersion
    # here against the installed assembly. When the two disagree the failure is
    # silent and nasty: pluginmaster looks healthy, the link points at the new
    # zip, and yet nobody is offered the update because the version says they
    # already have it. PlayerNexusTracker v0.2.0 shipped exactly that way — the
    # tag said v0.2.0, the manifest said 0.1.2.0.
    #
    # A warning rather than an error on purpose: external plugins are not ours to
    # gate, and plenty of upstreams version their assemblies independently of
    # their tags. Anything whose tag is not a plain version is skipped instead of
    # guessed at.
    param(
        [string] $InternalName,
        [string] $Label,
        [string] $Url,
        [string] $AssemblyVersion
    )
    if ([string]::IsNullOrWhiteSpace($Url) -or [string]::IsNullOrWhiteSpace($AssemblyVersion)) { return }
    if ($Url -notmatch '/releases/download/([^/]+)/') { return }

    $tag = $Matches[1]
    $numeric = ($tag.TrimStart('v', 'V') -split '-')[0]
    if ($numeric -notmatch '^\d+\.\d+(\.\d+)?$') { return }

    $av = $null; $tv = $null
    try { $av = [version]$AssemblyVersion } catch { return }
    try { $tv = [version]$numeric } catch { return }

    # Compare only the components the tag actually states; AssemblyVersion
    # carries a fourth (revision) part that no tag expresses.
    $mismatch = ($av.Major -ne $tv.Major) -or ($av.Minor -ne $tv.Minor)
    if (-not $mismatch -and $tv.Build -ge 0) {
        $mismatch = ([Math]::Max($av.Build, 0) -ne $tv.Build)
    }
    if ($mismatch) {
        Write-Host ("::warning::{0}: {1} is {2} but its download link points at tag {3}. Dalamud compares that version against the installed plugin, so users already on {2} will not be offered this release." -f `
            $InternalName, $Label, $AssemblyVersion, $tag)
    }
}

function Collect-NexusPool {
    param([Parameter(Mandatory)]$Yaml)
    $entries = @()
    $filtered = 0
    $count = 0
    foreach ($plugin in $Yaml.plugins) {
        $name = $plugin.internalName
        $repo = $plugin.repo
        $iconPath = $plugin.icon
        $iconBranch = if ([string]::IsNullOrWhiteSpace([string]$plugin.iconBranch)) { 'main' } else { [string]$plugin.iconBranch }

        $allReleases = Invoke-GhApi "repos/$repo/releases"
        $stable = Get-LatestRelease -Releases $allReleases -Prerelease $false
        $testing = Get-LatestRelease -Releases $allReleases -Prerelease $true

        if (-not $stable -and -not $testing) {
            Write-Warning "No releases for $name — skipping."
            continue
        }
        if ($testing -and $stable) {
            $tDate = [DateTime]::Parse($testing.published_at)
            $sDate = [DateTime]::Parse($stable.published_at)
            if ($tDate -le $sDate) { $testing = $null }
        }
        $isTestingExclusive = ($null -eq $stable -and $null -ne $testing)
        $primaryRelease = if ($stable) { $stable } else { $testing }
        $primaryManifest = Get-ManifestFromRelease -Release $primaryRelease -InternalName $name
        if (-not $primaryManifest) { continue }

        # Keep Dalamud's in-game changelog useful: GitHub's generated body also
        # contains a full comparison and expanded internal dependency notes.
        $releaseChangelog = [string]$primaryRelease.body
        if (-not [string]::IsNullOrWhiteSpace($releaseChangelog)) {
            $separator = [regex]::Match($releaseChangelog, '(?m)^\s*---\s*$')
            if ($separator.Success) {
                $releaseChangelog = $releaseChangelog.Substring(0, $separator.Index)
            }
            $fullChangelog = $releaseChangelog.IndexOf('**Full Changelog**', [StringComparison]::Ordinal)
            if ($fullChangelog -ge 0) {
                $releaseChangelog = $releaseChangelog.Substring(0, $fullChangelog)
            }
            $releaseChangelog = [regex]::Replace(
                $releaseChangelog,
                '(?m)^\*\s+(?:chore\(deps\)|build\(deps\)|Bump |Revert |ci:).*(?:\r?\n|$)',
                '')
            $releaseChangelog = $releaseChangelog.Trim()
            if ($releaseChangelog.Length -gt 4000) {
                $releaseChangelog = $releaseChangelog.Substring(0, 3997).TrimEnd() + '...'
            }
        }

        $entry = [ordered]@{
            Author = $primaryManifest.Author
            Name = $primaryManifest.Name
            InternalName = $primaryManifest.InternalName
            Description = $primaryManifest.Description
            Punchline = $primaryManifest.Punchline
            Tags = $primaryManifest.Tags
            ApplicableVersion = $primaryManifest.ApplicableVersion
            DalamudApiLevel = $primaryManifest.DalamudApiLevel
            AssemblyVersion = $primaryManifest.AssemblyVersion
            RepoUrl = "https://github.com/$repo"
            IconUrl = "https://raw.githubusercontent.com/$repo/$iconBranch/$iconPath"
            AcceptsFeedback = if ($null -ne $primaryManifest.AcceptsFeedback) { $primaryManifest.AcceptsFeedback } else { $true }
            FeedbackMessage = $primaryManifest.FeedbackMessage
            # GitHub creates the release notes after the plugin artifact is
            # published. Use their compact first section; retain a manifest
            # changelog as a fallback for older releases.
            Changelog = if (-not [string]::IsNullOrWhiteSpace($releaseChangelog)) {
                $releaseChangelog
            } else {
                $primaryManifest.Changelog
            }
            IsHide = $false
            IsTestingExclusive = $isTestingExclusive
            LastUpdate = [DateTimeOffset]::Parse($primaryRelease.published_at).ToUnixTimeSeconds()
            DownloadCount = Get-CumulativeDownloads $allReleases
        }
        if ($stable) {
            $stableZip = Get-AssetUrl -Release $stable -Pattern "*.zip"
            $entry.DownloadLinkInstall = $stableZip
            $entry.DownloadLinkUpdate = $stableZip
            if (-not $testing) {
                $entry.DownloadLinkTesting = $stableZip
                $entry.TestingAssemblyVersion = $primaryManifest.AssemblyVersion
                $entry.TestingDalamudApiLevel = $primaryManifest.DalamudApiLevel
            }
        }
        if ($testing) {
            $testingManifest = Get-ManifestFromRelease -Release $testing -InternalName $name
            $testingZip = Get-AssetUrl -Release $testing -Pattern "*.zip"
            if ($testingManifest -and $testingZip) {
                $entry.DownloadLinkTesting = $testingZip
                $entry.TestingAssemblyVersion = $testingManifest.AssemblyVersion
                $entry.TestingDalamudApiLevel = $testingManifest.DalamudApiLevel
            }
        }
        if ($isTestingExclusive) {
            $testingZip = Get-AssetUrl -Release $testing -Pattern "*.zip"
            $entry.DownloadLinkInstall = $testingZip
            $entry.DownloadLinkUpdate = $testingZip
        }

        $obj = [pscustomobject]$entry
        if (-not (Test-MeetsApi $obj)) { $filtered++; continue }
        Warn-OnVersionMismatch -InternalName $name -Label "AssemblyVersion" `
            -Url $entry.DownloadLinkInstall -AssemblyVersion $entry.AssemblyVersion
        Warn-OnVersionMismatch -InternalName $name -Label "TestingAssemblyVersion" `
            -Url $entry.DownloadLinkTesting -AssemblyVersion $entry.TestingAssemblyVersion
        $entries += $obj
        Write-Host ("  -> {0} ({1})" -f $name, $entry.AssemblyVersion)
        $count++
    }
    if ($count -eq 0) { Write-Host "  (none)" }
    if ($filtered -gt 0) { Write-Host ("  ($filtered ignored — both API levels below thresholds ($MinDalamudApiLevel / $MinTestingDalamudApiLevel))") }
    return @{ entries = $entries; filtered = $filtered }
}

function Collect-ExternalPluginPool {
    param([Parameter(Mandatory)]$Yaml)
    # Official Dalamud plugins must never be re-published through this
    # repository. The official PluginMaster is used only as the deny-list in
    # build-pluginmaster.ps1 for filtering third-party feeds.
    if ($Yaml.externalPlugins -and @($Yaml.externalPlugins).Count -gt 0) {
        Write-Warning "external-plugins.yml entries are disabled: official Dalamud plugins are not imported or re-published."
    } else {
        Write-Host "  (official plugin imports disabled)"
    }
    return @{ entries = @(); filtered = 0 }
}

function Test-IsOriginalUpstream {
    # Heuristic tiebreaker: when the source URL we're fetching from sits on
    # the same host as the plugin's own RepoUrl, we treat that source as the
    # plugin's original upstream and prefer it over aggregator-style mirrors.
    param([string]$SourceUrl, $Entry)
    if (-not $Entry.RepoUrl -or -not $SourceUrl) { return $false }
    try {
        $source = [uri]$SourceUrl
        $repo = [uri]$Entry.RepoUrl
        if ($source.Host -ne $repo.Host) { return $false }
        $sourceParts = @($source.AbsolutePath.Trim('/') -split '/')
        $repoParts = @($repo.AbsolutePath.Trim('/') -split '/')
        return ($sourceParts.Count -ge 2 -and $repoParts.Count -ge 2 -and
            $sourceParts[0].Equals($repoParts[0], [StringComparison]::OrdinalIgnoreCase) -and
            $sourceParts[1].Equals($repoParts[1], [StringComparison]::OrdinalIgnoreCase))
    } catch { return $false }
}

function Test-IsAuthorUpstream {
    param([string]$SourceUrl, $Entry)
    if (-not $Entry.Author -or -not $SourceUrl) { return $false }
    try {
        $uri = [uri]$SourceUrl
        $parts = @($uri.AbsolutePath.Trim('/') -split '/')
        if ($parts.Count -lt 1 -or -not $parts[0]) { return $false }
        $owner = ($parts[0] -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
        if (-not $owner) { return $false }
        $authors = [string]$Entry.Author -split '[,;&/|]|\band\b'
        foreach ($authorValue in $authors) {
            $author = ($authorValue -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
            if ($author -and $author -notin @('unknown','anonymous') -and $owner -eq $author) { return $true }
        }
        return $false
    } catch { return $false }
}

function Test-IsPuniSource {
    param([string]$SourceUrl)
    try {
        $hostName = ([uri]$SourceUrl).Host.ToLowerInvariant()
        return ($hostName -eq 'puni.sh' -or $hostName.EndsWith('.puni.sh'))
    } catch { return $false }
}

function Test-IsPuniAuthor {
    param([string]$SourceUrl, $Entry)
    if (-not (Test-IsPuniSource $SourceUrl) -or -not $Entry.Author) { return $false }
    try {
        $uri = [uri]$SourceUrl
        $match = [regex]::Match($uri.AbsolutePath, '^/api/repository/([^/]+)$', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if (-not $match.Success) { return $false }
        $slug = ($match.Groups[1].Value -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
        $authors = [string]$Entry.Author -split '[,;&/|]|\band\b'
        foreach ($authorValue in $authors) {
            $author = ($authorValue -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
            if ($author -and $author -notin @('unknown','anonymous') -and $slug -eq $author) { return $true }
        }
    } catch { return $false }
    return $false
}

function Select-RepoWinners {
    # Cross-repo dedup for external-repos pools: pick one winner per
    # InternalName so we never merge fields from multiple sources.
    #
    # Winner priority:
    #   1. highest effective version (max of AssemblyVersion / TestingAssemblyVersion)
    #   2. candidate whose source URL host matches its RepoUrl host
    #      (the plugin's own upstream beats third-party mirrors)
    #   3. first wins (input order)
    #
    # Dropped candidates are logged for debuggability — you can see at a
    # glance which source got picked over which.
    param($Candidates)
    $byName = @{}
    foreach ($c in $Candidates) {
        $name = $c.entry.InternalName
        if (-not $name) { continue }
        if (-not $byName.ContainsKey($name)) { $byName[$name] = @() }
        $byName[$name] += $c
    }
    $winners = @()
    $duplicateReports = @()
    if (-not $script:RepoDedupHeaderWritten) {
        Write-Host ""
        Write-Host "=== Stage 2: Deduplicate repository candidates ==="
        $script:RepoDedupHeaderWritten = $true
    }
    foreach ($name in ($byName.Keys | Sort-Object)) {
        $group = $byName[$name]
        if ($group.Count -eq 1) {
            $winners += $group[0]
            continue
        }
        $scored = foreach ($c in $group) {
            [pscustomobject]@{
                cand   = $c
                eff    = Resolve-Version $c.entry
                puniAuthor = Test-IsPuniAuthor -SourceUrl $c.sourceUrl -Entry $c.entry
                puni   = Test-IsPuniSource -SourceUrl $c.sourceUrl
                origin = Test-IsOriginalUpstream -SourceUrl $c.sourceUrl -Entry $c.entry
                author = Test-IsAuthorUpstream -SourceUrl $c.sourceUrl -Entry $c.entry
                priority = if ($c.sourcePriority) { [int]$c.sourcePriority } else { 0 }
            }
        }
        $sorted = $scored | Sort-Object @{Expression={ $_.eff };    Descending=$true},
                                         @{Expression={ $_.puniAuthor }; Descending=$true},
                                         @{Expression={ $_.puni };       Descending=$true},
                                         @{Expression={ $_.origin }; Descending=$true},
                                         @{Expression={ $_.author }; Descending=$true},
                                         @{Expression={ $_.priority }; Descending=$true}
        $winner = $sorted[0]
        # The winner is still selected by version first. The displayed reason
        # is the strongest matching indicator, so useful provenance signals
        # are not hidden behind HIGHEST_VERSION.
        $winnerReason = if ($winner.puniAuthor) {
            'PUNI_AUTHOR_MATCH'
        } elseif ($winner.puni) {
            'PUNI_SOURCE'
        } elseif ($winner.author) {
            'AUTHOR_MATCH'
        } elseif ($winner.origin) {
            'UPSTREAM_MATCH'
        } elseif (@($sorted | Select-Object -Skip 1 | Where-Object { [string]$_.eff -eq [string]$winner.eff }).Count -eq 0) {
            'HIGHEST_VERSION'
        } else {
            'FIRST_INPUT'
        }
        $winners += $winner.cand
        $duplicateReports += [pscustomobject]@{
            Name = $name
            Winner = $winner
            WinnerReason = $winnerReason
            Candidates = @($sorted)
        }
    }
    foreach ($report in $duplicateReports) {
        $script:ReportDeduplication += [pscustomobject]@{
            Plugin = $report.Name
            Winner = [pscustomobject]@{ Version = [string]$report.Winner.eff; Url = [string]$report.Winner.cand.sourceUrl; Reason = $report.WinnerReason; SourcePriority = $report.Winner.priority; PuniAuthor = $report.Winner.puniAuthor; PuniSource = $report.Winner.puni; Upstream = $report.Winner.origin; AuthorMatch = $report.Winner.author }
            Candidates = @($report.Candidates | ForEach-Object {
                $candidateReason = if ($_ -eq $report.Winner) { $report.WinnerReason }
                    elseif ([string]$_.eff -lt [string]$report.Winner.eff) { 'LOWER_VERSION' }
                    elseif ($report.Winner.puniAuthor -and -not $_.puniAuthor) { 'PUNI_AUTHOR_LOST' }
                    elseif ($report.Winner.puni -and -not $_.puni) { 'PUNI_SOURCE_LOST' }
                    elseif ($report.Winner.origin -and -not $_.origin) { 'UPSTREAM_LOST' }
                    elseif ($report.Winner.author -and -not $_.author) { 'AUTHOR_LOST' }
                    else { 'FIRST_INPUT_LOST' }
                [pscustomobject]@{ Version = [string]$_.eff; Url = [string]$_.cand.sourceUrl; Status = if ($_ -eq $report.Winner) { 'WINNER' } else { 'DROP' }; Reason = $candidateReason; SourcePriority = $_.priority; PuniAuthor = $_.puniAuthor; PuniSource = $_.puni; Upstream = $_.origin; AuthorMatch = $_.author }
            })
        }
        Write-Host ""
        Write-Host ("  Plugin: {0}" -f $report.Name)
        Write-Host "    Status   Version       Source"
        Write-Host "    -------  ------------  ------"
        foreach ($candidate in $report.Candidates) {
            $status = if ($candidate -eq $report.Winner) { "WINNER" } else { "drop" }
            Write-Host ("    {0,-7}  v{1,-11}  {2}" -f $status, $candidate.eff, $candidate.cand.sourceUrl)
        }
    }
    return $winners
}

function Collect-RepoUrlsPool {
    # Three-phase collection for an `externalRepos:` source:
    #
    #   1. Fetch every URL, gather raw candidates (entry + sourceUrl)
    #   2. Remove official Dalamud plugins before any cross-repo dedup
    #   3. Cross-repo dedup by InternalName → one winner per plugin
    #      (see Select-RepoWinners for the rules)
    #   4. Filter winners via Test-MeetsApi
    #
    # Filtering + cache writes only happen in phase 3, so losing duplicates
    # never touch the snapshot. This stops the cache from being overwritten
    # by whichever source happened to be processed last.
    param(
        [Parameter(Mandatory)]$Yaml,
        [Parameter(Mandatory)][string]$SectionLabel,
        [System.Collections.Generic.HashSet[string]]$OfficialNames,
        [string]$OfficialSourceUrl,
        [int]$SourcePriority = 0
    )
    if (-not $Yaml.externalRepos) {
        Write-Host "  (none configured)"
        return @{ entries = @(); filtered = 0; unreachable = @(); reachable = @() }
    }

    $candidates = @()
    $unreachable = @()
    $reachable = @()
    $repoReports = @()
    $seenSourceUrls = @{}
    $logged = 0
    foreach ($url in $Yaml.externalRepos) {
        if (-not $url) { continue }
        $canonicalUrl = Get-CanonicalSourceUrl $url
        if ($seenSourceUrls.ContainsKey($canonicalUrl)) {
            continue
        }
        $seenSourceUrls[$canonicalUrl] = $url
        $logged++
        $feed = Invoke-RepoFeedRequest -Url $url
        $items = @($feed.Items)
        $feedStatus = [string]$feed.Status
        if (-not $feed.Reachable) {
            $cached = @(Load-SourceFeedCache $url)
            if ($cached.Count -gt 0) {
                $items = $cached
                $feedStatus = 'STALE_CACHE'
                $unreachable += $url
            } else {
                $repoReports += [pscustomobject]@{ Status = $feedStatus; Count = 0; Url = $url }
                $unreachable += $url
                Write-Host ("  {0} -> {1}" -f $feedStatus, $url)
                continue
            }
        } elseif ($items.Count -gt 0) {
            Save-SourceFeedCache $url $items
            $reachable += $url
        } else {
            $reachable += $url
        }
        if ($feedStatus -eq 'EMPTY' -and $items.Count -eq 0) {
            $repoReports += [pscustomobject]@{ Status = 'EMPTY'; Count = 0; Url = $url }
            continue
        }
        $hereCount = 0
        foreach ($e in $items) {
            if (-not ($e -and $e.InternalName)) { continue }
            if (-not $e.PSObject.Properties['__ReportSourceUrl']) {
                Add-Member -InputObject $e -NotePropertyName __ReportSourceUrl -NotePropertyValue $url
            } else { $e.__ReportSourceUrl = $url }
            if (-not $e.PSObject.Properties['__SourcePriority']) {
                Add-Member -InputObject $e -NotePropertyName __SourcePriority -NotePropertyValue $SourcePriority
            } else { $e.__SourcePriority = $SourcePriority }
            if (-not $e.PSObject.Properties['__SourcePuni']) {
                Add-Member -InputObject $e -NotePropertyName __SourcePuni -NotePropertyValue (Test-IsPuniSource $url)
            } else { $e.__SourcePuni = (Test-IsPuniSource $url) }
            if (-not $e.PSObject.Properties['__SourcePuniAuthor']) {
                Add-Member -InputObject $e -NotePropertyName __SourcePuniAuthor -NotePropertyValue (Test-IsPuniAuthor -SourceUrl $url -Entry $e)
            } else { $e.__SourcePuniAuthor = (Test-IsPuniAuthor -SourceUrl $url -Entry $e) }
            $candidates += @{ entry = $e; sourceUrl = $url; sourcePriority = $SourcePriority }
            $hereCount++
        }
        if ($hereCount -eq 0) {
            $repoReports += [pscustomobject]@{ Status = $feedStatus; Count = 0; Url = $url }
            # Empty repositories are valid reachable responses (for example
            # an intentionally empty Puni feed), not evidence that the URL is
            # offline. They must remain configured and must not accumulate
            # offline grace-run failures.
            $reachable += $url
        } else {
            $repoReports += [pscustomobject]@{ Status = $feedStatus; Count = $hereCount; Url = $url }
        }
    }
    if ($logged -eq 0) {
        Write-Host "  (none configured)"
    } else {
        Write-Host "  Source status:"
        Write-Host "    Status       Candidates  Source"
        Write-Host "    -----------  ----------  ------"
        foreach ($report in $repoReports) {
            $script:ReportSources += [pscustomobject]@{ Status = $report.Status; Count = $report.Count; Url = $report.Url }
            Write-Host ("    {0,-11}  {1,10}  {2}" -f $report.Status, $report.Count, $report.Url)
        }
    }

    # Exclude official Dalamud plugins before cross-repository deduplication.
    # They can never be published by this repository, so comparing them during
    # winner selection only creates work and can hide the useful exclusion
    # provenance in a later stage.
    if ($OfficialNames -and $OfficialNames.Count -gt 0) {
        $officialCandidates = @($candidates | Where-Object {
            $_.entry.InternalName -and $OfficialNames.Contains([string]$_.entry.InternalName)
        })
        foreach ($officialCandidate in $officialCandidates) {
            [void](Remove-OfficialEntries -Entries @($officialCandidate.entry) -SourceLabel $(if ($OfficialSourceUrl) { $OfficialSourceUrl } else { $SectionLabel }) -OfficialNames $OfficialNames)
        }
        $candidates = @($candidates | Where-Object {
            -not ($_.entry.InternalName -and $OfficialNames.Contains([string]$_.entry.InternalName))
        })
    }

    $winners = Select-RepoWinners $candidates

    Write-Host ""
    Write-Host "  === Stage 2b: Resolve versions and API levels ==="

    $entries = @()
    $filtered = 0
    $repoMissingFields = @{}
    foreach ($w in $winners) {
        $e = $w.entry
        # Some feeds publish a release-template value (for example
        # "{version}.0") instead of a real AssemblyVersion. Try to recover the
        # version from the released plugin DLL before the entry reaches any
        # generated output. This is deliberately limited to GitHub release
        # zips and remains protected by Write-Pluginmaster's final validator.
        try { [void]([System.Version]$e.AssemblyVersion) }
        catch {
            $repoMatch = [regex]::Match([string]$e.RepoUrl, 'github\.com/([^/]+)/([^/#]+)')
            $tag = $null
            if ($repoMatch.Success) {
                try {
                    $release = Invoke-RestMethod -Uri ("https://api.github.com/repos/{0}/{1}/releases/latest" -f $repoMatch.Groups[1].Value, $repoMatch.Groups[2].Value) -Headers @{ 'User-Agent' = 'DalamudRepoGenerator' } -TimeoutSec 20 -ErrorAction Stop 2>$null
                    $tag = [string]$release.tag_name
                } catch { Write-Warning ("Could not resolve latest release for {0}: {1}" -f $e.InternalName, $_.Exception.Message) }
            }
            if ($tag) {
                $download = [string]$e.DownloadLinkInstall -replace '\{version\}', $tag -replace '\{tag\}', $tag
                try {
                    $tmpZip = New-TemporaryFile
                    $probe = Invoke-WebRequest -Uri $download -Method Head -UseBasicParsing -TimeoutSec 30 -SkipHttpErrorCheck
                    if ([int]$probe.StatusCode -lt 200 -or [int]$probe.StatusCode -ge 300) {
                        $statusText = if ($probe.StatusDescription) { [string]$probe.StatusDescription } else { "HTTP" }
                        Write-Host ("    {0} -> {1}" -f ("{0}{1}" -f [int]$probe.StatusCode, ($statusText -replace '[^A-Za-z0-9]', '')), $download)
                        throw "HTTP $([int]$probe.StatusCode)"
                    }
                    Invoke-WebRequest -Uri $download -OutFile $tmpZip.FullName -UseBasicParsing -TimeoutSec 30 -SkipHttpErrorCheck
                    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
                    Expand-Archive -LiteralPath $tmpZip.FullName -DestinationPath $tmpDir
                    $dll = Get-ChildItem -LiteralPath $tmpDir -Recurse -Filter ([string]$e.InternalName + '.dll') | Select-Object -First 1
                    if (-not $dll) { $dll = Get-ChildItem -LiteralPath $tmpDir -Recurse -Filter '*.dll' | Select-Object -First 1 }
                    if ($dll) {
                        $e.AssemblyVersion = ([System.Reflection.AssemblyName]::GetAssemblyName($dll.FullName).Version.ToString())
                        foreach ($field in 'DownloadLinkInstall','DownloadLinkUpdate','DownloadLinkTesting') {
                            if ($e.$field) { $e.$field = ([string]$e.$field -replace '\{version\}', $tag -replace '\{tag\}', $tag) }
                        }
                        Write-Host ("    [dll]   {0} AssemblyVersion recovered as {1}" -f $e.InternalName, $e.AssemblyVersion)
                    }
                    Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
                    Remove-Item -LiteralPath $tmpZip.FullName -Force -ErrorAction SilentlyContinue
                } catch { Write-Warning ("Could not recover AssemblyVersion from {0}: {1}" -f $e.InternalName, $_.Exception.Message) }
            }
        }
        if ($null -eq $e.DalamudApiLevel -or $null -eq $e.TestingDalamudApiLevel) {
            if (-not $repoMissingFields.ContainsKey($w.sourceUrl)) { $repoMissingFields[$w.sourceUrl] = 0 }
            $repoMissingFields[$w.sourceUrl]++
        }
        if (-not (Test-MeetsApi $e)) { $filtered++; continue }
        $entries += $e
        Write-Host ("    -> {0} ({1})" -f $e.InternalName, $e.AssemblyVersion)
    }

    foreach ($u in $repoMissingFields.Keys) {
        $cnt = $repoMissingFields[$u]
        Write-Host "    (badly formatted: $cnt winner(s) missing api-level field from $u — zip fallback used)"
        Write-Warning "Badly formatted repo $u — $cnt plugin(s) missing DalamudApiLevel and/or TestingDalamudApiLevel; api level was read from the zip's embedded manifest."
    }
    if ($filtered -gt 0) {
        Write-Host "    ($filtered ignored — both API levels below thresholds ($MinDalamudApiLevel / $MinTestingDalamudApiLevel))"
    }

    return @{ entries = $entries; filtered = $filtered; unreachable = $unreachable; reachable = $reachable }
}
