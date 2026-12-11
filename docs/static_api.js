// static_src/static_api.js: the static copy's stand-in for the R API (GitHub Pages has no server).
// It answers the pages' fetch("/api/...") calls with the JSON files that R/build_static.R saved from the
// real API (docs/data/, listed in docs/data/manifest.json). No numbers are computed here: it only builds a
// file name from the request and returns that file with the HTTP status the API gave.
// app.js and rule_lab.js are the local app's files, unchanged.

"use strict";

(function () {
  const realFetch = window.fetch.bind(window);
  let manifestPromise = null;
  const manifest = () => manifestPromise || (manifestPromise = realFetch("data/manifest.json").then((r) => r.json()));
  const answer = (status, text) => new Response(text, { status, headers: { "Content-Type": "application/json" } });
  // Words come from i18n.json (I18N.t, www/i18n.js), loaded before this file.

  window.fetch = async function (input, init) {
    const url = new URL(typeof input === "string" ? input : input.url, window.location.href);
    const m = url.pathname.match(/\/api\/([a-z_]+)$/);
    if (!m) return realFetch(input, init);
    const man = await manifest();
    const keys = man.params[m[1]];
    if (!keys) return answer(404, JSON.stringify({ error: I18N.t("static.not_available", { path: `/api/${m[1]}` }) }));
    // Same file name rule as static_file() in R/build_static.R; the BTC weight is written with 2 decimals.
    const vals = keys.map((k) => {
      const v = url.searchParams.get(k) || "";
      return k === "btc" ? Number(v).toFixed(2) : v;
    });
    const file = `data/${m[1]}${vals.length ? `_${vals.join("_")}` : ""}.json`;
    if (!(file in man.files)) return answer(400, JSON.stringify({ error: I18N.t("static.not_precomputed") }));
    const r = await realFetch(file);
    if (!r.ok) return answer(500, JSON.stringify({ error: I18N.t("static.read_error", { file, status: r.status }) }));
    return answer(man.files[file], await r.text());
  };

  // Static copy: the free start/end month inputs are locked (only the two precomputed windows exist).
  const lock = () => {
    for (const id of ["start", "end"]) {
      const el = document.getElementById(id);
      if (el) { el.disabled = true; el.setAttribute("data-i18n-title", "static.lock_title"); el.title = I18N.t("static.lock_title"); }
    }
    const end = document.getElementById("end");
    if (end && end.parentElement) {
      const p = document.createElement("p");
      p.className = "hint";
      p.setAttribute("data-i18n", "static.lock_hint");
      p.textContent = I18N.t("static.lock_hint");
      end.parentElement.appendChild(p);
    }
  };

  // Banner detail: build date, data date and the two windows, from manifest.json.
  const detail = (man) => {
    const el = document.getElementById("static-detail");
    if (el) {
      el.textContent = I18N.t("static.detail", { built: man.built_at_utc, pulled: man.data_pulled_on,
        fs: man.windows.full.start, fe: man.windows.full.end, ps: man.windows.paper.start, pe: man.windows.paper.end });
    }
  };
  I18N.ready.then(() => {
    lock();
    manifest().then((man) => { detail(man); I18N.onChange(() => detail(man)); }).catch(() => {});
  });
}());
