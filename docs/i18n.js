// www/i18n.js: RU / EN language switch for every page (local app and static copy).
// Text only: it swaps words, never numbers. Numbers on the page are formatted by the page scripts the same way
// in both languages; sentences with numbers that come from the API are translated by patterns that copy the
// matched parts ($1, $2, ...) unchanged. Texts written by the team stay in English with a one-line Russian
// summary (marked "перевод / translation"). All text lives in i18n.json.

"use strict";

const I18N = (() => {
  const STORE_KEY = "qim-lang";
  let dict = null;
  let lang = "en";
  const hooks = [];
  try {
    const saved = window.localStorage.getItem(STORE_KEY);
    if (saved === "ru" || saved === "en") lang = saved;
  } catch (e) { /* no localStorage (private mode, file://): stay on the default */ }

  const has = (obj, key) => Object.prototype.hasOwnProperty.call(obj, key);
  const fill = (s, vars) => (vars ? s.replace(/\{(\w+)\}/g, (m, k) => (has(vars, k) ? String(vars[k]) : m)) : s);

  // Interface text by key, in the current language (English if a key has no Russian text).
  function t(key, vars) {
    const e = dict && dict.ui[key];
    if (!e) return fill(key, vars);
    return fill(lang === "ru" && e.ru ? e.ru : e.en, vars);
  }

  // A string from the data or the API: exact phrase, else a pattern; otherwise left as it is.
  function tr(s) {
    if (lang === "en" || !dict || typeof s !== "string" || s === "") return s;
    if (has(dict.phrases, s)) return dict.phrases[s];
    for (const p of dict.patterns) {
      const m = new RegExp(p.re).exec(s);
      if (m) return p.ru.replace(/\$(\d)/g, (x, i) => tr(m[Number(i)] || ""));
    }
    return s;
  }

  // A team-written text: the English text as written, plus the Russian summary in Russian mode
  // (only while the summary was written for exactly this text). Returns { text, summary }.
  function team(id, text) {
    const e = dict && dict.team && dict.team[id];
    const summary = lang === "ru" && e && e.en === text ? e.ru_summary : "";
    return { text, summary, label: t("common.translation") };
  }

  function apply() {
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => { el.textContent = t(el.dataset.i18n); });
    document.querySelectorAll("[data-i18n-html]").forEach((el) => { el.innerHTML = t(el.dataset.i18nHtml); });
    document.querySelectorAll("[data-i18n-title]").forEach((el) => { el.title = t(el.dataset.i18nTitle); });
    document.querySelectorAll(".lang-switch button").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.lang === lang)));
  }

  function setLang(next) {
    if (next !== "en" && next !== "ru") return;
    lang = next;
    try { window.localStorage.setItem(STORE_KEY, lang); } catch (e) { /* not saved: fine */ }
    apply();
    for (const f of hooks) f();
  }

  // The switch goes into the top menu (nav.js), else into the header of the page.
  function addSwitch() {
    const host = document.querySelector(".topnav .nav-lang") || document.querySelector(".page-header .wrap") || document.body;
    const box = document.createElement("div");
    box.className = "lang-switch";
    box.setAttribute("role", "group");
    box.setAttribute("aria-label", "Language / Язык");
    for (const code of ["en", "ru"]) {
      const b = document.createElement("button");
      b.type = "button";
      b.dataset.lang = code;
      b.textContent = code.toUpperCase();
      b.addEventListener("click", () => setLang(code));
      box.appendChild(b);
    }
    host.insertBefore(box, host.firstChild);
  }

  const ready = fetch("i18n.json")
    .then((r) => (r.ok ? r.json() : null))
    .then((d) => { dict = d; })
    .catch(() => { dict = null; })
    .then(() => { addSwitch(); apply(); });

  return {
    t, tr, team, setLang, ready,
    lang: () => lang,
    onChange: (f) => { hooks.push(f); },
  };
})();
