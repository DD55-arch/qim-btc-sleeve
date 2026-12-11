// www/rule_lab.js: draw /api/rule_lab. No finance maths here (AGENTS.md rule 3):
// every number comes from the API, which reads the evidence/ files. Only formatting happens here.
// The Final project sections are on final.html (final.js).
// Words come from i18n.json through I18N.t / I18N.tr (i18n.js); team texts stay in English (I18N.team).

"use strict";

const $ = (id) => document.getElementById(id);
const minus = (s) => s.replace("-", "−");
const pctFormat = (digits) => new Intl.NumberFormat("en-US", {
  style: "percent", minimumFractionDigits: digits, maximumFractionDigits: digits,
});
const isNum = (x) => typeof x === "number";
const fmtPct = (x, d = 2) => (isNum(x) ? minus(pctFormat(d).format(x)) : "–");
const fmtNum = (x, d = 2) => (isNum(x) ? minus(x.toFixed(d)) : "–");
const fmtInt = (x) => (isNum(x) ? String(x) : "–");
const fmtSharpe = (s, se) => (isNum(se) ? `${fmtNum(s)} ± ${fmtNum(se)}` : fmtNum(s));
const fmtInterval = (d) => (isNum(d.lower) ? `${fmtNum(d.diff)} [${fmtNum(d.lower)}, ${fmtNum(d.upper)}]` : fmtNum(d.diff));
const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// Labels are i18n.json keys.
const ROWS = [
  ["common.cagr", (m) => fmtPct(m.cagr)],
  ["common.ann_vol", (m) => fmtPct(m.vol)],
  ["rl.sharpe_se", (m) => fmtSharpe(m.sharpe, m.sharpe_se)],
  ["common.mdd", (m) => fmtPct(m.mdd)],
  ["rl.time_in_market", (m) => fmtPct(m.avg_position, 1)],
  ["rl.turnover", (m) => fmtNum(m.turnover_per_year)],
  ["rl.switches", (m) => fmtInt(m.sw_5pp)],
];

const state = { data: null, cost: "c01", chart: null };

function drawTables() {
  const d = state.data;
  for (const s of d.samples) {
    const c = s.costs[state.cost];
    $(`title-${s.sample}`).textContent = I18N.t("rl.sample_title",
      { sample: I18N.t(`rl.${s.sample}`), start: s.window_start, end: s.window_end, n: s.n });
    const body = ROWS.map(([label, f]) =>
      `<tr><td>${escapeHtml(I18N.t(label))}</td><td class="cell-num">${f(c.rule)}</td><td class="cell-num">${f(s.benchmark)}</td></tr>`).join("");
    $(`table-${s.sample}`).innerHTML =
      `<thead><tr><th>${escapeHtml(I18N.tr(d.cost_labels[state.cost]))}</th><th>${escapeHtml(I18N.t("rl.rule"))}</th>` +
      `<th>${escapeHtml(I18N.t("rl.benchmark"))}</th></tr></thead>` +
      `<tbody>${body}<tr><td>${escapeHtml(I18N.t("rl.sharpe_diff"))}</td>` +
      `<td class="cell-num" colspan="2">${fmtInterval(c.diff)}</td></tr></tbody>`;
  }
}

function drawChart() {
  const w = state.data.wealth;
  const datasets = [
    { label: I18N.t("rl.rule_line", { cost: I18N.tr(state.data.cost_labels[state.cost]) }), data: w[state.cost], borderColor: "#F7931A", backgroundColor: "#F7931A" },
    { label: I18N.t("rl.bench_line"), data: w.benchmark, borderColor: "#8fb3d9", backgroundColor: "#8fb3d9" },
  ];
  if (!state.chart) {
    state.chart = new Chart($("chart-wealth"), {
      type: "line",
      data: { labels: w.date, datasets },
      options: {
        responsive: true, maintainAspectRatio: false, animation: false,
        interaction: { mode: "index", intersect: false },
        plugins: {
          legend: { position: "bottom" },
          tooltip: { callbacks: { label: (ctx) => `${ctx.dataset.label}: $${ctx.parsed.y.toFixed(2)}` } },
        },
        scales: { x: { ticks: { maxTicksLimit: 12 } }, y: { ticks: { callback: (v) => `$${v.toFixed(2)}` } } },
        elements: { point: { radius: 0 }, line: { borderWidth: 2 } },
      },
    });
  } else {
    state.chart.data.datasets = datasets;
    state.chart.update();
  }
}

function drawStatic() {
  const d = state.data;
  $("trial-counter").textContent = fmtInt(d.trials.total);
  $("trial-detail").textContent = I18N.t("rl.trial_detail", { a: d.trials.train, b: d.trials.validation, c: d.trials.test });
  $("test-opened").textContent = I18N.t("rl.test_opened", { d: d.test_opened_at });
  const v = $("verdict-text");
  const ru = $("verdict-ru");
  if (d.verdict.written) {
    const tv = I18N.team("verdict", d.verdict.text);   // team text: English as written
    v.textContent = tv.text;
    v.classList.remove("verdict-empty");
    ru.hidden = !tv.summary;
    ru.textContent = tv.summary ? `${tv.label}: ${tv.summary}` : "";
  } else {
    v.textContent = I18N.t("rl.verdict_missing");
    ru.hidden = true;
  }
}

// Language switch: redraw every text from the data already loaded (no new request, same numbers).
function redrawLanguage() {
  if (!state.data) return;
  drawStatic();
  drawTables();
  drawChart();
}

async function init() {
  await I18N.ready;
  I18N.onChange(redrawLanguage);
  try {
    const response = await fetch("/api/rule_lab");
    const body = await response.json();
    if (!response.ok) throw new Error(body.error || `Request failed (${response.status})`);
    state.data = body;
    drawStatic();
    drawTables();
    drawChart();
  } catch (e) {
    $("error-banner").textContent = I18N.t("rl.load_error", { msg: I18N.tr(e.message) });
    $("error-banner").hidden = false;
  }
  for (const r of document.querySelectorAll('input[name="cost"]')) {
    r.addEventListener("change", () => {
      state.cost = r.value;
      if (state.data) { drawTables(); drawChart(); }
    });
  }
}

init();
