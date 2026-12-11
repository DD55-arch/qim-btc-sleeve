// static_src/about.js: fill the About page from data/about.json (written by R/build_static.R). Text only.
"use strict";

(async function () {
  const $ = (id) => document.getElementById(id);
  try {
    const r = await fetch("data/about.json");
    if (!r.ok) throw new Error(`data/about.json: ${r.status}`);
    const a = await r.json();
    $("q-ga1").textContent = a.question_ga1;
    $("q-rule").textContent = a.question_rule;
    $("rule").textContent = a.rule_sentence;
    $("verdict").textContent = a.verdict || "Not written yet.";
    $("verdict-source").textContent = `Source: ${a.verdict_source}, as written by the team.`;
    for (const l of a.links) {
      const li = document.createElement("li");
      const link = document.createElement("a");
      link.href = l.url; link.textContent = l.label;
      li.appendChild(link);
      $("links").appendChild(li);
    }
    $("local-app").textContent = `Full local app: ${a.local_app}.`;
  } catch (e) {
    $("error-banner").textContent = `Could not load the About data: ${e.message}`;
    $("error-banner").hidden = false;
  }
}());
