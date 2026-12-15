<#
.SYNOPSIS
  Validates and previews an external-repository pull request.

This script is run from the base revision by the pull_request_target workflow.
It never checks out or executes code from the pull request.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory)][int]$PullRequestNumber,
    [Parameter(Mandatory)][string]$BaseSha,
    [Parameter(Mandatory)][string]$HeadSha,
    [Parameter(Mandatory)][string]$Token,
    [string]$HeadRepository = '',
    [string]$ReportJsonPath = 'external-repo-pr-report.json',
    [string]$ReportHtmlPath = 'external-repo-pr-report.html',
    [string]$ReportTextPath = 'external-repo-pr-report.txt'
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Get-Location).Path
. (Join-Path $repoRoot 'scripts/lib/external-repo-validation.ps1')

if (-not (Get-Module -ListAvailable -Name powershell-yaml)) {
    Install-Module -Name powershell-yaml -Force -Scope CurrentUser -AllowClobber -SkipPublisherCheck | Out-Null
}
Import-Module powershell-yaml

$headers = @{
    Authorization = "Bearer $Token"
    Accept = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
    'User-Agent' = 'NexusFFXIV-DalamudRepo-ExternalRepoValidator/1.0'
}

function Invoke-GitHubJson([string]$Path) {
    Invoke-RestMethod -Uri ("https://api.github.com{0}" -f $Path) -Headers $headers -Method Get
}

function Get-PullRequestFiles {
    $all = @()
    for ($page = 1; $page -le 10; $page++) {
        $batch = @(Invoke-GitHubJson "/repos/$Repository/pulls/$PullRequestNumber/files?per_page=100&page=$page")
        $all += $batch
        if ($batch.Count -lt 100) { break }
    }
    return $all
}

