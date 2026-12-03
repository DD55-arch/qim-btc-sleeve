// www/app.js: fetch JSON from the R API and draw it.
// No finance maths here (AGENTS.md rule 3): every number on screen comes from the API.
// Only formatting happens in this file (percent signs, rounding with toFixed / Intl, string building).

"use strict";

const PAPER_WINDOW = { start: "2014-10", end: "2021-04" };
const COLORS = ["#b5651d", "#2f5d8a", "#7a8696"];   // 60/40 + BTC, 60/40, 100% SPY
const DASH = [[], [], [6, 4]];

const state = { btc: "0.05", start: "", end: "", rebalance: "monthly", currency: "USD", meta: null, sweep: null };
const CURRENCY_SIGN = { USD: "$", KZT: "₸" };
const charts = {};
let latestRequest = 0;
let sliderTimer = null;

// ---- formatting only ---------------------------------------------------------

const $ = (id) => document.getElementById(id);
const minus = (s) => s.replace("-", "−");
const percentFormat = (digits, signed) => new Intl.NumberFormat("en-US", {
  style: "percent", minimumFractionDigits: digits, maximumFractionDigits: digits,
  signDisplay: signed ? "exceptZero" : "auto",
});

function fmtPct(x, digits = 1) {
  if (x === null || x === undefined) return "–";
  return minus(percentFormat(digits, false).format(x));
}

// A difference in fractions shown as percentage points: 0.032 -> "+3.2 pp".
function fmtPp(x, digits = 1) {
  if (x === null || x === undefined) return "–";
  return minus(percentFormat(digits, true).format(x)).replace("%", " pp");
}

function fmtNum(x, digits = 2) {
  if (x === null || x === undefined) return "–";
  return minus(x.toFixed(digits));
}

