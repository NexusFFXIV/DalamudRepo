function Get-CanonicalRepositoryUrl {
    param([Parameter(Mandatory)][string]$Url)

    $text = $Url.Trim()
    if ($text -match '^https?://github\.com/([^/]+)/([^/]+)/raw/([^/]+)(/.*)?$') {
        $suffix = if ($Matches[4]) { $Matches[4] } else { '' }
        return ('https://raw.githubusercontent.com/{0}/{1}/{2}{3}' -f $Matches[1], $Matches[2], $Matches[3], $suffix).TrimEnd('/')
    }
    $uri = [Uri]$text
    $builder = [UriBuilder]$uri
    $builder.Host = $uri.Host.ToLowerInvariant()
    $builder.Path = $uri.AbsolutePath.TrimEnd('/')
    return $builder.Uri.AbsoluteUri.TrimEnd('/')
}

function Test-RepositoryUrlSafe {
    param([Parameter(Mandatory)][string]$Url)

    try {
        $uri = [Uri]$Url.Trim()
        if ($uri.Scheme -notin @('http', 'https') -or [string]::IsNullOrWhiteSpace($uri.Host)) { return $false }
        if ($uri.UserInfo -or $uri.Host -in @('localhost', 'localhost.localdomain') -or $uri.Host.EndsWith('.local')) { return $false }

        $address = $null
        if ([Net.IPAddress]::TryParse($uri.Host, [ref]$address)) {
            if ($address.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork) {
                $bytes = $address.GetAddressBytes()
                $privateV4 = ($bytes[0] -eq 10) -or
                    ($bytes[0] -eq 127) -or
                    (($bytes[0] -eq 169) -and ($bytes[1] -eq 254)) -or
                    (($bytes[0] -eq 192) -and ($bytes[1] -eq 168)) -or
                    (($bytes[0] -eq 172) -and ($bytes[1] -ge 16) -and ($bytes[1] -le 31))
                if ($privateV4) {
                    return $false
                }
            } else {
                if ($address.Equals([Net.IPAddress]::IPv6Loopback) -or $address.IsIPv6LinkLocal -or $address.IsIPv6SiteLocal) { return $false }
            }
        }
        return $true
    } catch { return $false }
}

function Assert-RepositoryUrlSafe {
    param([Parameter(Mandatory)][string]$Url)
    if (-not (Test-RepositoryUrlSafe $Url)) { throw "Repository URL is not a safe public HTTP(S) URL: $Url" }
}

function Get-AddedPatchLines {
    param([Parameter(Mandatory)][string]$Patch)
    @($Patch -split "`r?`n" | Where-Object { $_ -match '^\+(?!\+\+\+)' })
}

function Get-AddedRepositoryUrls {
    param([Parameter(Mandatory)][string]$Patch)

    $added = @(Get-AddedPatchLines -Patch $Patch)
    $urls = @()
    foreach ($line in $added) {
        if ($line -notmatch '^\+\s*-\s+(https?://\S+)\s*$') {
            throw 'The PR contains an added line that is not a plain repository URL entry.'
        }
        $urls += $Matches[1]
    }
    if ($urls.Count -eq 0) { throw 'The PR does not add any repository URL.' }
    return $urls
}

function Assert-UniqueAddedUrls {
    param([Parameter(Mandatory)][string]$Patch)

    $seen = @{}
    foreach ($url in @(Get-AddedRepositoryUrls -Patch $Patch)) {
        $canonical = Get-CanonicalRepositoryUrl $url
        if ($seen.ContainsKey($canonical)) { throw "The PR adds the same repository URL more than once: $url" }
        $seen[$canonical] = $url
    }
}

function Test-SingleRepositoryAddition {
    param([Parameter(Mandatory)]$File)

    if ($File.filename -ne 'sources/external-repos.yml') { return $false }
    if ($File.status -ne 'modified' -or [int]$File.deletions -ne 0 -or [int]$File.additions -lt 1) { return $false }
    try {
        $urls = @(Get-AddedRepositoryUrls -Patch ([string]$File.patch))
        return ($urls.Count -eq [int]$File.additions)
    } catch { return $false }
}

function Assert-SingleRepositoryAddition {
    param([Parameter(Mandatory)][AllowEmptyCollection()]$Files)

    if (@($Files).Count -ne 1) { throw 'Only sources/external-repos.yml may be changed by this automerge rule.' }
    $file = @($Files)[0]
    if (-not (Test-SingleRepositoryAddition -File $file)) {
        throw 'The PR must add one or more plain repository URL lines and must not remove or edit anything else.'
    }
    Assert-UniqueAddedUrls -Patch ([string]$file.patch)
}

function Get-PluginFeedEntries {
    param([Parameter(Mandatory)]$Document)

    $items = if ($Document -is [Array]) { @($Document) } else { @($Document) }
    $entries = @($items | Where-Object { $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.InternalName) })
    if ($entries.Count -eq 0) { throw 'The repository JSON contains no plugin entry with InternalName.' }
    return $entries
}

function Assert-ExternalRepositoryDocument {
    param([Parameter(Mandatory)]$Document)

    if ([string]$Document.type -ne 'external-repos') { throw 'The source file must remain type: external-repos.' }
    if ([string]$Document.out -ne 'common-repo.json') { throw 'The source output must remain common-repo.json.' }
    if (-not $Document.externalRepos -or @($Document.externalRepos).Count -eq 0) { throw 'externalRepos must not be empty.' }
    foreach ($url in @($Document.externalRepos)) { Assert-RepositoryUrlSafe ([string]$url) }
}
