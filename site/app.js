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
      audio: "Audio",
      automation: "Automation",
      combat: "Combat",
      crafting: "Crafting",
      dev: "Development",
      glamour: "Glamour",
      housing: "Housing",
      misc: "Miscellaneous",
      nsfw: "NSFW",
      qol: "Quality of life",
      social: "Social",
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
      audio: "Audio",
      automation: "Automatisierung",
      combat: "Kampf",
      crafting: "Handwerk",
      dev: "Entwicklung",
      glamour: "Glamour",
      housing: "Unterkunft",
      misc: "Sonstiges",
      nsfw: "NSFW",
      qol: "Lebensqualität",
      social: "Soziales",
    },
  },
};
copy.de.categories.qol = "Komfort";
const t = () => copy[state.lang];
const categoryLabel = (c) => t().categories[c] || c;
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
        `<button class="chip ${state.category === c ? "active" : ""}" data-cat="${esc(c)}">${esc(c === "all" ? l.all : categoryLabel(c))}</button>`,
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
          .map((c) => `<span class="badge">${esc(categoryLabel(c))}</span>`)
          .join(
            "",
          )}<span class="badge muted-badge">API ${esc(p.DalamudApiLevel || p.TestingDalamudApiLevel || "?")}</span></div><p class="card-meta">${esc(p.Author || "Unknown author")} · ${esc(p.AssemblyVersion || "")}</p><button class="details" data-plugin="${esc(favoriteKey(p))}">${l.details} <span aria-hidden="true">→</span></button></article>`;
      })
      .join("") ||
    `<div class="empty" role="status"><strong>${l.noResults}</strong><button id="empty-reset">${l.reset}</button></div>`;
  document.querySelectorAll("#plugins .plugin-card").forEach((card) => {
    const details = card.querySelector(".details");
    const plugin = state.plugins.find(
      (p) => favoriteKey(p) === details?.dataset.plugin,
    );
    const updated = plugin && formatPluginUpdated(plugin.LastUpdate);
    if (!details || !updated) return;
    const update = document.createElement("p");
    update.className = "card-updated";
    update.textContent = `${l.updated}: ${updated}`;
    card.insertBefore(update, details);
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
  const l = t(),
    icon = url(p.IconUrl || p.ImageUrls?.[0]),
    source = url(p.RepoUrl || p.SourceRepoUrl),
    updated = formatPluginUpdated(p.LastUpdate);
  const d = document.querySelector("dialog");
  d.innerHTML = `<form method="dialog" class="detail"><button class="dialog-close" aria-label="${l.close}">×</button><div class="detail-top">${icon ? `<img class="detail-icon" src="${esc(icon)}" alt="">` : ""}<div><p class="eyebrow">${esc(p.InternalName || "")}</p><h2>${esc(p.Name || p.InternalName)}</h2><p class="muted">${esc(p.Punchline || "")}</p></div></div><div class="detail-grid"><div><span>${l.author}</span><strong>${esc(p.Author || "—")}</strong></div><div><span>${l.version}</span><strong>${esc(p.AssemblyVersion || "—")}</strong></div><div><span>${l.api}</span><strong>${esc(p.DalamudApiLevel || p.TestingDalamudApiLevel || "—")}</strong></div><div><span>${l.sourceLabel}</span><strong>${source ? `<a href="${esc(source)}" target="_blank" rel="noopener noreferrer">${esc(source)}</a>` : l.sourceUnavailable}</strong></div></div><p class="description">${esc(p.Description || "")}</p><div class="detail-actions">${url(p.DownloadLinkInstall) ? `<a class="primary" href="${esc(p.DownloadLinkInstall)}">${l.install}</a>` : ""}${url(p.DownloadLinkTesting) ? `<a class="secondary" href="${esc(p.DownloadLinkTesting)}">${l.testingLink}</a>` : ""}<button type="button" class="secondary" id="dialog-favorite">${isFavorite(p) ? l.unfavorite : l.favorite}</button></div></form>`;
  if (updated) {
    const update = document.createElement("div");
    update.innerHTML = `<span>${l.updated}</span><strong>${esc(updated)}</strong>`;
    d.querySelector(".detail-grid")?.append(update);
  }
  d.showModal();
  document.querySelector("#dialog-favorite").onclick = () => {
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
    '<div class="empty" role="alert">Plugin data unavailable.</div>';
  console.error(e);
});
