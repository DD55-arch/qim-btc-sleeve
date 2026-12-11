// www/rule_lab.js: draw /api/rule_lab. No finance maths here (AGENTS.md rule 3):
// every number comes from the API, which reads the evidence/ files. Only formatting happens here.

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

const ROWS = [
  ["CAGR", (m) => fmtPct(m.cagr)],
  ["Annualised volatility", (m) => fmtPct(m.vol)],
  ["Sharpe ± SE (annual)", (m) => fmtSharpe(m.sharpe, m.sharpe_se)],
  ["Maximum drawdown", (m) => fmtPct(m.mdd)],
  ["Time in market (avg. w)", (m) => fmtPct(m.avg_position, 1)],
  ["Turnover per year", (m) => fmtNum(m.turnover_per_year)],
  ["Switches > 5 pp", (m) => fmtInt(m.sw_5pp)],
];

const state = { data: null, cost: "c01", chart: null, diagSample: "TRAIN" };

function drawTables() {
  const d = state.data;
  for (const s of d.samples) {
    const c = s.costs[state.cost];
    $(`title-${s.sample}`).textContent =
      `${s.sample[0].toUpperCase()}${s.sample.slice(1)}: ${s.window_start} to ${s.window_end} (${s.n} months)`;
    const body = ROWS.map(([label, f]) =>
      `<tr><td>${label}</td><td class="cell-num">${f(c.rule)}</td><td class="cell-num">${f(s.benchmark)}</td></tr>`).join("");
    $(`table-${s.sample}`).innerHTML =
      `<thead><tr><th>${escapeHtml(d.cost_labels[state.cost])}</th><th>Rule</th><th>Benchmark</th></tr></thead>` +
      `<tbody>${body}<tr><td>Sharpe difference (rule − benchmark) [95% interval]</td>` +
      `<td class="cell-num" colspan="2">${fmtInterval(c.diff)}</td></tr></tbody>`;
  }
}

function drawChart() {
  const w = state.data.wealth;
  const datasets = [
    { label: `Rule (${state.data.cost_labels[state.cost]})`, data: w[state.cost], borderColor: "#b5651d", backgroundColor: "#b5651d" },
    { label: "Benchmark 57/38/5, always invested", data: w.benchmark, borderColor: "#2f5d8a", backgroundColor: "#2f5d8a" },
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
  $("trial-detail").textContent = `train ${d.trials.train} · validation ${d.trials.validation} · test ${d.trials.test}`;
  $("test-opened").textContent = `Opened once on ${d.test_opened_at}, after tag freeze-ga2.`;
  const v = $("verdict-text");
  if (d.verdict.written) {
    v.textContent = d.verdict.text;
    v.classList.remove("verdict-empty");
  } else {
    v.textContent = "Not written yet: the team writes the verdict in RESULT_CARD.md, section \"Verdict\".";
  }
}

// ---- Final project sections (files shown as they are; formatting only) -------------------------
const fmtP = (x) => (isNum(x) ? (x < 0.0001 ? "< 0.0001" : x.toFixed(4)) : "–");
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
  if (!d) { $("table-diagnostics").innerHTML = "<tbody><tr><td>evidence/diagnostics.csv not found.</td></tr></tbody>"; return; }
  let body = "";
  for (let i = 0; i < d.sample.length; i += 1) {
    if (d.sample[i] !== state.diagSample) continue;
    const isForecast = d.test[i].startsWith("Forecast");
    const stat = isForecast && d.test[i].endsWith("RMSE") ? fmtNum(d.statistic[i], 4)
      : isForecast ? fmtNum(d.statistic[i], 3) : fmtNum(d.statistic[i], 2);
    body += `<tr><td>${escapeHtml(d.series[i])}</td><td>${escapeHtml(d.test[i])}</td>` +
      `<td class="cell-num">${fmtInt(d.lag[i])}</td><td class="cell-num">${fmtInt(d.n[i])}</td>` +
      `<td class="cell-num">${stat}</td><td class="cell-num">${fmtP(d.p_value[i])}</td></tr>`;
  }
  $("table-diagnostics").innerHTML =
    "<thead><tr><th>Series</th><th>Test</th><th>Lag</th><th>n</th><th>Statistic / value</th><th>p-value</th></tr></thead>" +
    `<tbody>${body}</tbody>`;
}

function drawFinal() {
  const f = state.data.final;
  drawDiagnostics();
  if (f.rolling_corr) {
    const c = f.rolling_corr;
    lineChart("chart-corr", c.date, [["SPY–BTC", c.SPY_BTC, "#b5651d"], ["SPY–BOND", c.SPY_BOND, "#2f5d8a"],
      ["BTC–BOND", c.BTC_BOND, "#6b8e23"]], (v) => fmtNum(v));
  }
  if (f.rolling_vol) {
    const v = f.rolling_vol;
    lineChart("chart-vol", v.date, [["Portfolio 57/38/5", v.portfolio_57_38_5, "#2f5d8a"], ["BTC", v.BTC, "#b5651d"]],
      (y) => fmtPct(y, 0));
  }
  if (f.ledger) {
    const l = f.ledger;
    const rows = l.date.map((_, i) => `<tr><td>${escapeHtml(l.date[i])}</td><td>${escapeHtml(l.data_through[i])}</td>` +
      `<td class="cell-num">${fmtPct(l.signal_sigma_hat[i])}</td><td class="cell-num">${fmtPct(l.position_w[i], 1)}</td>` +
      `<td><code>${escapeHtml(l.commit_hash[i].slice(0, 7))}</code></td></tr>`).join("");
    $("table-ledger").innerHTML = "<thead><tr><th>Written</th><th>Data through</th><th>Signal: forecast σ (annual)</th>" +
      "<th>Position w next month</th><th>Commit</th></tr></thead>" + `<tbody>${rows}</tbody>`;
  }
  if (f.fresh_e1) {
    const e = f.fresh_e1;
    $("fresh-file").textContent = `File: ${f.fresh_file || "–"} · months ${e.window_start[0]} to ${e.window_end[0]} (${e.n[0]})`;
    const FRESH_ROWS = [
      ["CAGR", (i) => fmtPct(e.cagr[i])],
      ["Annualised volatility", (i) => fmtPct(e.vol[i])],
      ["Sharpe ± SE (annual)", (i) => fmtSharpe(e.sharpe[i], e.sharpe_se[i])],
      ["Maximum drawdown", (i) => fmtPct(e.mdd[i])],
      ["Worst month", (i) => `${fmtPct(e.worst_month[i])} (${escapeHtml(e.worst_month_date[i])})`],
      ["5% VaR (monthly)", (i) => fmtPct(e.var_5[i])],
      ["Time in market (avg. w)", (i) => fmtPct(e.avg_position[i], 1)],
      ["Sharpe difference vs buy-and-hold [95% interval]",
        (i) => fmtInterval({ diff: e.sharpe_diff_vs_bh[i], lower: e.diff_ci_lower[i], upper: e.diff_ci_upper[i] })],
    ];
    const head = e.series.map((s) => `<th>${escapeHtml(s)}</th>`).join("");
    const body = FRESH_ROWS.map(([label, g]) =>
      `<tr><td>${label}</td>${e.series.map((_, i) => `<td class="cell-num">${g(i)}</td>`).join("")}</tr>`).join("");
    $("table-fresh").innerHTML = `<thead><tr><th></th>${head}</tr></thead><tbody>${body}</tbody>`;
  }
}

async function init() {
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
    $("error-banner").textContent = `Could not load the Rule Lab data: ${e.message}`;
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
