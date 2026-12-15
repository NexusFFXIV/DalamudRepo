function Get-RepositoryUrlFromArtifactUrl {
    param([string]$Url)
    if ([string]::IsNullOrWhiteSpace($Url)) { return $null }
    try { $uri = [uri]$Url } catch { return $null }
    $segments = @($uri.AbsolutePath.Trim('/').Split('/') | Where-Object { $_ })
    if ($segments.Count -lt 2) { return $null }
    $artifactHost = $uri.Host.ToLowerInvariant()
    if ($artifactHost -eq 'raw.githubusercontent.com' -or $artifactHost -eq 'github.com') {
        return "https://github.com/$($segments[0])/$($segments[1])"
    }
    if ($artifactHost -eq 'gitlab.com' -or $artifactHost -eq 'codeberg.org') {
        return "https://$artifactHost/$($segments[0])/$($segments[1])"
    }
    return $null
}

function ConvertTo-PluginUnixTimestamp {
    param($Value)
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return 0L }
    try {
        $number = 0L
        if ([long]::TryParse([string]$Value, [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
            if ($number -gt 100000000000L) { return [long]($number / 1000L) }
            return $number
        }
        return [DateTimeOffset]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture).ToUnixTimeSeconds()
    } catch { return 0L }
}

function Get-PluginLastUpdateTimestamp {
    param($Entry)
    foreach ($field in @('LastUpdate', 'LastUpdated', 'PublishedAt', 'ReleaseDate')) {
        if ($null -eq $Entry.PSObject.Properties[$field]) { continue }
        $timestamp = ConvertTo-PluginUnixTimestamp $Entry.$field
        if ($timestamp -gt 0) { return $timestamp }
    }
    return 0L
}

function Get-ArtifactLastModifiedTimestamp {
    param([string]$Url)
    if ([string]::IsNullOrWhiteSpace($Url) -or $Url -notmatch '^https?://') { return 0L }
    try {
        $response = Invoke-WebRequest -Uri $Url -Method Head -MaximumRedirection 5 -TimeoutSec 5 -UseBasicParsing -SkipHttpErrorCheck
        if ([int]$response.StatusCode -lt 200 -or [int]$response.StatusCode -ge 400) { return 0L }
        $raw = [string]$response.Headers['Last-Modified']
        if ([string]::IsNullOrWhiteSpace($raw)) { return 0L }
        return ConvertTo-PluginUnixTimestamp $raw
    } catch { return 0L }
}
