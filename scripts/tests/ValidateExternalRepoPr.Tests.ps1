$ErrorActionPreference = 'Stop'

$lib = Join-Path $PSScriptRoot '..' 'lib' 'external-repo-validation.ps1'
. $lib

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "Assertion failed: $Message" }
}

function Assert-Throws([scriptblock]$Action, [string]$Message) {
    $threw = $false
    try { & $Action } catch { $threw = $true }
    Assert-True $threw $Message
}

$validPatch = @'
@@ -35,3 +35,4 @@ externalRepos:
   - https://example.invalid/existing/repo.json
+  - https://example.invalid/new/repo.json
'@
$file = [pscustomobject]@{
    filename = 'sources/external-repos.yml'
    status = 'modified'
    additions = 1
    deletions = 0
    patch = $validPatch
}

Assert-True (Test-SingleRepositoryAddition -File $file) 'accepts exactly one repository URL addition'

$extraFile = $file.PSObject.Copy()
$extraFile.filename = 'README.md'
Assert-Throws { Assert-SingleRepositoryAddition -Files @($file, $extraFile) } 'rejects a second changed file'

$deleted = $file.PSObject.Copy()
$deleted.deletions = 1
Assert-Throws { Assert-SingleRepositoryAddition -Files @($deleted) } 'rejects deletions'

$twoUrls = $file.PSObject.Copy()
$twoUrls.additions = 2
$twoUrls.patch = @'
@@ -35,3 +35,5 @@ externalRepos:
   - https://example.invalid/existing/repo.json
+  - https://example.invalid/new/repo.json
+  - https://example.invalid/another-repo.json
'@
Assert-True (Test-SingleRepositoryAddition -File $twoUrls) 'accepts multiple additions in one file'

$duplicateUrls = $twoUrls.PSObject.Copy()
$duplicateUrls.patch = @'
@@ -35,3 +35,5 @@ externalRepos:
   - https://example.invalid/existing/repo.json
+  - https://example.invalid/new/repo.json
+  - https://example.invalid/new/repo.json
'@
Assert-Throws { Assert-UniqueAddedUrls -Patch $duplicateUrls.patch } 'rejects duplicate additions'

Assert-True ((Get-CanonicalRepositoryUrl 'https://github.com/acme/plugins/raw/main/repo.json') -eq 'https://raw.githubusercontent.com/acme/plugins/main/repo.json') 'canonicalizes GitHub raw URLs'
Assert-True (Test-RepositoryUrlSafe 'https://raw.githubusercontent.com/acme/plugins/main/repo.json') 'accepts public HTTPS URLs'
Assert-Throws { Assert-RepositoryUrlSafe 'http://127.0.0.1/repo.json' } 'rejects loopback URLs'

$feed = '[{"InternalName":"ExamplePlugin","DalamudApiLevel":15}]' | ConvertFrom-Json
$entries = @(Get-PluginFeedEntries -Document $feed)
Assert-True ($entries.Count -eq 1 -and $entries[0].InternalName -eq 'ExamplePlugin') 'accepts a valid plugin feed'
Assert-Throws { Get-PluginFeedEntries -Document ([pscustomobject]@{ message = 'not a feed' }) } 'rejects a non-plugin JSON document'

Write-Output 'ValidateExternalRepoPr tests passed.'
