const state = {
  plugins: [],
  catalogUpdated: "",
  category: "all",
  query: "",
  sort: "name",
  channel: "all",
  api: "all",
  source: "",
  favorites: false,
  lang: localStorage.getItem("nexus-lang") || "en",
};
document.querySelector("#plugin-dialog")?.addEventListener("click", (event) => {
  if (event.target === event.currentTarget) event.currentTarget.close();
});
const copy = {
  en: {
    eyebrow: "NexusFFXIV catalogue",
    heroTitle: "Find your next plugin.",
    heroText:
      "Browse the complete deduplicated catalogue with source-aware filters, icons, testing status and shareable links.",
    filters: "Plugin filters",
    search: "Search plugins",
    searchPlaceholder: "Name, author, description…",
    source: "Source",
    sourcePlaceholder: "Repository or author",
    channel: "Channel",
    apiLabel: "API",
    sort: "Sort",
    all: "All categories",
    stable: "Stable available",
    testing: "Testing available",
    allChannels: "All channels",
    allApi: "All API levels",
    favorites: "Favorites only",
    reset: "Reset",
    sortName: "Name",
    sortUpdated: "Recently updated",
    details: "Details",
    description: "Description",
    detailsSection: "Details",
    sourceRepo: "Source repo",
    category: "Category",
    internalName: "Internal name",
    testingVersion: "Testing version",
    testingApi: "Testing API level",
    gameVersion: "Game version",
    downloads: "Downloads",
    tags: "Tags",
    links: "Links",
    changelog: "Changelog",
    projectPage: "Project page",
    directDownload: "Direct download",
    originalFeed: "Original feed",
    containedFeeds: "Contained in these feeds",
    defaultFeed: "Default feed",
    completeFeed: "Complete catalogue",
    nexusFeed: "NexusFFXIV plugins",
    commonFeed: "Common plugins",
    externalFeed: "External plugins",
    discoveredFeed: "Auto-discovered plugins",
    beta: "BETA",
    unknownAuthor: "Unknown author",
    noFeedInfo: "No feed information available",
    copy: "Copy",
    copied: "Copied ✓",
    dataUnavailable: "Plugin data unavailable.",
    plugins: "plugins",
    summaryHint: "Select a card for details",
    lastUpdated: "Last updated",
    updated: "Updated",
    noResults: "No plugins match these filters.",
    close: "Close",
    author: "Author",
    version: "Version",
    api: "API",
    sourceLabel: "Source",
    sourceUnavailable: "Source unavailable",
    install: "Install",
    testingLink: "Testing build",
    favorite: "Favorite",
    unfavorite: "Remove favorite",
    language: "Deutsch",
    categories: {
      audio: "Audio & Voice",
      automation: "Automation",
      combat: "Combat & Raids",
      crafting: "Crafting & Gathering",
      dev: "Developer & Diagnostics",
      glamour: "Glamour & Character",
      housing: "Housing & Decoration",
      misc: "Miscellaneous",
      nsfw: "NSFW",
      qol: "Quality of Life & UI",
      social: "Social & Roleplay",
    },
  },
  de: {
    eyebrow: "NexusFFXIV-Katalog",
    heroTitle: "Finde dein nächstes Plugin.",
    heroText:
      "Durchsuche den vollständigen, deduplizierten Katalog mit quellenbezogenen Filtern, Icons, Testing-Status und teilbaren Links.",
    filters: "Plugin-Filter",
    search: "Plugins suchen",
    searchPlaceholder: "Name, Autor, Beschreibung …",
    source: "Quelle",
    sourcePlaceholder: "Repository oder Autor",
    channel: "Kanal",
    apiLabel: "API",
    sort: "Sortierung",
    all: "Alle Kategorien",
    stable: "Stable verfügbar",
    testing: "Testing verfügbar",
    allChannels: "Alle Kanäle",
    allApi: "Alle API-Stufen",
    favorites: "Nur Favoriten",
    reset: "Zurücksetzen",
    sortName: "Name",
    sortUpdated: "Zuletzt aktualisiert",
    details: "Details",
    description: "Beschreibung",
    detailsSection: "Details",
    sourceRepo: "Quell-Repository",
    category: "Kategorie",
    internalName: "Interner Name",
    testingVersion: "Testing-Version",
    testingApi: "Testing-API-Stufe",
    gameVersion: "Spielversion",
    downloads: "Downloads",
    tags: "Tags",
    links: "Links",
    changelog: "Änderungen",
    projectPage: "Projektseite",
    directDownload: "Direkter Download",
    originalFeed: "Original-Feed",
    containedFeeds: "Enthalten in diesen Feeds",
    defaultFeed: "Standard-Feed",
    completeFeed: "Vollständiger Katalog",
    nexusFeed: "NexusFFXIV-Plugins",
    commonFeed: "Gemeinsame Plugins",
    externalFeed: "Externe Plugins",
    discoveredFeed: "Automatisch entdeckte Plugins",
    beta: "BETA",
    unknownAuthor: "Unbekannter Autor",
    noFeedInfo: "Keine Feed-Informationen verfügbar",
    copy: "Kopieren",
    copied: "Kopiert ✓",
    dataUnavailable: "Plugin-Daten nicht verfügbar.",
    plugins: "Plugins",
    summaryHint: "Karte für Details auswählen",
    lastUpdated: "Letztes Update",
    updated: "Aktualisiert",
    noResults: "Keine Plugins für diese Filter.",
    close: "Schließen",
    author: "Autor",
    version: "Version",
    api: "API",
    sourceLabel: "Quelle",
    sourceUnavailable: "Quelle nicht verfügbar",
    install: "Installieren",
    testingLink: "Testing-Version",
    favorite: "Favorit",
    unfavorite: "Favorit entfernen",
    language: "English",
    categories: {
      audio: "Audio & Sprache",
      automation: "Automatisierung",
      combat: "Kampf & Raids",
      crafting: "Handwerk & Sammeln",
      dev: "Entwicklung & Diagnose",
      glamour: "Glamour & Charakter",
      housing: "Housing & Einrichtung",
      misc: "Sonstiges",
      nsfw: "NSFW",
      qol: "Komfort & UI",
      social: "Soziales & Rollenspiel",
    },
  },
};
copy.de.categories.qol = "Komfort & UI";
const categoryIcons = {
  combat: "⚔️",
  glamour: "👗",
  automation: "🤖",
  crafting: "⚒️",
  qol: "✨",
  social: "🎭",
  housing: "🏡",
  audio: "🔊",
  dev: "🛠️",
  nsfw: "🔞",
  misc: "📦",
};
const t = () => copy[state.lang];
const categoryLabel = (c) => t().categories[c] || c;
const categoryIcon = (c) => categoryIcons[c] || "📦";
const esc = (s) =>
  String(s ?? "").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ],
  );
