$script:CategoryDefinitions = [ordered]@{
    combat = @('combat','rotation','raid','boss','pvp','damage','dps','mitigation','timeline','trigger','battle')
    glamour = @('glamour','penumbra','moodle','mod','pose','posing','character','outfit','vfx','appearance','animation','heels')
    automation = @('auto','automation','duty','navmesh','quest','retainer','farming','grind','gather','hunt','teleport','travel')
    crafting = @('craft','crafting','gathering','gather','market','artisan','materia','recipe','synth')
    qol = @('qol','quality of life','interface','ui','chat','inventory','map','camera','target','hud','utility')
    social = @('social','roleplay','emote','discord','free company','venue','voice','friend')
    housing = @('housing','house','furniture','decor','decoration','makeplace','apartment')
    audio = @('audio','voice','tts','sound','music','midi','orchestrion')
    # Keep developer classification focused on development and diagnostics.
    # Generic words such as "data", "utility", "toolkit" and "log" also
    # describe ordinary player-facing plugins and caused many false positives.
    dev = @('developer','development','debug','debugging','reverse-engineering',
        'developer-tools','api','diagnostic','diagnostics','profiling','packet',
        'mcp','plugin development')
    nsfw = @('nsfw','18+','adult','erotic','lewd','nude','nudist','gagspeak','kink')
}

function Get-CategoryText {
    param($Entry)
    $values = @($Entry.Name, $Entry.InternalName, $Entry.Author, $Entry.Punchline,
        $Entry.Description, $Entry.Tags, $Entry.Category) |
        Where-Object { $_ -ne $null } | ForEach-Object { [string]$_ }
    return (($values -join ' ') -replace '\s+', ' ').ToLowerInvariant()
}

function Get-PluginCategories {
    param($Entry, [hashtable]$Overrides = @{})
    $internal = [string]$Entry.InternalName
    if ($Overrides.ContainsKey($internal)) {
        return @($Overrides[$internal] | ForEach-Object { [string]$_ } | Where-Object { $_ })
    }
    $text = Get-CategoryText $Entry
    $matched = @()
    foreach ($category in $script:CategoryDefinitions.Keys) {
        foreach ($keyword in $script:CategoryDefinitions[$category]) {
            if ($text.Contains($keyword.ToLowerInvariant())) { $matched += $category; break }
        }
    }
    if ($matched.Count -eq 0) { $matched = @('misc') }
    return @($matched | Select-Object -Unique)
}

function Get-CategoryOverrides {
    param([string]$Path = 'config/category-overrides.yml')
    $result = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $result }
    $current = $null
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s{2}([^:#]+):\s*$') { $current = $Matches[1].Trim(); continue }
        if ($line -match '^\s{4}-\s*(.+)$' -and $current) {
            if (-not $result.ContainsKey($current)) { $result[$current] = @() }
            $result[$current] += $Matches[1].Trim().Trim("'").Trim('"')
        }
    }
    return $result
}

function Get-CategoryFeedEntries {
    param($Entries, [hashtable]$Overrides = @{})
    $feeds = [ordered]@{}
    foreach ($category in $script:CategoryDefinitions.Keys + 'misc') { $feeds[$category] = @() }
    foreach ($entry in @($Entries)) {
        foreach ($category in (Get-PluginCategories $entry $Overrides)) {
            if (-not $feeds.Contains($category)) { $feeds[$category] = @() }
            $feeds[$category] += $entry
        }
    }
    return $feeds
}
