// www/app.js: fetch JSON from the R API and draw it.
// No finance maths here (AGENTS.md rule 3): every number on screen comes from the API.
// Only formatting happens in this file (percent signs, rounding with toFixed / Intl, string building).
// Words come from i18n.json through I18N.t (interface keys) and I18N.tr (sentences from the API); see i18n.js.

"use strict";

const PAPER_WINDOW = { start: "2014-10", end: "2021-04" };
const COLORS = ["#b5651d", "#2f5d8a", "#7a8696"];   // 60/40 + BTC, 60/40, 100% SPY
const DASH = [[], [], [6, 4]];

const state = { btc: "0.05", start: "", end: "", rebalance: "monthly", currency: "USD", meta: null, sweep: null,
  results: null, assets: null, honesty: null };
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
  return minus(percentFormat(digits, true).format(x)).replace("%", I18N.t("common.pp"));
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
  el.textContent = message ? I18N.tr(message) : "";
  el.hidden = !message;
  if (message) {
    // Do not leave numbers from an earlier choice under the new inputs.
    $("headline-sentence").textContent = I18N.t("app.no_result");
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
  sweepOptions.scales.x.title = { display: true, text: I18N.t("idx.sweep_axis") };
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
    [I18N.t("common.ann_return"), "cagr", "#1f7a4d"],
    [I18N.t("common.ann_vol"), "vol_annual", "#2f5d8a"],
    [I18N.t("common.mdd"), "max_drawdown", "#b42318"],
  ];
  charts.sweep.data.labels = rows.map((r) => fmtPct(r.w_btc, 0));
  charts.sweep.data.datasets = series.map(([label, key, color]) => ({
    label, data: rows.map((r) => r[key]), borderColor: color, backgroundColor: color,
    pointRadius: radius, pointHoverRadius: 8,
  }));
  charts.sweep.update();
}

// ---- tables ------------------------------------------------------------------

// Labels are i18n.json keys (I18N.t in renderTable).
const METRIC_ROWS = [
  ["app.g_return", null],
  ["common.ann_return", "cagr", fmtPct],
  ["app.arith_mean", "ann_mean", fmtPct],
  ["app.g_risk", null],
  ["app.vol_ann", "vol_annual", fmtPct],
  ["app.vol_month", "vol_monthly", (x) => fmtPct(x, 2)],
  ["common.mdd", "max_drawdown", fmtPct],
  ["app.dd_peak", "peak_date", (d) => fmtDate(d, I18N.t("app.start_of_window"))],
  ["app.dd_trough", "trough_date", fmtDate],
  ["app.dd_recovery", "recovery_date", (d) => fmtDate(d, I18N.t("app.not_recovered"))],
  ["common.worst_month", "worst_month", fmtPct],
  ["app.worst_month_date", "worst_month_date", fmtDate],
  ["app.beta", "beta_spy", fmtNum],
  ["app.beta_se", "beta_spy_se", (x) => fmtNum(x, 3)],
  ["app.g_risk_adj", null],
  ["app.sharpe_ann", "sharpe_ann", fmtNum],
  ["app.sharpe_m", "sharpe", (x) => fmtNum(x, 3)],
  ["app.sortino_ann", "sortino_ann", fmtNum],
  ["app.sortino_m", "sortino", (x) => fmtNum(x, 3)],
  ["app.upr", "upside_potential", fmtNum],
  ["app.g_dist", null],
  ["app.skew", "skewness", fmtNum],
  ["app.kurt", "excess_kurtosis", fmtNum],
  ["app.jb", "jarque_bera", fmtNum],
  ["app.jb_p", "jb_p_value", (x) => fmtNum(x, 3)],
];