const url = (s) => (/^https?:\/\//i.test(String(s || "")) ? String(s) : "");
const formatUpdated = (iso) => {
  if (!iso) return "";
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return "";
  return new Intl.DateTimeFormat(state.lang === "de" ? "de-DE" : "en-US", {
    dateStyle: "medium",
    timeStyle: "short",
  }).format(date);
};
const formatPluginUpdated = (value) => {
  const timestamp = Number(value);
  if (!Number.isFinite(timestamp) || timestamp <= 0) return "";
  const milliseconds = timestamp < 100000000000 ? timestamp * 1000 : timestamp;
  return formatUpdated(new Date(milliseconds).toISOString());
};
const hasTesting = (p) =>
  Boolean(
    p.DownloadLinkTesting ||
    p.TestingAssemblyVersion ||
    p.TestingDalamudApiLevel,
  );
const text = (p) =>
  [
    p.Name,
    p.InternalName,
    p.Author,
    p.Punchline,
    p.Description,
    p.Tags,
    p.RepoUrl,
    p.SourceRepoUrl,
  ]
    .join(" ")
    .toLowerCase();
function params() {
  const p = new URLSearchParams(location.search);
  state.query = p.get("q") || "";
  state.category = p.get("category") || "all";
  state.channel = p.get("channel") || "all";
  state.api = p.get("api") || "all";
  state.source = p.get("source") || "";
  state.sort = p.get("sort") || "name";
  state.favorites = p.get("favorites") === "1";
}
function sync() {
  const p = new URLSearchParams();
  if (state.query) p.set("q", state.query);
  if (state.category !== "all") p.set("category", state.category);
  if (state.channel !== "all") p.set("channel", state.channel);
  if (state.api !== "all") p.set("api", state.api);
  if (state.source) p.set("source", state.source);
  if (state.sort !== "name") p.set("sort", state.sort);
  if (state.favorites) p.set("favorites", "1");
  history.replaceState(
    null,
    "",
    `${location.pathname}${p.toString() ? `?${p}` : ""}`,
  );
}
function favoriteKey(p) {
  return p.InternalName || p.Name;
}
function isFavorite(p) {
  return JSON.parse(localStorage.getItem("nexus-favorites") || "[]").includes(
    favoriteKey(p),
  );
}
function toggleFavorite(p) {
  const keys = new Set(
    JSON.parse(localStorage.getItem("nexus-favorites") || "[]"),
  );
  const key = favoriteKey(p);
  keys.has(key) ? keys.delete(key) : keys.add(key);
  localStorage.setItem("nexus-favorites", JSON.stringify([...keys]));
  render();
}
function filtered() {
  const q = state.query.toLowerCase(),
    source = state.source.toLowerCase();
  let rows = state.plugins.filter(
    (p) =>
      (state.category === "all" ||
        (p.Categories || []).includes(state.category)) &&
      (!q || text(p).includes(q)) &&
      (!source ||
        [p.Author, p.RepoUrl, p.SourceRepoUrl, p.InternalName]
          .join(" ")
          .toLowerCase()
          .includes(source)) &&
      (state.channel === "all" ||
        (state.channel === "testing"
          ? hasTesting(p)
          : Boolean(p.DownloadLinkInstall))) &&
      (state.api === "all" ||
        String(p.DalamudApiLevel || p.TestingDalamudApiLevel || "") ===
          state.api) &&
      (!state.favorites || isFavorite(p)),
  );
  rows.sort((a, b) =>
    state.sort === "updated"
      ? Number(b.LastUpdate || 0) - Number(a.LastUpdate || 0)
      : String(a.Name || a.InternalName).localeCompare(
          String(b.Name || b.InternalName),
        ),
  );
  return rows;
}
function setText(selector, value) {
  const e = document.querySelector(selector);
  if (e) e.textContent = value;
}
function localizeControls(l) {
  document
    .querySelector("#filter-section")
    ?.setAttribute("aria-label", l.filters);
  setText("#hero-eyebrow", l.eyebrow);
  setText("#hero-title", l.heroTitle);
  setText("#hero-text", l.heroText);
  setText("#search-label", l.search);
  setText("#source-label", l.source);
  setText("#channel-label", l.channel);
  setText("#api-label", l.apiLabel);
  setText("#sort-label", l.sort);
  setText("#favorites-label", l.favorites);
  setText("#reset", l.reset);
  setText("#summary-hint", l.summaryHint);
  setText(
    "#last-updated",
    state.catalogUpdated
      ? `${l.lastUpdated}: ${formatUpdated(state.catalogUpdated)}`
      : "",
  );
  const search = document.querySelector("#search");
  if (search) search.placeholder = l.searchPlaceholder;
  const source = document.querySelector("#source");
  if (source) source.placeholder = l.sourcePlaceholder;
  const option = (selector, value, text) => {
    const e = document.querySelector(`${selector} option[value="${value}"]`);
    if (e) e.textContent = text;
  };
  option("#channel", "all", l.allChannels);
  option("#channel", "stable", l.stable);
  option("#channel", "testing", l.testing);
  option("#api", "all", l.allApi);
  option("#sort", "name", l.sortName);
  option("#sort", "updated", l.sortUpdated);
}
function render() {
  const l = t();
  document.documentElement.lang = state.lang;
  localizeControls(l);
  document.querySelector("#search").value = state.query;
  document.querySelector("#source").value = state.source;
  document.querySelector("#favorites").checked = state.favorites;
  document.querySelector("#sort").value = state.sort;
  document.querySelector("#channel").value = state.channel;
  document.querySelector("#api").value = state.api;
  document.querySelector("#language").textContent = l.language;
  const cats = [
    ...new Set(state.plugins.flatMap((p) => p.Categories || [])),
  ].sort();
  document.querySelector("#chips").innerHTML = ["all", ...cats]
    .map(
      (c) =>
        `<button class="chip ${state.category === c ? "active" : ""}" data-cat="${esc(c)}">${c === "all" ? "" : `${categoryIcon(c)} `}${esc(c === "all" ? l.all : categoryLabel(c))}</button>`,
    )
    .join("");
  document.querySelectorAll("[data-cat]").forEach(
    (b) =>
      (b.onclick = () => {
        state.category = b.dataset.cat;
        sync();
        render();
      }),
  );
  const rows = filtered();
  document.querySelector("#count").textContent = `${rows.length} ${l.plugins}`;
  document.querySelector("#plugins").innerHTML =
    rows
      .map((p) => {
        const icon = url(p.IconUrl || p.ImageUrls?.[0]),
          name = String(p.Name || p.InternalName || ""),
          description = String(p.Punchline || p.Description || ""),
          updated = formatPluginUpdated(p.LastUpdate);
        return `<article class="plugin-card"><div class="card-head"><div class="icon-wrap">${icon ? `<img class="plugin-icon" src="${esc(icon)}" alt="" loading="lazy" onerror="this.onerror=null;this.outerHTML='<span class=&quot;icon-fallback&quot; aria-hidden=&quot;true&quot;>✦</span>'">` : '<span class="icon-fallback" aria-hidden="true">✦</span>'}</div><div class="card-title"><h2 title="${esc(name)}">${esc(name)}</h2><p title="${esc(description)}">${esc(description)}</p></div><button class="favorite" data-fav="${esc(favoriteKey(p))}" aria-label="${isFavorite(p) ? l.unfavorite : l.favorite}" title="${isFavorite(p) ? l.unfavorite : l.favorite}">${isFavorite(p) ? "★" : "☆"}</button></div><div class="badges">${(
          p.Categories || []
        )
          .slice(0, 3)
          .map(
            (c) =>
              `<span class="badge">${categoryIcon(c)} ${esc(categoryLabel(c))}</span>`,
          )
          .join(
            "",
          )}<span class="badge muted-badge">API ${esc(p.DalamudApiLevel || p.TestingDalamudApiLevel || "?")}</span></div><div class="card-footer"><p class="card-meta">${esc(p.Author || "Unknown author")} · ${esc(p.AssemblyVersion || "")}</p><button class="details" data-plugin="${esc(favoriteKey(p))}">${l.details} <span aria-hidden="true">→</span></button></div></article>`;
      })
      .join("") ||
    `<div class="empty" role="status"><strong>${l.noResults}</strong><button id="empty-reset">${l.reset}</button></div>`;
  document.querySelectorAll("#plugins .plugin-card").forEach((card) => {
    const details = card.querySelector(".details");
    const plugin = state.plugins.find(
      (p) => favoriteKey(p) === details?.dataset.plugin,
    );
    const updated = plugin && formatPluginUpdated(plugin.LastUpdate);
    const meta = card.querySelector(".card-meta");
    if (meta && plugin && !plugin.Author) {
      meta.textContent = `${l.unknownAuthor} · ${plugin.AssemblyVersion || ""}`;
    }
    if (!details || !updated) return;
    const update = document.createElement("p");
    update.className = "card-updated";
    update.textContent = `${l.updated}: ${updated}`;
    card.querySelector(".card-footer")?.insertBefore(update, details);
  });
  document
    .querySelectorAll("[data-fav]")
    .forEach(
      (b) =>
        (b.onclick = () =>
          toggleFavorite(
            state.plugins.find((p) => favoriteKey(p) === b.dataset.fav),
          )),
    );
  document
    .querySelectorAll("[data-plugin]")
    .forEach(
      (b) =>
        (b.onclick = () =>
          openPlugin(
            state.plugins.find((p) => favoriteKey(p) === b.dataset.plugin),
          )),
    );
  document.querySelector("#empty-reset")?.addEventListener("click", reset);
}
function openPlugin(p) {
  if (!p) return;
  const l = t();
  const icon = url(p.IconUrl || p.ImageUrls?.[0]);
  const project = url(p.RepoUrl || p.SourceRepoUrl);
  const updated = formatPluginUpdated(p.LastUpdate);
  const categories = (p.Categories || []).filter(Boolean);
  const tags = Array.isArray(p.Tags) ? p.Tags.join(", ") : String(p.Tags || "");
  const testing = p.TestingAssemblyVersion || p.IsTestingExclusive;
  const sourceRepoLabel = (value) => {
    try {
      const parsed = new URL(value);
      return parsed.pathname
        .replace(/^\//, "")
        .replace(/\.git$/, "")
        .split("/")
        .filter(Boolean)
        .join(" / ");
    } catch {
      return value;
    }
  };
  const detailRow = (label, value) =>
    value === undefined || value === null || value === ""
      ? ""
      : `<div><span>${esc(label)}</span><strong>${value}</strong></div>`;
  const feedLabel = (feed) => {
    if (feed.Id === "all") return `⭐ ${l.defaultFeed}`;
    if (feed.Id === "full") return `🌐 ${l.completeFeed}`;
    if (feed.Id === "pluginmaster") return l.nexusFeed;
    if (feed.Id === "common") return l.commonFeed;
    if (feed.Id === "external") return l.externalFeed;
    if (feed.Id === "gen") return l.discoveredFeed;
    return `${categoryIcon(feed.Id)} ${categoryLabel(feed.Id)}`;
  };
  const feeds = (
    Array.isArray(p.FeedMembership)
      ? p.FeedMembership
      : p.FeedMembership
        ? [p.FeedMembership]
        : []
  ).filter((feed) => feed && url(feed.Url));
  const categoryMarkup = categories.length
    ? `<div class="detail-categories">${categories.map((c) => `<span class="badge">${categoryIcon(c)} ${esc(categoryLabel(c))}</span>`).join("")}</div>`
    : "";
  const links = [];
  if (project) {
    links.push(
      `<a class="secondary" href="${esc(project)}" target="_blank" rel="noopener noreferrer">${l.projectPage}</a>`,
    );
  }
  if (url(p.DownloadLinkInstall)) {
    links.push(
      `<a class="primary" href="${esc(p.DownloadLinkInstall)}" target="_blank" rel="noopener noreferrer">${l.directDownload}</a>`,
    );
  }
  if (url(p.DownloadLinkTesting)) {
    links.push(
      `<a class="secondary" href="${esc(p.DownloadLinkTesting)}" target="_blank" rel="noopener noreferrer">${l.testingLink}</a>`,
    );
  }
  if (url(p.SourceFeedUrl)) {
    links.push(
      `<a class="secondary" href="${esc(p.SourceFeedUrl)}" target="_blank" rel="noopener noreferrer">${l.originalFeed}</a>`,
    );
  }
  const details = [
    detailRow(
      l.sourceRepo,
      project
        ? `<a href="${esc(project)}" target="_blank" rel="noopener noreferrer">${esc(sourceRepoLabel(project))}</a>`
        : "",
    ),
    detailRow(l.author, esc(p.Author || "")),
    detailRow(
      l.category,
      categories
        .map((c) => `${categoryIcon(c)} ${esc(categoryLabel(c))}`)
        .join(", "),
    ),
    detailRow(l.internalName, `<code>${esc(p.InternalName || "")}</code>`),
    detailRow(
      l.version,
      `<code>${esc(p.AssemblyVersion || "")}</code>${testing ? ` · ${esc(l.testingLink)}` : ""}`,
    ),
    detailRow(
      l.testingVersion,
      p.TestingAssemblyVersion
        ? `<code>${esc(p.TestingAssemblyVersion)}</code>`
        : "",
    ),
    detailRow(l.api, esc(p.DalamudApiLevel)),
    detailRow(l.testingApi, esc(p.TestingDalamudApiLevel)),
    detailRow(l.gameVersion, esc(p.ApplicableVersion)),
    detailRow(l.downloads, esc(p.DownloadCount)),
    detailRow(l.updated, esc(updated)),
    detailRow(l.tags, esc(tags)),
  ].join("");
  const feedMarkup = `<div class="feed-details"><div class="feed-summary">${esc(l.containedFeeds)} <span class="feed-count">${feeds.length}</span></div>${feeds.length ? `<div class="feed-list">${feeds.map((feed) => `<div class="feed-row"><div><span>${esc(feedLabel(feed))}</span><code title="${esc(feed.Url)}">${esc(feed.Url)}</code></div><button type="button" class="copy-button" data-copy-url="${esc(feed.Url)}">${l.copy}</button></div>`).join("")}</div>` : `<p class="muted feed-empty">${esc(l.noFeedInfo)}</p>`}</div>`;
  const d = document.querySelector("dialog");
  d.innerHTML = `<form method="dialog" class="detail"><button class="dialog-close" aria-label="${l.close}">×</button><div class="detail-top">${icon ? `<img class="detail-icon" src="${esc(icon)}" alt="">` : '<span class="icon-fallback detail-icon-fallback" aria-hidden="true">✦</span>'}<div><div class="detail-title-line">${testing ? `<span class="testing-badge">${l.beta}</span>` : ""}<h2>${esc(p.Name || p.InternalName)}</h2></div><p class="muted">${esc(p.Author || l.unknownAuthor)}</p>${categoryMarkup}</div></div><section class="detail-section"><h3>${l.description}</h3><p class="description">${esc(p.Description || p.Punchline || "")}</p></section><section class="detail-section"><h3>${l.detailsSection}</h3><div class="detail-grid">${details}</div></section>${p.Changelog || p.TestingChangelog ? `<section class="detail-section"><h3>${l.changelog}</h3><p class="description muted">${esc(p.TestingChangelog || p.Changelog)}</p></section>` : ""}${links.length ? `<section class="detail-section"><h3>${l.links}</h3><div class="detail-actions">${links.join("")}</div></section>` : ""}<section class="detail-section feeds-section">${feedMarkup}</section><div class="detail-actions"><button type="button" class="secondary" id="dialog-favorite">${isFavorite(p) ? l.unfavorite : l.favorite}</button></div></form>`;
  const fallbackCopy = (value) => {
    const textarea = document.createElement("textarea");
    textarea.value = value;
    textarea.setAttribute("readonly", "");
    textarea.style.position = "fixed";
    textarea.style.opacity = "0";
    document.body.appendChild(textarea);
    textarea.select();
    const copied = document.execCommand("copy");
    textarea.remove();
    return copied;
  };
  d.querySelectorAll("[data-copy-url]").forEach((button) => {
    button.addEventListener("click", async () => {
      const value = button.dataset.copyUrl;
      let copied = false;
      try {
        if (navigator.clipboard?.writeText) {
          await navigator.clipboard.writeText(value);
          copied = true;
        }
      } catch {
        copied = false;
      }
      if (!copied) copied = fallbackCopy(value);
      if (copied) {
        button.textContent = l.copied;
        window.setTimeout(() => (button.textContent = l.copy), 1600);
      }
    });
  });
  d.showModal();
  d.querySelector("#dialog-favorite").onclick = () => {
    toggleFavorite(p);
    d.close();
  };
  const clean = new URL(location.href);
  clean.searchParams.set("plugin", favoriteKey(p));
  history.replaceState(null, "", clean);
}
function reset() {
  state.query = "";
  state.category = "all";
  state.channel = "all";
  state.api = "all";
  state.source = "";
  state.sort = "name";
  state.favorites = false;
  sync();
  render();
}
async function init() {
  params();
  const [plugins, report] = await Promise.all([
    fetch("data/plugins.json").then((r) => r.json()),
    fetch("data/report.json")
      .then((r) => (r.ok ? r.json() : {}))
      .catch(() => ({})),
  ]);
  state.plugins = plugins;
  state.catalogUpdated = report.GeneratedAt || "";
  ["search", "source", "sort", "channel", "api", "favorites"].forEach((id) =>
    document
      .querySelector(`#${id}`)
      .addEventListener(id === "favorites" ? "change" : "input", (e) => {
        if (id === "favorites") state.favorites = e.target.checked;
        else state[id] = e.target.value;
        sync();
        render();
      }),
  );
  document.querySelector("#reset").onclick = reset;
  document.querySelector("#language").onclick = () => {
    state.lang = state.lang === "en" ? "de" : "en";
    localStorage.setItem("nexus-lang", state.lang);
    render();
  };
  render();
  const deep = new URLSearchParams(location.search).get("plugin");
  if (deep) openPlugin(state.plugins.find((p) => favoriteKey(p) === deep));
}
// Search uses the public `query` state key; keep this capture listener ahead of
// the generic control handler so typing and paste are not reset by render().
document.querySelector("#search")?.addEventListener(
  "input",
  (e) => {
    state.query = e.target.value;
    sync();
    render();
  },
  { capture: true },
);
init().catch((e) => {
  document.querySelector("#plugins").innerHTML =
    `<div class="empty" role="alert">${esc(t().dataUnavailable)}</div>`;
  console.error(e);
});
