# Contributing to NexusFFXIV DalamudRepo

This repo aggregates several Dalamud plugin source lists into the JSON files that XIVLauncher subscribes to. The sections below cover the build pipeline, the YAML configs, and how to add new entries.

## How this repo works

```
[pluginmaster.json](#pluginsyml--our-own-plugins)       ← Dalamud-facing, NexusFFXIV plugins only
[common-repo.json](#external-reposyml--third-party-dalamud-repos)        ← Dalamud-facing, external-repos.yml (curated)
[external-repo.json](#external-pluginsyml--single-third-party-plugins)      ← Dalamud-facing, external-plugins.yml only
all-repo.json           ← Dalamud-facing, curated union (gen excluded)
full-repo.json          ← Dalamud-facing, full union (all sources)
[gen-repo.json](#external-repos-genyml--auto-discovered-third-party-repos)           ← Dalamud-facing, external-repos-gen.yml (auto-discovered, standalone)
category-repos/*.json   ← additive category feeds derived from full-repo

[config.yml](#configyml--build-configuration)              ← build config: min Dalamud API + per-source toggles
[plugins.yml](#pluginsyml--our-own-plugins)             ← our own plugin repos
[external-repos.yml](#external-reposyml--third-party-dalamud-repos)      ← third-party Dalamud repos to mirror (curated)
[external-plugins.yml](#external-pluginsyml--single-third-party-plugins)    ← third-party plugins to re-publish by name
[external-repos-gen.yml](#external-repos-genyml--auto-discovered-third-party-repos)  ← third-party Dalamud repos (auto-discovered)

scripts/build-pluginmaster.ps1   ← rebuild script — emits root and category .json files
.github/workflows/update.yml     ← runs the script, opens a PR when any output changed
```

### When the repo refreshes

All repository `.json` files are **generated**, not edited by hand. The workflow runs on:

- `repository_dispatch` events emitted by each plugin's release workflow (immediate update on tag push)
- `workflow_dispatch` (manual trigger, with optional force inputs — see below)
- A daily cron (safety net if a dispatch fails)

The diff check covers the root outputs, `category-repos/`, reports, and the
durable caches (`cache/snapshot.json`, `cache/source-feeds/`) — a change in any
single one triggers one combined refresh PR. Generated refresh PRs are
automatically merged after their validation checks pass; source/configuration
PRs still require normal maintainer review.

### Source-feed cache fallback

Every fetched repository feed is cached under `cache/source-feeds/`. If a feed
is temporarily unreachable or returns invalid JSON, the build uses its last
known-good payload and marks the source `STALE_CACHE` in the generated report.
This keeps a transient outage from deleting plugins from the published feeds.
The cache is refreshed whenever a source succeeds and is committed with the
daily refresh so the fallback survives across runners.

### Offline repository lifecycle

The generator tracks consecutive failures for external repository URLs in
`cache/offline-repos-state.json`. After the configured grace period (10 runs by
default), it removes the URL from its active source and archives it under the
matching section in `sources/offline-repos.yml`. The URL is probed on every
subsequent run and is automatically restored to its original source when it
becomes reachable again. The archive is written before the active source is
edited, so an interrupted run cannot lose a URL.

### What counts as a change worth publishing

**`DownloadCount` alone never triggers a republish.** Upstream counters tick constantly; before this gate existed, 27 of 27 consecutive bot commits carried counter changes and in most of them that was ~60% of the entire diff. The "no changes, nothing to commit" branch had never once been taken.

The rule now:

- An entry whose **only** difference from the published one is a volatile field (currently just `DownloadCount`) is left exactly as it is.
- Any **other** difference — version, download links, description, API level, changelog — republishes the entry **in full, including its fresh counter**.
- A plugin whose own release pipeline just published is always republished in full: the `repository_dispatch` payload's `plugin` is forwarded to the build as `-ForcePlugin`.

Implemented by reusing the previously published object *verbatim* rather than by stripping fields, which is why a frozen entry produces an empty diff rather than a small one — and why a field-merge can never pair an old download link with a new version.

Consequence to be aware of: an external plugin's published counter freezes until that plugin changes for a real reason. That is deliberate — the counters are not comparable across upstreams anyway (each repo counts differently, and some publish none), and Dalamud only uses them for the number on the plugin card and the "sort by downloads" option. Nothing functional depends on them.

To adopt every fresh counter on demand, run the workflow manually with **force_refresh** ticked; `force_plugin` republishes a single `InternalName`. Neither is on by default, including for manual runs — pressing the button means "check for updates", not "give me the counter commit back".

The build log names every frozen entry (`[keep] <name> (DownloadCount x -> y not adopted)`) and prints a total, so "found nothing to publish" and "the gate swallowed a real change" cannot look alike.

### config.yml — build configuration

Two knobs:

- **`minDalamudApiLevel` / `minTestingDalamudApiLevel`** (both default `15`) — an entry is kept if **either** its `DalamudApiLevel` ≥ `minDalamudApiLevel` (prod-ready) **or** its `TestingDalamudApiLevel` ≥ `minTestingDalamudApiLevel` (testing-ready). Entries with neither field meeting its threshold are dropped from every source pool. Filtered counts are summarised in the build log; individual entries are not listed.
- **`sources.<filename>`** — set to `false` to skip fetching from that source AND skip writing its output file. The on-disk file is left at its last committed state so subscribers don't see a sudden empty repo. `default:` controls behaviour for sources not explicitly listed.

### plugins.yml — our own plugins

For each entry, the script fetches the latest stable + latest pre-release from GitHub, downloads the embedded `<Plugin>.json` manifest from the release assets, and merges the data into `pluginmaster.json`. Stable and testing pointers are reconciled per the Dalamud-spec semantics:

| Plugin's release state | `DownloadLinkInstall` | `DownloadLinkTesting` |
|---|---|---|
| Only stable | → stable | → stable (testers see the same build) |
| Stable + newer pre-release | → stable (unchanged) | → pre-release |
| Pre-release older than stable | → stable | → stable (no downgrade for testers) |
| Only pre-release (never stable) | → pre-release | → pre-release; entry marked `IsTestingExclusive: true` |

### external-repos.yml — third-party Dalamud repos

Each entry is a URL to another Dalamud repo's `pluginmaster.json` (or single-plugin manifest). The script fetches each, folds every entry into the pool, and writes them to `common-repo.json` (and `all-repo.json`).

Unreachable repos (down, bad JSON, rate-limited) log a warning and are skipped; the rest of the rebuild keeps going.
Sources that remain unavailable are moved to `sources/offline-repos.yml` with
their original URL preserved. They are probed on later runs and can be restored
automatically if the upstream repository returns.

### external-plugins.yml — disabled official-plugin import

This source is retained for compatibility but official Dalamud plugins are no longer imported or re-published. The official PluginMaster (`https://kamori.goats.dev/Plugin/PluginMaster`) is used only as a deny-list to remove official plugins accidentally found in third-party feeds.

### external-repos-gen.yml — auto-discovered third-party repos

Same format and handling as `external-repos.yml`, but **generated** by trawling community aggregators (Akurosia's `MyCustomDalamudPluginRepoCollection`, the Puni.sh directory, GitHub code-search for the `TestingDalamudApiLevel` / `Punchline` fields). Hundreds of URLs in one file; the curated list stays small.

Entries from this file land in **`gen-repo.json` only** — they are **not** folded into `all-repo.json`. Users who want this wider catalogue subscribe to `gen-repo.json` explicitly in addition to (or instead of) `all-repo.json`.

`full-repo.json` is the complete deduplicated union of all enabled source files,
including the auto-discovered entries from `external-repos-gen.yml`.

### Aetheryte source discovery and category feeds

The build also reads the original `yourShika/AetheryteRepo` `data/sources.json`
as a runtime discovery catalog. URLs already present in this repository, URLs owned by the
`NexusFFXIV` GitHub organization, and Puni URLs are skipped to avoid recursive
imports. Aetheryte sources have lower priority than curated and Puni sources.

The complete deduplicated pool — including `external-repos-gen.yml`, Puni, and
Aetheryte discoveries — is used to create additive feeds in `category-repos/`.
The categories are heuristic and may overlap; `nsfw.json` is an additional
opt-in feed and does not exclude entries from any other feed. Use
`config/category-overrides.yml` for explicit InternalName-to-category mappings.

The generated `STATUS.md` is a compact operational summary and `REPORT.md` is
the detailed Markdown companion to `build-report.json` and the HTML report.

Don't hand-edit — regenerate on demand. Entries are grouped by host, sorted A-Z, and ones that were unreachable at curation time get an inline `# unreachable` comment (the workflow keeps probing them).

## Adding things

### A new NexusFFXIV plugin

1. Add a new entry to `plugins.yml` with `internalName`, `repo`, `icon` (path relative to the plugin repo's `main`).
2. Commit + push (via PR — `main` is branch-protected).
3. Trigger the workflow (or wait for the next cron).

The plugin's own release workflow needs to:

- Upload its DalamudPackager-generated `<InternalName>.json` as a release asset (next to the `.zip`)
- Send a `repository_dispatch` to this repo on tag push (see [PlayerNexusTracker's release workflow](https://github.com/NexusFFXIV/PlayerNexusTracker/blob/main/.github/workflows/release.yml) for the pattern)

### A third-party Dalamud repo or individual plugin

Append the URL to `external-repos.yml`:

```yaml
externalRepos:
  - https://raw.githubusercontent.com/SomeAuthor/SomeRepo/main/pluginmaster.json
```

The URL may point either to a complete repository feed or directly to one
published plugin manifest. A single-plugin manifest is a JSON object containing
at least `InternalName`, a version, an API level, and usable download metadata:

```yaml
externalRepos:
  - https://raw.githubusercontent.com/SomeAuthor/SomePlugin/main/SomePlugin.json
```

Use the raw, stable manifest URL—not a release page, ZIP URL, or authenticated
endpoint. The importer accepts both an array of plugin entries and a single
manifest object. The entry is then deduplicated and published like any other
source; if another feed has the same plugin, the normal version/source priority
rules apply.

Category assignment is best-effort. The catalogue derives categories from the
manifest name, punchline, description, author and tags. If no category matches,
the plugin is published in `misc`; contributors do not need to add a manual
category just to make a new-plugin PR pass validation.

PRs that add repositories to `sources/external-repos.yml` are handled by the
automatic external-repository workflow. It accepts additions to that file
only, requires every new URL to be unique and reachable, validates that each
feed contains valid plugin entries, and previews the generated outputs before
the PR can be merged. After a successful validation the PR is squash-merged
automatically.

The plugins from the added repository are then published in
`common-repo.json`, included in the curated `all-repo.json`, and included in
the complete `full-repo.json`. They do not go into `external-repo.json`;
that file is reserved for the disabled legacy `external-plugins.yml` source.

### What is not supported

Do not add an `InternalName` without a public manifest URL. Direct imports by
`InternalName` from the official PluginMaster are intentionally unsupported.
If Aetheryte lists a direct feed in `data/sources.json`, that URL can be used;
curating it in `external-repos.yml` is preferred when the source should remain
available independently of discovery.
