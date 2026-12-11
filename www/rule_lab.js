// www/rule_lab.js: draw /api/rule_lab. No finance maths here (AGENTS.md rule 3):
// every number comes from the API, which reads the evidence/ files. Only formatting happens here.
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

const state = { data: null, cost: "c01", chart: null, diagSample: "TRAIN", corrChart: null, volChart: null };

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
    { label: I18N.t("rl.rule_line", { cost: I18N.tr(state.data.cost_labels[state.cost]) }), data: w[state.cost], borderColor: "#b5651d", backgroundColor: "#b5651d" },
    { label: I18N.t("rl.bench_line"), data: w.benchmark, borderColor: "#2f5d8a", backgroundColor: "#2f5d8a" },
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

// ---- Final project sections (files shown as they are; formatting only) -------------------------
const fmtP = (x) => (isNum(x) ? (x < 0.0001 ? "< 0.0001" : x.toFixed(4)) : "–");
// Charts are made once; a language switch only renames their lines (same data).
const lineChart = (canvas, labels, series, yFmt) => new Chart($(canvas), {
  type: "line",
  data: { labels, datasets: series.map(([label, data, color]) => ({ label, data, borderColor: color, backgroundColor: color, spanGaps: false })) },
  options: {
    responsive: true, maintainAspectRatio: false, animation: false,
    interaction: { mode: "index", intersect: false },
    plugins: { legend: { position: "bottom" },
      tooltip: { callbacks: { label: (ctx) => `${ctx.dataset.label}: ${yFmt(ctx.parsed.y)}` } } },
    scales: { x: { ticks: { maxTicksLimit: 12 } }, y: { ticks: { callback: (v) => yFmt(v) } } },
    elements: { point: { radius: 0 }, line: { borderWidth: 2 } },
  },
});

function drawDiagnostics() {
  const d = state.data.final.diagnostics;
  if (!d) { $("table-diagnostics").innerHTML = `<tbody><tr><td>${escapeHtml(I18N.t("rl.diag_missing"))}</td></tr></tbody>`; return; }
  let body = "";
  for (let i = 0; i < d.sample.length; i += 1) {
    if (d.sample[i] !== state.diagSample) continue;
    const isForecast = d.test[i].startsWith("Forecast");
    const stat = isForecast && d.test[i].endsWith("RMSE") ? fmtNum(d.statistic[i], 4)
      : isForecast ? fmtNum(d.statistic[i], 3) : fmtNum(d.statistic[i], 2);
    body += `<tr><td>${escapeHtml(I18N.tr(d.series[i]))}</td><td>${escapeHtml(I18N.tr(d.test[i]))}</td>` +
      `<td class="cell-num">${fmtInt(d.lag[i])}</td><td class="cell-num">${fmtInt(d.n[i])}</td>` +
      `<td class="cell-num">${stat}</td><td class="cell-num">${fmtP(d.p_value[i])}</td></tr>`;
  }
  $("table-diagnostics").innerHTML =
    `<thead><tr>${["rl.d_series", "rl.d_test", "rl.d_lag"].map((k) => `<th>${escapeHtml(I18N.t(k))}</th>`).join("")}<th>n</th>` +
    `${["rl.d_stat", "rl.d_p"].map((k) => `<th>${escapeHtml(I18N.t(k))}</th>`).join("")}</tr></thead>` +
    `<tbody>${body}</tbody>`;
}

function drawFinal() {
  const f = state.data.final;
  drawDiagnostics();
  if (f.rolling_corr && !state.corrChart) {
    const c = f.rolling_corr;
    state.corrChart = lineChart("chart-corr", c.date, [["SPY–BTC", c.SPY_BTC, "#b5651d"], ["SPY–BOND", c.SPY_BOND, "#2f5d8a"],
      ["BTC–BOND", c.BTC_BOND, "#6b8e23"]], (v) => fmtNum(v));
  }
  if (f.rolling_vol) {
    const v = f.rolling_vol;
    if (!state.volChart) {
      state.volChart = lineChart("chart-vol", v.date, [["Portfolio 57/38/5", v.portfolio_57_38_5, "#2f5d8a"], ["BTC", v.BTC, "#b5651d"]],
        (y) => fmtPct(y, 0));
    }
    state.volChart.data.datasets[0].label = I18N.tr("Portfolio 57/38/5");
    state.volChart.update();
  }
  if (f.ledger) {
    const l = f.ledger;
    const rows = l.date.map((_, i) => `<tr><td>${escapeHtml(l.date[i])}</td><td>${escapeHtml(l.data_through[i])}</td>` +
      `<td class="cell-num">${fmtPct(l.signal_sigma_hat[i])}</td><td class="cell-num">${fmtPct(l.position_w[i], 1)}</td>` +
      `<td><code>${escapeHtml(l.commit_hash[i].slice(0, 7))}</code></td></tr>`).join("");
    $("table-ledger").innerHTML = `<thead><tr>${["rl.l_written", "rl.l_through", "rl.l_signal", "rl.l_position", "rl.l_commit"]
      .map((k) => `<th>${escapeHtml(I18N.t(k))}</th>`).join("")}</tr></thead><tbody>${rows}</tbody>`;
  }
  if (f.fresh_e1) {
    const e = f.fresh_e1;
    $("fresh-file").textContent = I18N.t("rl.fresh_file", { file: f.fresh_file || "–", a: e.window_start[0], b: e.window_end[0], n: e.n[0] });
    const FRESH_ROWS = [
      ["common.cagr", (i) => fmtPct(e.cagr[i])],
      ["common.ann_vol", (i) => fmtPct(e.vol[i])],
      ["rl.sharpe_se", (i) => fmtSharpe(e.sharpe[i], e.sharpe_se[i])],
      ["common.mdd", (i) => fmtPct(e.mdd[i])],
      ["common.worst_month", (i) => `${fmtPct(e.worst_month[i])} (${escapeHtml(e.worst_month_date[i])})`],
      ["rl.var5", (i) => fmtPct(e.var_5[i])],
      ["rl.time_in_market", (i) => fmtPct(e.avg_position[i], 1)],
      ["rl.diff_bh",
        (i) => fmtInterval({ diff: e.sharpe_diff_vs_bh[i], lower: e.diff_ci_lower[i], upper: e.diff_ci_upper[i] })],
    ];
    const head = e.series.map((s) => `<th>${escapeHtml(I18N.tr(s))}</th>`).join("");
    const body = FRESH_ROWS.map(([label, g]) =>
      `<tr><td>${escapeHtml(I18N.t(label))}</td>${e.series.map((_, i) => `<td class="cell-num">${g(i)}</td>`).join("")}</tr>`).join("");
    $("table-fresh").innerHTML = `<thead><tr><th></th>${head}</tr></thead><tbody>${body}</tbody>`;
  }
}

// Language switch: redraw every text from the data already loaded (no new request, same numbers).
function redrawLanguage() {
  if (!state.data) return;
  drawStatic();
  drawTables();
  drawChart();
  drawFinal();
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
    drawFinal();
  } catch (e) {
    $("error-banner").textContent = I18N.t("rl.load_error", { msg: I18N.tr(e.message) });
    $("error-banner").hidden = false;
  }
  for (const r of document.querySelectorAll('input[name="diag-sample"]')) {
    r.addEventListener("change", () => {
      state.diagSample = r.value;
      if (state.data && state.data.final) drawDiagnostics();
    });
  }
  for (const r of document.querySelectorAll('input[name="cost"]')) {
    r.addEventListener("change", () => {
      state.cost = r.value;
      if (state.data) { drawTables(); drawChart(); }
    });
  }
}

init();
