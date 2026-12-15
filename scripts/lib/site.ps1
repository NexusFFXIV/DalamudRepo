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
