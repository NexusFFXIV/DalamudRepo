$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../lib/collect-plugins.ps1"
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ("nexus-source-cache-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $testRoot | Out-Null
try {
    $script:SourceFeedCachePath = $testRoot
    $url = 'https://example.invalid/repo.json'
    $entry = [pscustomobject]@{ InternalName = 'CachePlugin'; Name = 'Cache Plugin' }
    Save-SourceFeedCache -Url $url -Items @($entry)
    $loaded = @(Load-SourceFeedCache -Url $url)
    if ($loaded.Count -ne 1 -or $loaded[0].InternalName -ne 'CachePlugin') { throw 'source feed cache round-trip failed' }
    $items = @(ConvertTo-RepoFeedItems ([pscustomobject]@{ Plugins = @($entry) }))
    if ($items.Count -ne 1 -or $items[0].InternalName -ne 'CachePlugin') { throw 'wrapped feed parsing failed' }
    Write-Host 'Source feed cache tests passed.'
} finally {
    if (Test-Path $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
