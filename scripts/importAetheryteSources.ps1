<#!
.SYNOPSIS
  Import the original yourShika/AetheryteRepo source catalogue as a runtime source.

.DESCRIPTION
  Aetheryte's data/sources.json is a maintained catalogue of Dalamud feeds.
  This importer deliberately treats it as discovery input only: it never
  imports NexusFFXIV feeds, Puni feeds already handled by importPuniRepos.ps1,
  or URLs already present in this repository.
#>
param(
    [string]$SourceUrl = 'https://raw.githubusercontent.com/yourShika/AetheryteRepo/main/data/sources.json',
    [string[]]$KnownUrls = @(),
    [string]$UserAgent = 'NexusFFXIV-DalamudRepo/1.0',
    [switch]$NoFetch
)

$ErrorActionPreference = 'Stop'

function Get-AetheryteText([string]$Url) {
    $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30 -UserAgent $UserAgent -SkipHttpErrorCheck
    if ([int]$response.StatusCode -lt 200 -or [int]$response.StatusCode -ge 300) {
        throw "HTTP $($response.StatusCode) while reading $Url"
    }
    return [string]$response.Content
}

function Get-AetheryteCanonicalUrl([string]$Url) {
    if (-not $Url) { return '' }
    $text = $Url.Trim()
    if ($text -match '^https?://github\.com/([^/]+)/([^/]+)/raw/([^/]+)(/.*)?$') {
        $suffix = if ($Matches[4]) { $Matches[4] } else { '' }
        return ('https://raw.githubusercontent.com/{0}/{1}/{2}{3}' -f $Matches[1], $Matches[2], $Matches[3], $suffix).TrimEnd('/').ToLowerInvariant()
    }
    try {
        $uri = [uri]$text
        $builder = [System.UriBuilder]$uri
        $builder.Host = $uri.Host.ToLowerInvariant()
        $builder.Path = $uri.AbsolutePath.TrimEnd('/')
        return $builder.Uri.AbsoluteUri.TrimEnd('/').ToLowerInvariant()
    } catch {
        return $text.TrimEnd('/').ToLowerInvariant()
    }
}

function Test-AetheryteExcludedUrl([string]$Url, [System.Collections.Generic.HashSet[string]]$Known) {
    $canonical = Get-AetheryteCanonicalUrl $Url
    if (-not $canonical -or $Known.Contains($canonical)) { return $true }

    try {
        $uri = [uri]$canonical
        if ($uri.Host -eq 'raw.githubusercontent.com' -or $uri.Host -eq 'github.com') {
            $segments = @($uri.AbsolutePath.Trim('/') -split '/')
            if ($segments.Count -ge 1 -and $segments[0].Equals('NexusFFXIV', [StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
        if ($uri.Host -eq 'puni.sh' -or $uri.Host.EndsWith('.puni.sh')) { return $true }
    } catch { return $true }
    return $false
}

function ConvertTo-AetheryteRuntimeSource {
    param(
        [Parameter(Mandatory)]$Document,
        [string[]]$KnownUrls = @()
    )

    $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($url in $KnownUrls) {
        $canonical = Get-AetheryteCanonicalUrl $url
        if ($canonical) { [void]$known.Add($canonical) }
    }

    $urls = @()
    foreach ($source in @($Document.sources)) {
        if (-not $source -or $source.enabled -eq $false -or [string]::IsNullOrWhiteSpace([string]$source.url)) { continue }
        $url = [string]$source.url
        if (Test-AetheryteExcludedUrl $url $known) { continue }
        $canonical = Get-AetheryteCanonicalUrl $url
        if ($known.Contains($canonical)) { continue }
        [void]$known.Add($canonical)
        $urls += $url.Trim()
    }

    [pscustomobject]@{
        Name = 'aetheryte-repos-runtime'
        Type = 'external-repos'
        Out = $null
        IncludeInUnion = $true
        Priority = 70
        ExternalRepos = @($urls)
    }
}

if ($NoFetch) { return }

$text = Get-AetheryteText $SourceUrl
if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
$document = $text | ConvertFrom-Json -ErrorAction Stop
$knownSource = ConvertTo-AetheryteRuntimeSource -Document $document -KnownUrls $KnownUrls
Write-Host ("Aetheryte discovery: {0} new feeds (NexusFFXIV and duplicate feeds excluded)" -f @($knownSource.ExternalRepos).Count)
$knownSource