function Get-RepositoryFileText([string]$Path, [string]$Ref, [string]$OwnerRepository = $Repository) {
    # Keep path separators intact; the contents API treats an encoded slash as
    # part of a filename and returns 404 for paths such as sources/file.yml.
    $content = Invoke-RestMethod -Uri ("https://api.github.com/repos/{0}/contents/{1}?ref={2}" -f $OwnerRepository, $Path, $Ref) -Headers $headers -Method Get
    if (-not $content.content) { throw "GitHub did not return content for $Path at $Ref." }
    $bytes = [Convert]::FromBase64String(([string]$content.content -replace '\s', ''))
    return [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
}

function Get-JsonDocument([string]$Text, [string]$Label) {
    try { return ($Text | ConvertFrom-Json -ErrorAction Stop) }
    catch { throw "$Label is not valid JSON: $($_.Exception.Message)" }
}

Write-Host "Validating PR #$PullRequestNumber ($Repository)"
$files = @(Get-PullRequestFiles)
Assert-SingleRepositoryAddition -Files $files
$changed = $files[0]
$addedUrls = @(Get-AddedRepositoryUrls -Patch ([string]$changed.patch))
Write-Host ("Added repository URLs: {0}" -f $addedUrls.Count)

$headRepository = if ($HeadRepository) { $HeadRepository } else { $Repository }
$baseText = Get-RepositoryFileText 'sources/external-repos.yml' $BaseSha
$headText = Get-RepositoryFileText 'sources/external-repos.yml' $HeadSha $headRepository
$baseYaml = $baseText | ConvertFrom-Yaml
$headYaml = $headText | ConvertFrom-Yaml
Assert-ExternalRepositoryDocument -Document $headYaml

$existing = @{}
foreach ($sourceFile in Get-ChildItem (Join-Path $repoRoot 'sources') -Filter '*.yml' -File) {
    if ($sourceFile.Name -in @('offline-repos.yml', 'duplicate-sources.yml')) { continue }
    try { $source = Get-Content $sourceFile.FullName -Raw | ConvertFrom-Yaml } catch { continue }
    foreach ($url in @($source.externalRepos)) {
        if ($url) { $existing[(Get-CanonicalRepositoryUrl ([string]$url))] = $sourceFile.Name }
    }
}
foreach ($url in $addedUrls) {
    $canonical = Get-CanonicalRepositoryUrl $url
    if ($existing.ContainsKey($canonical)) {
        throw "Repository URL already exists in $($existing[$canonical]): $url"
    }
    Assert-RepositoryUrlSafe $url
}

$feedEntries = @{}
foreach ($url in $addedUrls) {
    Write-Host "Checking feed: $url"
    $response = Invoke-WebRequest -Uri $url -UseBasicParsing -SkipHttpErrorCheck -MaximumRedirection 5 -TimeoutSec 30 -UserAgent $headers['User-Agent']
    if ([int]$response.StatusCode -lt 200 -or [int]$response.StatusCode -ge 300) {
        throw "Repository feed returned HTTP $($response.StatusCode): $url"
    }
    $responseText = if ($response.Content -is [byte[]]) {
        [Text.Encoding]::UTF8.GetString($response.Content)
    } else {
        [string]$response.Content
    }
    $document = Get-JsonDocument $responseText $url
    $entries = @(Get-PluginFeedEntries -Document $document)
    $feedEntries[(Get-CanonicalRepositoryUrl $url)] = $entries
    Write-Host ("  valid plugin entries: {0}" -f $entries.Count)
}

function Write-ExternalRepositoryReport {
    param([Parameter(Mandatory)][object[]]$Repositories)

    $report = [ordered]@{
        GeneratedAt = [DateTimeOffset]::UtcNow.ToString('o')
        Repository = $Repository
        PullRequest = $PullRequestNumber
        PullRequestUrl = "https://github.com/$Repository/pull/$PullRequestNumber"
        BaseSha = $BaseSha
        HeadSha = $HeadSha
        Repositories = @($Repositories)
    }
    $report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ReportJsonPath -Encoding UTF8

    $text = @(
        'External repository PR validation passed'
        "Repository: $Repository"
        "Pull request: $($report.PullRequestUrl)"
        ''
        'New repositories and plugin entries:'
    )
    foreach ($item in $Repositories) {
        $text += "- $($item.Url) ($($item.PluginCount) plugins)"
        foreach ($plugin in @($item.Plugins)) { $text += "  - $plugin" }
    }
    $text -join "`n" | Set-Content -LiteralPath $ReportTextPath -Encoding UTF8

    $encode = { param([object]$Value) [System.Net.WebUtility]::HtmlEncode([string]$Value) }
    $html = @('<!doctype html><html><body>', '<h2>External repository PR validation passed</h2>')
    $html += '<p>Repository: ' + (&$encode $Repository) + '<br>Pull request: <a href="' + (&$encode $report.PullRequestUrl) + '">' + (&$encode $report.PullRequestUrl) + '</a></p>'
    $html += '<h3>New repositories and plugin entries</h3><ul>'
    foreach ($item in $Repositories) {
        $html += '<li><a href="' + (&$encode $item.Url) + '">' + (&$encode $item.Url) + '</a> (' + (&$encode $item.PluginCount) + ' plugins)<ul>'
        foreach ($plugin in @($item.Plugins)) { $html += '<li>' + (&$encode $plugin) + '</li>' }
        $html += '</ul></li>'
    }
    $html += '</ul></body></html>'
    $html -join "`n" | Set-Content -LiteralPath $ReportHtmlPath -Encoding UTF8
}

$previewRoot = Join-Path ([IO.Path]::GetTempPath()) ("nexusffxiv-external-repo-pr-{0}" -f [Guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $previewRoot -Force | Out-Null
    foreach ($name in @('scripts', 'sources', 'cache')) {
        $sourcePath = Join-Path $repoRoot $name
        if (Test-Path $sourcePath) { Copy-Item $sourcePath (Join-Path $previewRoot $name) -Recurse -Force }
    }
    Copy-Item (Join-Path $repoRoot 'config.yml') (Join-Path $previewRoot 'config.yml') -Force
    [IO.File]::WriteAllText((Join-Path $previewRoot 'sources/external-repos.yml'), $headText, [Text.UTF8Encoding]::new($false))

    Push-Location $previewRoot
    try {
        & pwsh -NoLogo -NoProfile -File (Join-Path $previewRoot 'scripts/build-pluginmaster.ps1') 2>&1 | ForEach-Object { Write-Host $_ }
        if ($LASTEXITCODE -ne 0) { throw "Preview build failed with exit code $LASTEXITCODE." }
    } finally { Pop-Location }

    foreach ($outputName in @('common-repo.json', 'all-repo.json', 'full-repo.json')) {
        $outputPath = Join-Path $previewRoot $outputName
        if (-not (Test-Path $outputPath)) { throw "Preview build did not produce $outputName." }
        $output = @(Get-JsonDocument (Get-Content $outputPath -Raw) $outputName)
        foreach ($url in $addedUrls) {
            $names = @($feedEntries[(Get-CanonicalRepositoryUrl $url)] | ForEach-Object { [string]$_.InternalName })
            if (-not ($output | Where-Object { $names -contains [string]$_.InternalName })) {
                throw "No plugin from $url reached $outputName."
            }
        }
        Write-Host ("  {0}: verified contribution from every added repository" -f $outputName)
    }
} finally {
    if (Test-Path $previewRoot) { Remove-Item -LiteralPath $previewRoot -Recurse -Force -ErrorAction SilentlyContinue }
}

$reportRepositories = foreach ($url in $addedUrls) {
    $entries = @($feedEntries[(Get-CanonicalRepositoryUrl $url)])
    [pscustomobject]@{
        Url = $url
        PluginCount = $entries.Count
        Plugins = @($entries | ForEach-Object { [string]$_.InternalName } | Sort-Object)
    }
}
Write-ExternalRepositoryReport -Repositories @($reportRepositories)

Write-Host 'External repository PR validation passed.'
