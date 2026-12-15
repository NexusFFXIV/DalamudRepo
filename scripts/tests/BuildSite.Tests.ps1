$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../lib/site.ps1"

$cases = @{
    'https://github.com/example/plugin/releases/download/v1/plugin.zip' = 'https://github.com/example/plugin'
    'https://raw.githubusercontent.com/example/plugin/main/releases/plugin.zip' = 'https://github.com/example/plugin'
    'https://gitlab.com/example/plugin/-/releases/v1/download/plugin.zip' = 'https://gitlab.com/example/plugin'
    'https://codeberg.org/example/plugin/raw/branch/main/plugin.zip' = 'https://codeberg.org/example/plugin'
}
foreach ($case in $cases.GetEnumerator()) {
    $actual = Get-RepositoryUrlFromArtifactUrl $case.Key
    if ($actual -ne $case.Value) { throw "repository URL fallback failed for $($case.Key): $actual" }
}

if ($null -ne (Get-RepositoryUrlFromArtifactUrl 'https://puni.sh/api/plugins/download/131/Marketbuddy/install/latest.zip')) {
    throw 'provider download URL must not be presented as a repository URL'
}

if ((ConvertTo-PluginUnixTimestamp '1797199281') -ne 1797199281) { throw 'seconds timestamp normalization failed' }
if ((ConvertTo-PluginUnixTimestamp '1797199281000') -ne 1797199281) { throw 'milliseconds timestamp normalization failed' }
if ((ConvertTo-PluginUnixTimestamp '2026-12-15T14:53:00Z') -ne 1797346380) { throw 'ISO timestamp normalization failed' }
$fallbackEntry = [pscustomobject]@{ LastUpdate = 0; LastUpdated = 1797199281 }
if ((Get-PluginLastUpdateTimestamp $fallbackEntry) -ne 1797199281) { throw 'LastUpdated fallback failed' }

Write-Host 'BuildSite source URL tests passed.'
