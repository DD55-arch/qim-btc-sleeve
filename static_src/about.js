// static_src/about.js: fill the About page from data/about.json (written by R/build_static.R). Text only.
// Words come from i18n.json (www/i18n.js). Team texts (Rule Card question, verdict) stay in English as
// written, with a one-line Russian summary in Russian mode.
"use strict";

(async function () {
  const $ = (id) => document.getElementById(id);
  let a = null;

  const teamText = (id, textEl, ruEl, text) => {
    const tt = I18N.team(id, text);
    $(textEl).textContent = tt.text;
    $(ruEl).hidden = !tt.summary;
    $(ruEl).textContent = tt.summary ? `${tt.label}: ${tt.summary}` : "";
  };

  const draw = () => {
    if (!a) return;
    $("q-ga1").textContent = I18N.tr(a.question_ga1);
    teamText("question_rule", "q-rule", "q-rule-ru", a.question_rule);
    $("rule").textContent = I18N.tr(a.rule_sentence);
    if (a.verdict) teamText("verdict", "verdict", "verdict-ru", a.verdict);
    else $("verdict").textContent = I18N.t("ab.not_written");
    $("verdict-source").textContent = I18N.t("ab.verdict_source", { src: I18N.tr(a.verdict_source) });
    $("links").innerHTML = "";
    for (const l of a.links) {
      const li = document.createElement("li");
      const link = document.createElement("a");
      link.href = l.url; link.textContent = I18N.tr(l.label);
      li.appendChild(link);
      $("links").appendChild(li);
    }
    $("local-app").textContent = I18N.t("ab.local_app", { x: I18N.tr(a.local_app) });
  };

  await I18N.ready;
  I18N.onChange(draw);
  try {
    const r = await fetch("data/about.json");
    if (!r.ok) throw new Error(`data/about.json: ${r.status}`);
    a = await r.json();
    draw();
  } catch (e) {
    $("error-banner").textContent = I18N.t("ab.load_error", { msg: e.message });
    $("error-banner").hidden = false;
  }
}());
