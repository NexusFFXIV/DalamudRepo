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

Write-Host 'BuildSite source URL tests passed.'
