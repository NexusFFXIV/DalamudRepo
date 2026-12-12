$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../lib/categories.ps1"
$combat = [pscustomobject]@{ InternalName='RaidHelper'; Name='Raid Helper'; Punchline='combat timeline'; Tags=@('battle') }
$housing = [pscustomobject]@{ InternalName='HomeTools'; Name='Housing Tools'; Description='furniture and decor' }
$unknown = [pscustomobject]@{ InternalName='SomethingElse'; Name='Something Else' }
if ('combat' -notin (Get-PluginCategories $combat)) { throw 'combat category missing' }
if ('housing' -notin (Get-PluginCategories $housing)) { throw 'housing category missing' }
if ('misc' -notin (Get-PluginCategories $unknown)) { throw 'misc fallback missing' }
$override = @{ SomethingElse = @('dev') }
if ('dev' -notin (Get-PluginCategories $unknown $override)) { throw 'override missing' }
$feeds = Get-CategoryFeedEntries @($combat,$housing,$unknown) $override
if ($feeds.combat.Count -ne 1 -or $feeds.housing.Count -ne 1 -or $feeds.dev.Count -ne 1) { throw 'category feed counts wrong' }
Write-Host 'Categories tests passed.'
