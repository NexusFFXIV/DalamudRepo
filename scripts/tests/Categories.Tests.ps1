$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../lib/categories.ps1"
$combat = [pscustomobject]@{ InternalName='RaidHelper'; Name='Raid Helper'; Punchline='combat timeline'; Tags=@('battle') }
$housing = [pscustomobject]@{ InternalName='HomeTools'; Name='Housing Tools'; Description='furniture and decor' }
$unknown = [pscustomobject]@{ InternalName='SomethingElse'; Name='Something Else' }
if ('combat' -notin (Get-PluginCategories $combat)) { throw 'combat category missing' }
if ('housing' -notin (Get-PluginCategories $housing)) { throw 'housing category missing' }
$unknownCategories = @(Get-PluginCategories $unknown)
if ($unknownCategories.Count -ne 1 -or $unknownCategories[0] -ne 'misc') {
    throw 'unknown plugins must use the misc fallback'
}
$override = @{ SomethingElse = @('dev') }
if ('dev' -notin (Get-PluginCategories $unknown $override)) { throw 'override missing' }
$ordinaryUtility = [pscustomobject]@{ InternalName='OrdinaryUtility'; Name='Ordinary Utility'; Tags=@('data','utility','toolkit','log') }
if ('dev' -in (Get-PluginCategories $ordinaryUtility)) { throw 'generic utility terms must not imply dev' }
$feeds = Get-CategoryFeedEntries @($combat,$housing,$unknown) $override
if ($feeds.combat.Count -ne 1 -or $feeds.housing.Count -ne 1 -or $feeds.dev.Count -ne 1) { throw 'category feed counts wrong' }

$catalogPath = Join-Path (Get-Location) 'full-repo.json'
if (Test-Path -LiteralPath $catalogPath) {
    $catalog = @(Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json)
    $uncategorized = @($catalog | Where-Object {
        @(Get-PluginCategories $_ (Get-CategoryOverrides)).Count -eq 0
    })
    if ($uncategorized.Count -gt 0) {
        $names = ($uncategorized | ForEach-Object { $_.InternalName }) -join ', '
        throw "catalog contains plugins without a category: $names"
    }
    Write-Host "Catalog category invariant passed ($($catalog.Count) plugins)."
}
Write-Host 'Categories tests passed.'
