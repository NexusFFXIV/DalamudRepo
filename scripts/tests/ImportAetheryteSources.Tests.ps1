$scriptPath = Join-Path $PSScriptRoot '..' 'importAetheryteSources.ps1'
. $scriptPath -NoFetch

function Assert-Equal($Expected, $Actual, [string]$Message) {
    if ($Expected -ne $Actual) { throw "$Message (expected '$Expected', got '$Actual')" }
}

$document = [pscustomobject]@{
    sources = @(
        [pscustomobject]@{ id = 'new'; url = 'https://raw.githubusercontent.com/Example/Repo/main/repo.json'; enabled = $true },
        [pscustomobject]@{ id = 'own'; url = 'https://raw.githubusercontent.com/NexusFFXIV/Other/main/repo.json'; enabled = $true },
        [pscustomobject]@{ id = 'puni'; url = 'https://puni.sh/api/repository/example'; enabled = $true },
        [pscustomobject]@{ id = 'known'; url = 'https://github.com/Example/Known/raw/main/repo.json'; enabled = $true },
        [pscustomobject]@{ id = 'disabled'; url = 'https://raw.githubusercontent.com/Example/Disabled/main/repo.json'; enabled = $false }
    )
}

$result = ConvertTo-AetheryteRuntimeSource -Document $document -KnownUrls @('https://raw.githubusercontent.com/Example/Known/main/repo.json')
Assert-Equal 1 @($result.ExternalRepos).Count 'Only one new external feed should remain'
Assert-Equal 'https://raw.githubusercontent.com/Example/Repo/main/repo.json' $result.ExternalRepos[0] 'New feed should be preserved'
Assert-Equal 70 $result.Priority 'Aetheryte runtime priority should remain below Puni'
Write-Output 'ImportAetheryteSources tests passed.'