function fmtDate(d, missing = "–") {
  return d === null || d === undefined || d === "" ? missing : d;
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

// ---- API -----------------------------------------------------------------------

async function getJSON(path, params = {}) {
  const query = new URLSearchParams(params).toString();
  const response = await fetch(query ? `${path}?${query}` : path);
  const body = await response.json();
  if (!response.ok) throw new Error(body.error || `Request failed (${response.status})`);
  return body;
}

function showError(message) {
  const el = $("error-banner");
  el.textContent = message || "";
  el.hidden = !message;
  if (message) {
    // Do not leave numbers from an earlier choice under the new inputs.
    $("headline-sentence").textContent = "No result for this choice: see the message above.";
    $("headline-detail").textContent = "";
    for (const id of ["kpi-dd", "kpi-cagr", "kpi-vol"]) $(id).textContent = "–";
  }
}

// ---- charts ------------------------------------------------------------------

function baseOptions(yFormat) {
  return {
    responsive: true,
    maintainAspectRatio: false,
    animation: false,
    interaction: { mode: "index", intersect: false },
    plugins: {
      legend: { position: "bottom" },
      tooltip: { callbacks: { label: (ctx) => `${ctx.dataset.label}: ${yFormat(ctx.parsed.y)}` } },
    },
    scales: {
      x: { ticks: { maxTicksLimit: 10, autoSkip: true } },
      y: { ticks: { callback: (v) => yFormat(v) } },
    },
    elements: { point: { radius: 0 }, line: { borderWidth: 2 } },
  };
}

function makeCharts() {
  charts.growth = new Chart($("chart-growth"), {
    type: "line", data: { labels: [], datasets: [] },
    options: baseOptions((v) => `${CURRENCY_SIGN[state.currency]}${v.toFixed(2)}`),
  });
  charts.drawdown = new Chart($("chart-drawdown"), {
    type: "line", data: { labels: [], datasets: [] },
    options: baseOptions((v) => fmtPct(v, 0)),
  });
  const sweepOptions = baseOptions((v) => fmtPct(v, 1));
  sweepOptions.elements.point.radius = 3;
  sweepOptions.scales.x.title = { display: true, text: "Bitcoin weight in the portfolio" };
  sweepOptions.scales.x.ticks = { autoSkip: false };   // label every weight 0%..10%
  charts.sweep = new Chart($("chart-sweep"), {
    type: "line", data: { labels: [], datasets: [] }, options: sweepOptions,
  });
}

// Series from /api/results portfolios -> chart datasets (values are used as returned).
function portfolioDatasets(portfolios, field, fill) {
  return portfolios.map((p, i) => ({
    label: p.name,
    data: p[field].map((row) => row.value),
    borderColor: COLORS[i],
    backgroundColor: COLORS[i] + "22",
    borderDash: DASH[i],
    fill: fill && i === 0 ? "origin" : false,
  }));
}

function drawResultCharts(results) {
  const dates = results.portfolios[0].growth.map((row) => row.date);
  charts.growth.data.labels = dates;
  charts.growth.data.datasets = portfolioDatasets(results.portfolios, "growth", false);
  charts.growth.update();
  charts.drawdown.data.labels = dates;
  charts.drawdown.data.datasets = portfolioDatasets(results.portfolios, "drawdown", true);
  charts.drawdown.update();
}

function drawSweepChart() {
  if (!state.sweep) return;
  const rows = state.sweep.sweep;
  const selected = Number(state.btc).toFixed(2);
  const radius = rows.map((r) => (r.w_btc.toFixed(2) === selected ? 7 : 3));
  const series = [
    ["Annualised return (CAGR)", "cagr", "#1f7a4d"],
    ["Annualised volatility", "vol_annual", "#2f5d8a"],
    ["Maximum drawdown", "max_drawdown", "#b42318"],
  ];
  charts.sweep.data.labels = rows.map((r) => fmtPct(r.w_btc, 0));
  charts.sweep.data.datasets = series.map(([label, key, color]) => ({
    label, data: rows.map((r) => r[key]), borderColor: color, backgroundColor: color,
    pointRadius: radius, pointHoverRadius: 8,
  }));
  charts.sweep.update();
}

// ---- tables ------------------------------------------------------------------

const METRIC_ROWS = [
  ["Return", null],
  ["Annualised return (CAGR)", "cagr", fmtPct],
  ["Arithmetic mean return × 12", "ann_mean", fmtPct],
  ["Risk", null],
  ["Annualised volatility (SD × √12)", "vol_annual", fmtPct],
  ["Monthly volatility (SD)", "vol_monthly", (x) => fmtPct(x, 2)],
  ["Maximum drawdown", "max_drawdown", fmtPct],
  ["Drawdown peak (month-end)", "peak_date", (d) => fmtDate(d, "start of window")],
  ["Drawdown trough (month-end)", "trough_date", fmtDate],
  ["Recovered to peak (month-end)", "recovery_date", (d) => fmtDate(d, "not recovered")],
  ["Worst month", "worst_month", fmtPct],
  ["Worst month date", "worst_month_date", fmtDate],
  ["Beta vs SPY", "beta_spy", fmtNum],
  ["Beta standard error", "beta_spy_se", (x) => fmtNum(x, 3)],
  ["Risk-adjusted", null],
  ["Sharpe ratio (annualised)", "sharpe_ann", fmtNum],
  ["Sharpe ratio (monthly)", "sharpe", (x) => fmtNum(x, 3)],
  ["Sortino ratio (annualised)", "sortino_ann", fmtNum],
  ["Sortino ratio (monthly)", "sortino", (x) => fmtNum(x, 3)],
  ["Upside potential ratio", "upside_potential", fmtNum],
  ["Distribution", null],
  ["Skewness", "skewness", fmtNum],
  ["Excess kurtosis", "excess_kurtosis", fmtNum],
  ["Jarque–Bera statistic", "jarque_bera", fmtNum],
  ["Jarque–Bera p-value", "jb_p_value", (x) => fmtNum(x, 3)],
];

// usdOnly: metric keys the API leaves empty in the KZT view (they need the USD risk-free rate).
function renderTable(table, headers, rows, columns, usdOnly = []) {
  const head = `<thead><tr><th>Metric</th>${headers.map((h) => `<th>${escapeHtml(h)}</th>`).join("")}</tr></thead>`;
  const body = rows.map(([label, key, format]) => {
    if (!key) return `<tr class="group"><td colspan="${headers.length + 1}">${escapeHtml(label)}</td></tr>`;
    const show = (v) => (v === null && usdOnly.includes(key) ? "USD only" : format(v));
    const cells = columns.map((c) => `<td>${escapeHtml(show(c[key]))}</td>`).join("");
    return `<tr><td>${escapeHtml(label)}</td>${cells}</tr>`;
  }).join("");
  table.innerHTML = head + `<tbody>${body}</tbody>`;
}

function renderMetricTable(results) {
  const usdOnly = results.currency === "KZT" ? results.usd_only_metrics : [];
  renderTable($("table-metrics"), results.portfolios.map((p) => `${p.name} (${results.currency})`), METRIC_ROWS,
    results.portfolios.map((p) => p.metrics), usdOnly);
}

function renderAssets(assets) {
  const rows = METRIC_ROWS.filter(([, key]) => !["peak_date", "recovery_date", "worst_month_date"].includes(key));
  renderTable($("table-assets"), assets.stats.map((s) => `${s.asset} (${s.ticker})`), rows, assets.stats);

  const names = assets.correlation.assets;
  const head = `<thead><tr><th></th>${names.map((n) => `<th>${escapeHtml(n)}</th>`).join("")}</tr></thead>`;
  const body = assets.correlation.matrix.map((row, i) =>
    `<tr><td><strong>${escapeHtml(names[i])}</strong></td>${row.map((v) => `<td>${fmtNum(v)}</td>`).join("")}</tr>`
  ).join("");
  $("table-corr").innerHTML = head + `<tbody>${body}</tbody>`;
}

// ---- headline --------------------------------------------------------------------

function renderHeadline(results) {
  const h = results.headline;
  $("headline-sentence").textContent = h.sentence;
  $("headline-detail").textContent = h.detail;
  $("kpi-dd").textContent = fmtPp(h.d_max_drawdown);
  $("kpi-cagr").textContent = fmtPp(h.d_cagr);
  $("kpi-vol").textContent = fmtPp(h.d_vol_annual);
  $("kpi-dd").classList.toggle("neg", h.d_max_drawdown < 0);

  const w = results.portfolios[0].weights;
  $("weights-label").textContent =
    `Weights: SPY ${fmtPct(w.SPY, 1)}, BOND ${fmtPct(w.BOND, 1)}, BTC ${fmtPct(w.BTC, 1)} (the 60:40 split of the rest is kept).`;
  const unit = results.currency === "KZT" ? "1 tenge" : "$1";
  $("growth-title").textContent = `Growth of ${unit} (${results.currency})`;
  $("h-window").textContent =
    `${results.window.label} (${results.window.n_months} monthly returns; growth starts at ${unit} on ${results.window.start_price_date}), ${results.rebalance === "monthly" ? "monthly rebalancing" : "buy-and-hold"}, ${results.currency}.`;
  $("h-currency").textContent = results.currency === "KZT"
    ? "KZT: USD results converted with the National Bank of Kazakhstan official USD/KZT rate (see below)."
    : "USD";

  const note = $("currency-note");
  note.hidden = !results.currency_note;
  note.textContent = results.currency_note || "";
}

// ---- honesty panel ---------------------------------------------------------------

function renderHonesty(h, meta) {
  const head = "<thead><tr><th>Series</th><th>Ticker</th><th>Source</th><th>Adjusted</th><th>Currency</th><th>Pulled at (UTC)</th><th>Raw file</th></tr></thead>";
  const body = h.sources.map((s) => `<tr>${[s.series, s.ticker, s.source, s.adjusted, s.currency, s.pulled_at, s.raw_file]
    .map((v) => `<td>${escapeHtml(v)}</td>`).join("")}</tr>`).join("");
  $("table-sources").innerHTML = head + `<tbody>${body}</tbody>`;

  $("h-currency").textContent = h.currency;
  $("h-frequency").textContent = h.frequency;
  $("h-riskfree").textContent = h.risk_free;
  $("h-available").textContent = `${h.window.first_month} to ${h.window.last_month} (${h.window.n_months} monthly returns).`;
  $("h-dropped").textContent = h.dates_dropped_note;
  $("h-survivorship").textContent = h.survivorship;
  $("h-paper").textContent = h.paper_caveat;
  $("h-offline").textContent = h.offline ? h.offline_banner : `Online: data pulled ${meta.pulled_at.SPY} (UTC).`;

  const banner = $("offline-banner");
  banner.hidden = !h.offline;
  banner.textContent = h.offline ? h.offline_banner : "";

  if (h.fx) {
    $("fx-source").textContent = `${h.fx.series}. ${h.fx.source}`;
    $("fx-file").textContent = `${h.fx.raw_file}, pulled ${h.fx.pulled_at}${h.fx.offline ? " (offline: saved file)" : ""}`;
    $("fx-used").textContent = h.fx.used_on;
    $("fx-timing").textContent = h.fx.timing_note;
    $("fx-missing").textContent = h.fx.dates_missing_note;
    $("fx-manual").textContent = h.fx.manual_note || "None.";
    $("fx-notused").textContent = h.fx.not_used;
  } else {
    $("fx-source").textContent = "No USD/KZT data available: the KZT view is off.";
    $("currency-kzt").disabled = true;
  }
}

// ---- updates ---------------------------------------------------------------------

function windowParams() {
  return { start: state.start, end: state.end, rebalance: state.rebalance, currency: state.currency };
}

async function refreshResults() {
  const id = ++latestRequest;
  try {
    const results = await getJSON("/api/results", { btc: state.btc, ...windowParams() });
    if (id !== latestRequest) return;     // a newer request is on its way
    showError("");
    renderHeadline(results);
    drawResultCharts(results);
    renderMetricTable(results);
    drawSweepChart();
  } catch (err) {
    if (id === latestRequest) showError(err.message);
  }
}

async function refreshAll() {
  try {
    const [sweep, assets] = await Promise.all([
      getJSON("/api/sweep", windowParams()),
      getJSON("/api/assets", { start: state.start, end: state.end }),
    ]);
    state.sweep = sweep;
    renderAssets(assets);
  } catch (err) {
    showError(err.message);
    return;
  }
  await refreshResults();
}

function setWindow(start, end) {
  state.start = start;
  state.end = end;
  $("start").value = start;
  $("end").value = end;
  refreshAll();
}

function bindInputs() {
  $("btc").addEventListener("input", (e) => {
    state.btc = e.target.value;
    $("btc-label").textContent = fmtPct(Number(state.btc), 0);
    clearTimeout(sliderTimer);
    sliderTimer = setTimeout(refreshResults, 120);
  });
  $("start").addEventListener("change", (e) => { state.start = e.target.value; refreshAll(); });
  $("end").addEventListener("change", (e) => { state.end = e.target.value; refreshAll(); });
  $("paper-window").addEventListener("click", () => setWindow(PAPER_WINDOW.start, PAPER_WINDOW.end));
  $("full-window").addEventListener("click", () => setWindow(state.meta.first_month, state.meta.last_month));
  document.querySelectorAll('input[name="rebalance"]').forEach((el) =>
    el.addEventListener("change", (e) => { state.rebalance = e.target.value; refreshAll(); }));
  document.querySelectorAll('input[name="currency"]').forEach((el) =>
    el.addEventListener("change", (e) => { state.currency = e.target.value; refreshAll(); }));
}

async function init() {
  makeCharts();
  bindInputs();
  try {
    const [meta, honesty] = await Promise.all([getJSON("/api/meta"), getJSON("/api/honesty")]);
    state.meta = meta;
    for (const id of ["start", "end"]) {
      $(id).min = meta.first_month;
      $(id).max = meta.last_month;
    }
    renderHonesty(honesty, meta);
    state.btc = $("btc").value;
    $("btc-label").textContent = fmtPct(Number(state.btc), 0);
    setWindow(meta.first_month, meta.last_month);
  } catch (err) {
    showError(`Could not reach the API: ${err.message}. Start the app with "Rscript run.R".`);
  }
}

init();