// usdOnly: metric keys the API leaves empty in the KZT view (they need the USD risk-free rate).
function renderTable(table, headers, rows, columns, usdOnly = []) {
  const head = `<thead><tr><th>${escapeHtml(I18N.t("app.metric"))}</th>${headers.map((h) => `<th>${escapeHtml(h)}</th>`).join("")}</tr></thead>`;
  const body = rows.map(([label, key, format]) => {
    if (!key) return `<tr class="group"><td colspan="${headers.length + 1}">${escapeHtml(I18N.t(label))}</td></tr>`;
    const show = (v) => (v === null && usdOnly.includes(key) ? I18N.t("app.usd_only") : format(v));
    const cells = columns.map((c) => `<td>${escapeHtml(show(c[key]))}</td>`).join("");
    return `<tr><td>${escapeHtml(I18N.t(label))}</td>${cells}</tr>`;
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
  $("headline-sentence").textContent = I18N.tr(h.sentence);
  $("headline-detail").textContent = I18N.tr(h.detail);
  $("kpi-dd").textContent = fmtPp(h.d_max_drawdown);
  $("kpi-cagr").textContent = fmtPp(h.d_cagr);
  $("kpi-vol").textContent = fmtPp(h.d_vol_annual);
  $("kpi-dd").classList.toggle("neg", h.d_max_drawdown < 0);

  const w = results.portfolios[0].weights;
  $("weights-label").textContent =
    I18N.t("app.weights", { spy: fmtPct(w.SPY, 1), bond: fmtPct(w.BOND, 1), btc: fmtPct(w.BTC, 1) });
  const unit = I18N.t(results.currency === "KZT" ? "idx.unit_kzt" : "idx.unit_usd");
  $("growth-title").textContent = I18N.t("idx.growth_title", { unit, cur: results.currency });
  $("h-window").textContent = I18N.t("app.h_window", {
    label: I18N.tr(results.window.label), n: results.window.n_months, unit, date: results.window.start_price_date,
    reb: I18N.t(results.rebalance === "monthly" ? "app.reb_monthly" : "app.reb_none"), cur: results.currency,
  });
  $("h-currency").textContent = results.currency === "KZT" ? I18N.t("app.h_currency_kzt") : "USD";

  const note = $("currency-note");
  note.hidden = !results.currency_note;
  note.textContent = results.currency_note ? I18N.tr(results.currency_note) : "";
}

// ---- honesty panel ---------------------------------------------------------------

function renderHonesty(h, meta) {
  const head = `<thead><tr>${["app.src_series", "app.src_ticker", "app.src_source", "app.src_adjusted", "app.src_currency",
    "app.src_pulled", "app.src_raw"].map((k) => `<th>${escapeHtml(I18N.t(k))}</th>`).join("")}</tr></thead>`;
  const body = h.sources.map((s) => `<tr>${[s.series, s.ticker, I18N.tr(s.source), I18N.tr(s.adjusted), s.currency, s.pulled_at, s.raw_file]
    .map((v) => `<td>${escapeHtml(v)}</td>`).join("")}</tr>`).join("");
  $("table-sources").innerHTML = head + `<tbody>${body}</tbody>`;

  $("h-currency").textContent = I18N.tr(h.currency);
  $("h-frequency").textContent = I18N.tr(h.frequency);
  $("h-riskfree").textContent = I18N.tr(h.risk_free);
  $("h-available").textContent = I18N.t("app.h_available", { first: h.window.first_month, last: h.window.last_month, n: h.window.n_months });
  $("h-dropped").textContent = I18N.tr(h.dates_dropped_note);
  $("h-survivorship").textContent = I18N.tr(h.survivorship);
  $("h-paper").textContent = I18N.tr(h.paper_caveat);
  $("h-offline").textContent = h.offline ? I18N.tr(h.offline_banner) : I18N.t("app.online", { date: meta.pulled_at.SPY });

  const banner = $("offline-banner");
  banner.hidden = !h.offline;
  banner.textContent = h.offline ? I18N.tr(h.offline_banner) : "";

  if (h.fx) {
    $("fx-source").textContent = `${I18N.tr(h.fx.series)}. ${I18N.tr(h.fx.source)}`;
    $("fx-file").textContent = I18N.t("app.fx_file", { file: h.fx.raw_file, date: h.fx.pulled_at, off: h.fx.offline ? I18N.t("app.fx_offline") : "" });
    $("fx-used").textContent = I18N.tr(h.fx.used_on);
    $("fx-timing").textContent = I18N.tr(h.fx.timing_note);
    $("fx-missing").textContent = I18N.tr(h.fx.dates_missing_note);
    $("fx-manual").textContent = h.fx.manual_note ? I18N.tr(h.fx.manual_note) : I18N.t("common.none");
    $("fx-notused").textContent = I18N.tr(h.fx.not_used);
  } else {
    $("fx-source").textContent = I18N.t("app.fx_off");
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
    state.results = results;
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
    state.assets = assets;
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

// Language switch: redraw every text from the answers already loaded (no new request, same numbers).
function redrawLanguage() {
  charts.sweep.options.scales.x.title.text = I18N.t("idx.sweep_axis");
  if (state.honesty) renderHonesty(state.honesty, state.meta);
  if (state.assets) renderAssets(state.assets);
  if (state.results) {
    renderHeadline(state.results);
    renderMetricTable(state.results);
  }
  drawSweepChart();
  $("btc-label").textContent = fmtPct(Number(state.btc), 0);
}

async function init() {
  await I18N.ready;
  makeCharts();
  bindInputs();
  I18N.onChange(redrawLanguage);
  try {
    const [meta, honesty] = await Promise.all([getJSON("/api/meta"), getJSON("/api/honesty")]);
    state.meta = meta;
    state.honesty = honesty;
    for (const id of ["start", "end"]) {
      $(id).min = meta.first_month;
      $(id).max = meta.last_month;
    }
    renderHonesty(honesty, meta);
    state.btc = $("btc").value;
    $("btc-label").textContent = fmtPct(Number(state.btc), 0);
    setWindow(meta.first_month, meta.last_month);
  } catch (err) {
    showError(I18N.t("app.no_api", { msg: I18N.tr(err.message) }));
  }
}

init();
