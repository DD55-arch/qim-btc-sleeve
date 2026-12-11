// www/final.js: draw the Final project page from /api/rule_lab (its "final" block). No finance maths here
// (AGENTS.md rule 3): every number comes from the API, which reads the files as they are (evidence/diagnostics.csv,
// rolling_corr.csv, rolling_vol.csv, forward_ledger.csv, evidence/fresh/). Only formatting happens here.
// Words come from i18n.json through I18N.t / I18N.tr (i18n.js).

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
const fmtP = (x) => (isNum(x) ? (x < 0.0001 ? "< 0.0001" : x.toFixed(4)) : "–");
const fmtSharpe = (s, se) => (isNum(se) ? `${fmtNum(s)} ± ${fmtNum(se)}` : fmtNum(s));
const fmtInterval = (d) => (isNum(d.lower) ? `${fmtNum(d.diff)} [${fmtNum(d.lower)}, ${fmtNum(d.upper)}]` : fmtNum(d.diff));
const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// Chart colours (gold theme). Data are never changed here.
const GOLD = "#F7931A";
const GOLD2 = "#D4A017";
const BLUE = "#8fb3d9";
const GREEN = "#9ccc65";

// One plain sentence per test (i18n.json keys), by the test name in evidence/diagnostics.csv.
const EXPLAIN = {
  "Ljung-Box returns": "fin.x_lb",
  "Ljung-Box squared returns": "fin.x_lb2",
  "ARCH-LM (n*R^2)": "fin.x_arch",
  "Forecast SD12: corr(sigma_hat_t, |r_t+1|*sqrt12)": "fin.x_fc_corr",
  "Forecast SD12: RMSE": "fin.x_fc_rmse",
  "Forecast naive constant: corr": "fin.x_naive_corr",
  "Forecast naive constant: RMSE": "fin.x_naive_rmse",
};

const state = { data: null, diagSample: "TRAIN", corrChart: null, volChart: null, freshChart: null };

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
    const what = EXPLAIN[d.test[i]] ? I18N.t(EXPLAIN[d.test[i]]) : "";
    body += `<tr><td>${escapeHtml(I18N.tr(d.series[i]))}</td><td class="cell-text">${escapeHtml(I18N.tr(d.test[i]))}</td>` +
      `<td class="cell-wrap">${escapeHtml(what)}</td>` +
      `<td class="cell-num">${fmtInt(d.lag[i])}</td><td class="cell-num">${fmtInt(d.n[i])}</td>` +
      `<td class="cell-num">${stat}</td><td class="cell-num">${fmtP(d.p_value[i])}</td></tr>`;
  }
  $("table-diagnostics").innerHTML =
    `<thead><tr>${["rl.d_series", "rl.d_test", "fin.d_what"].map((k) => `<th class="cell-text">${escapeHtml(I18N.t(k))}</th>`).join("")}` +
    `<th>${escapeHtml(I18N.t("rl.d_lag"))}</th><th>n</th>` +
    `${["rl.d_stat", "rl.d_p"].map((k) => `<th>${escapeHtml(I18N.t(k))}</th>`).join("")}</tr></thead>` +
    `<tbody>${body}</tbody>`;
}

function drawFinal() {
  const f = state.data.final;
  drawDiagnostics();
  if (f.rolling_corr && !state.corrChart) {
    const c = f.rolling_corr;
    state.corrChart = lineChart("chart-corr", c.date, [["SPY–BTC", c.SPY_BTC, GOLD], ["SPY–BOND", c.SPY_BOND, BLUE],
      ["BTC–BOND", c.BTC_BOND, GREEN]], (v) => fmtNum(v));
  }
  if (f.rolling_vol) {
    const v = f.rolling_vol;
    if (!state.volChart) {
      state.volChart = lineChart("chart-vol", v.date, [["Portfolio 57/38/5", v.portfolio_57_38_5, BLUE], ["BTC", v.BTC, GOLD]],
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
  if (f.fresh_wealth) {
    const w = f.fresh_wealth;
    if (!state.freshChart) {
      state.freshChart = lineChart("chart-fresh", w.date, [["Rule SD-12 net 0.1%", w.rule_net, GOLD2], ["Buy-and-hold", w.buy_hold, BLUE]],
        (y) => `$${y.toFixed(2)}`);
    }
    state.freshChart.data.datasets[0].label = I18N.tr("Rule SD-12 net 0.1%");
    state.freshChart.data.datasets[1].label = I18N.tr("Buy-and-hold");
    state.freshChart.update();
  }
}

async function init() {
  await I18N.ready;
  I18N.onChange(() => { if (state.data) drawFinal(); });
  try {
    const response = await fetch("/api/rule_lab");
    const body = await response.json();
    if (!response.ok) throw new Error(body.error || `Request failed (${response.status})`);
    if (!body.final) throw new Error("No final block in /api/rule_lab");
    state.data = body;
    drawFinal();
  } catch (e) {
    $("error-banner").textContent = I18N.t("fin.load_error", { msg: I18N.tr(e.message) });
    $("error-banner").hidden = false;
  }
  for (const r of document.querySelectorAll('input[name="diag-sample"]')) {
    r.addEventListener("change", () => {
      state.diagSample = r.value;
      if (state.data) drawDiagnostics();
    });
  }
}

init();
