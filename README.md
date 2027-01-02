# NexusFFXIV — Dalamud Plugin Repository

**An automatically updated daily Dalamud plugin repository for FINAL FANTASY XIV — host for [NexusFFXIV](https://github.com/NexusFFXIV) plugins plus a curated mirror of third-party Dalamud repositories.**

[![Update pluginmaster](https://github.com/NexusFFXIV/DalamudRepo/actions/workflows/update.yml/badge.svg)](https://github.com/NexusFFXIV/DalamudRepo/actions/workflows/update.yml)
[![Updates](https://img.shields.io/badge/updates-daily%20%7C%20automated-2ea44f)](#how-the-daily-update-works)
[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](https://www.gnu.org/licenses/agpl-3.0)
[![Dalamud API](https://img.shields.io/badge/Dalamud_API-15-9D5BFF)](https://github.com/goatcorp/Dalamud)
[![Build report](https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/latest-report-status.json)](https://nexusffxiv.github.io/DalamudRepo/latest-report.html?v=53255490852)

> **[Open the NexusFFXIV Plugin Browser →](https://nexusffxiv.github.io/DalamudRepo/plugins.html)**  
> Search, filter, sort, and inspect the complete plugin catalogue online.

## Latest build result

The [latest build report](https://nexusffxiv.github.io/DalamudRepo/latest-report.html?v=53255490852) is the authoritative result of the
most recent repository update. It shows which sources were reachable, how
duplicates were resolved, which official plugins were excluded, how versions
and API levels were checked, and which output files were generated. The report
opens in English by default and can be switched to German in its header.

The report freshness badge above indicates whether the report is current. Open
the report first when you want to verify what the repository currently contains.

<table>
<thead><tr><th>Repo file</th><th>Plugin count</th><th>Scope</th></tr></thead>
<tbody>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/pluginmaster.json"><code>pluginmaster.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/pluginmaster.json"><img alt="pluginmaster" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/pluginmaster.json&query=$.length&label=pluginmaster&color=blue"></a></td>
<td><a href="CONTRIBUTING.md#pluginsyml--our-own-plugins">NexusFFXIV plugins only</a></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/pluginmaster.json</code></pre></details></td></tr>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/common-repo.json"><code>common-repo.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/common-repo.json"><img alt="common-repo" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/common-repo.json&query=$.length&label=common-repo&color=yellow"></a></td>
<td><a href="CONTRIBUTING.md#external-reposyml--third-party-dalamud-repos">Plugins from selected third-party repos</a></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/common-repo.json</code></pre></details></td></tr>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/external-repo.json"><code>external-repo.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/external-repo.json"><img alt="external-repo" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/external-repo.json&query=$.length&label=external-repo&color=orange"></a></td>
<td><a href="CONTRIBUTING.md#external-pluginsyml--single-third-party-plugins">Individual third-party plugins</a></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/external-repo.json</code></pre></details></td></tr>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json"><code>all-repo.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json"><img alt="all-repo" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json&query=$.length&label=all-repo&color=brightgreen"></a></td>
<td><strong>Everything above — default subscribe URL</strong></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json</code></pre></details></td></tr>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/gen-repo.json"><code>gen-repo.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/gen-repo.json"><img alt="gen-repo" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/gen-repo.json&query=$.length&label=gen-repo&color=lightgrey"></a></td>
<td><a href="CONTRIBUTING.md#external-repos-genyml--auto-discovered-third-party-repos">Auto-discovered third-party repos (standalone, not in <code>all-repo</code>)</a></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/gen-repo.json</code></pre></details></td></tr>
<tr>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/full-repo.json"><code>full-repo.json</code></a></td>
<td><a href="https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/full-repo.json"><img alt="full-repo" src="https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/full-repo.json&query=$.length&label=full-repo&color=brightgreen"></a></td>
<td><strong>Everything above, plus auto-discovered sources</strong></td>
</tr>
<tr><td colspan="3"><details><summary><code>Show URL</code></summary><pre><code>https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/full-repo.json</code></pre></details></td></tr>
</tbody>
</table>

### Category feeds

These additive feeds are generated from the complete deduplicated pool,
including auto-discovered sources. They do not remove or alter
entries in the root feeds, and categories may overlap.

| Category | Feed | Entries |
|---|---|---:|
| ⚔️ Combat & Raids | [`category-repos/combat.json`](category-repos/combat.json) | [![combat](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/combat.json&query=$.length&label=plugins&color=red)](category-repos/combat.json) |
| 👗 Glamour & Character | [`category-repos/glamour.json`](category-repos/glamour.json) | [![glamour](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/glamour.json&query=$.length&label=plugins&color=purple)](category-repos/glamour.json) |
| 🤖 Automation | [`category-repos/automation.json`](category-repos/automation.json) | [![automation](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/automation.json&query=$.length&label=plugins&color=orange)](category-repos/automation.json) |
| ⚒️ Crafting & Gathering | [`category-repos/crafting.json`](category-repos/crafting.json) | [![crafting](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/crafting.json&query=$.length&label=plugins&color=green)](category-repos/crafting.json) |
| ✨ Quality of Life & UI | [`category-repos/qol.json`](category-repos/qol.json) | [![qol](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/qol.json&query=$.length&label=plugins&color=blue)](category-repos/qol.json) |
| 🎭 Social & Roleplay | [`category-repos/social.json`](category-repos/social.json) | [![social](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/social.json&query=$.length&label=plugins&color=teal)](category-repos/social.json) |
| 🏡 Housing & Decoration | [`category-repos/housing.json`](category-repos/housing.json) | [![housing](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/housing.json&query=$.length&label=plugins&color=brown)](category-repos/housing.json) |
| 🔊 Audio & Voice | [`category-repos/audio.json`](category-repos/audio.json) | [![audio](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/audio.json&query=$.length&label=plugins&color=yellow)](category-repos/audio.json) |
| 🛠️ Developer & Diagnostics | [`category-repos/dev.json`](category-repos/dev.json) | [![dev](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/dev.json&query=$.length&label=plugins&color=grey)](category-repos/dev.json) |
| 🔞 NSFW | [`category-repos/nsfw.json`](category-repos/nsfw.json) | [![nsfw](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/nsfw.json&query=$.length&label=plugins&color=black)](category-repos/nsfw.json) |
| 📦 Miscellaneous | [`category-repos/misc.json`](category-repos/misc.json) | [![misc](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/category-repos/misc.json&query=$.length&label=plugins&color=lightgrey)](category-repos/misc.json) |

The generated [status summary](STATUS.md), [detailed report](REPORT.md), and
[interactive plugin explorer](https://nexusffxiv.github.io/DalamudRepo/) are
updated with the daily build.

The plugin explorer's detail view shows the manifest metadata, the original
source feed, and the generated Dalamud feeds that actually contain the plugin.
Feed URLs can be copied directly from the detail view. Category names and icons
are shared between this table and the website; the icons are Unicode characters
and are not redistributed image assets.

## Install (as a player)

1. Open Dalamud's **Settings → Experimental** tab (the ⚠️ icon in the Settings window).
2. Under **Custom Plugin Repositories**, paste the default URL:

   ```
   https://raw.githubusercontent.com/NexusFFXIV/DalamudRepo/main/all-repo.json
   ```

3. Tick the new entry as **Enabled** and hit Save.
4. Open `/xlplugins`, switch to **All Plugins**, search for the plugin you want, click Install.

> [!NOTE]
> **Other scopes** — pick a different URL from the table above if you want a narrower view (for example, only NexusFFXIV plugins).
>
> **Testing builds** — tick **Settings → Experimental → Get plugin testing builds** to surface pre-release versions when available.

## How the daily update works

Once a day, the automation checks the configured Dalamud repositories, collects
their current plugin information, removes duplicates and entries that are
officially provided by Dalamud, and rebuilds the repository files in the table
above. It also checks plugin API information and download links where possible.
The bot then updates the generated files and the [latest build report](https://nexusffxiv.github.io/DalamudRepo/latest-report.html?v=53255490852). The workflow badge at the top shows whether the
most recent run succeeded.

The same update can also run immediately when a configured plugin publishes a
release, when source configuration changes, or when a maintainer starts it
manually. The generated report is intended to make the result understandable
without reading the workflow logs. Automated refreshes open a PR for review;
the workflow does not approve or merge that PR. The scheduled safety-net run
remains once per day.

## Technical validation details

For technically interested readers, the build maintains the source list and
validates each response before it contributes plugins. Equivalent GitHub URLs
are normalized and duplicate source entries are archived for traceability.
Reachable repositories that currently return an empty list remain configured;
only actual HTTP or transport failures are moved to the offline archive after
repeated failed checks.

The official Dalamud PluginMaster catalog is loaded first and acts as a
blacklist for external feeds. Stable data is mandatory and repository metadata
has priority. Testing data is optional. If a repository entry is missing a
version or API value, the build may inspect the referenced ZIP manifest. ZIP
results are validated against the URL and retained in a temporary snapshot
cache so unchanged fallback checks do not require another download. Failed
downloads, malformed manifests, missing API data and stale cache entries remain
visible in the build report.

## Version consistency check

The build script warns when an entry's `AssemblyVersion` or `TestingAssemblyVersion` disagrees with the release tag its download link points at, e.g. a link to `v0.2.0` next to an `AssemblyVersion` of `0.1.2.0`.

That combination is worth flagging because it fails silently. Dalamud decides whether an update exists by comparing the version in this file against the installed assembly, so a stale version means the entry looks healthy, the link points at the new zip, and **no user is ever offered the update**. PlayerNexusTracker v0.2.0 shipped that way once; the plugin repo now gates its own releases on tag/manifest/assembly agreement, and this is the second net.

It stays a warning rather than a hard failure: external plugins are not ours to gate, and some upstreams version their assemblies independently of their tags. Tags that are not plain versions (`release-2024-01`, and similar) are skipped rather than guessed at.

## Contributing

Want to add a plugin, mirror another repo, or understand how the pipeline works? See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[AGPL-3.0-only](LICENSE) — consistent with the rest of the NexusFFXIV org.































































































































