// www/calculator.js: the Calculator tab. No finance maths here (AGENTS.md rule 3): every number, money values
// included, comes from /api/calculator (R/api.R with core.R and R/calculator_fns.R); in the static copy the same
// answers are saved as JSON for every preset. Only formatting happens here.
// Words come from i18n.json through I18N.t / I18N.tr (i18n.js).

"use strict";

const $ = (id) => document.getElementById(id);
const isNum = (x) => typeof x === "number";
const pctFormat = (digits) => new Intl.NumberFormat("en-US", {
  style: "percent", minimumFractionDigits: digits, maximumFractionDigits: digits,
});
const MONEY = {
  USD: new Intl.NumberFormat("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 }),
  KZT: new Intl.NumberFormat("en-US", { minimumFractionDigits: 0, maximumFractionDigits: 0 }),
};
const fmtPct = (x, d = 1) => (isNum(x) ? pctFormat(d).format(x).replace("-", "−") : "–");
const fmtPctSigned = (x, d = 1) => (isNum(x) && x > 0 ? `+${fmtPct(x, d)}` : fmtPct(x, d));
// Money: "$1,234.56" / "1,234,568 ₸", a real minus sign in front ("−$1,234.56"). Formatting only.
function fmtMoney(x, cur, signed = false) {
  if (!isNum(x)) return "–";
  const s = MONEY[cur].format(x);
  const neg = s.startsWith("-");
  const body = neg ? s.slice(1) : s;
  const sign = neg ? "−" : (signed && x > 0 ? "+" : "");
  return cur === "USD" ? `${sign}$${body}` : `${sign}${body} ₸`;
}

const STRATEGY_KEYS = { fixed: "calc.s_fixed", bh: "calc.s_bh", rule: "calc.s_rule" };
const state = { data: null, seq: 0, chart: null };
const checked = (name) => document.querySelector(`input[name="${name}"]:checked`).value;

// The request for the current inputs. The rule is frozen on 57/38/5 (BTC 5%) and is the only strategy with a cost.
function request() {
  const strategy = checked("strategy");
  const isRule = strategy === "rule";
  const btc = isRule ? "0.05" : $("btc").value;
  const cost = isRule ? checked("cost") : "0";
  return { amount: checked("amount"), btc, strategy, cost, window: checked("window") };
}

function drawControls() {
  const q = request();
  const isRule = q.strategy === "rule";
  $("btc").disabled = isRule;
  $("btc-box").classList.toggle("is-off", isRule);
  $("btc-label").textContent = fmtPct(Number(q.btc), 0);
  $("btc-hint").textContent = isRule ? I18N.t("calc.btc_rule_hint") : "";
  for (const r of document.querySelectorAll('input[name="cost"]')) r.disabled = !isRule;
  $("cost-box").classList.toggle("is-off", !isRule);
}

function setKpi(id, text, x) {
  const el = $(id);
  el.textContent = text;
  el.classList.toggle("neg", isNum(x) && x < 0);
  el.classList.toggle("pos", isNum(x) && x > 0);
}

function drawResult() {
  const d = state.data;
  if (!d) return;
  const v = d.values;
  const cur = d.amount.currency;
  $("calc-sentence").textContent = I18N.t("calc.sentence", {
    start: fmtMoney(v.start_value, cur), end: fmtMoney(v.end_value, cur), from: d.window.start, to: d.window.end });
  $("calc-detail").textContent = I18N.t("calc.detail", {
    strategy: I18N.t(STRATEGY_KEYS[d.strategy]), spy: fmtPct(d.weights.SPY), bond: fmtPct(d.weights.BOND),
    btc: fmtPct(d.weights.BTC), n: d.window.n_months, cur,
    cost: d.strategy === "rule" ? fmtPct(d.cost) : I18N.t("calc.no_cost") });
  setKpi("k-start", fmtMoney(v.start_value, cur), null);
  setKpi("k-end", fmtMoney(v.end_value, cur), null);
  setKpi("k-gain", fmtMoney(v.gain, cur, true), v.gain);
  $("k-gain-pct").textContent = fmtPctSigned(v.gain_pct);
  setKpi("k-cagr", fmtPctSigned(v.cagr, 2), v.cagr);
  setKpi("k-vol", fmtPct(v.vol_annual, 2), null);
  setKpi("k-mdd", fmtMoney(v.mdd_money, cur), v.mdd_money);
  $("k-mdd-sub").textContent = I18N.t("calc.mdd_sub", { pct: fmtPct(v.mdd_pct), peak: v.mdd_peak_month, trough: v.mdd_trough_month });
  setKpi("k-worst", fmtMoney(v.worst_month_money, cur), v.worst_month_money);
  $("k-worst-sub").textContent = I18N.t("calc.worst_sub", { pct: fmtPct(v.worst_month_pct), month: v.worst_month_month });
  setKpi("k-var", fmtMoney(v.var5_money, cur), v.var5_money);
  $("k-var-sub").textContent = I18N.t("calc.var_sub", { pct: fmtPct(v.var5_pct, 2) });
  drawChart();
}

function drawChart() {
  const d = state.data;
  const cur = d.amount.currency;
  const dataset = {
    label: I18N.t("calc.series", { cur }), data: d.wealth.value,
    borderColor: "#F7931A", backgroundColor: "rgba(247, 147, 26, 0.15)", fill: "origin",
  };
  if (!state.chart) {
    state.chart = new Chart($("chart-calc"), {
      type: "line",
      data: { labels: d.wealth.date, datasets: [dataset] },
      options: {
        responsive: true, maintainAspectRatio: false, animation: false,
        interaction: { mode: "index", intersect: false },
        plugins: { legend: { position: "bottom" },
          tooltip: { callbacks: { label: (ctx) => `${ctx.dataset.label}: ${fmtMoney(ctx.parsed.y, state.data.amount.currency)}` } } },
        scales: { x: { ticks: { maxTicksLimit: 12 } },
          y: { ticks: { callback: (y) => fmtMoney(y, state.data.amount.currency) } } },
        elements: { point: { radius: 0 }, line: { borderWidth: 2 } },
      },
    });
  } else {
    state.chart.data.labels = d.wealth.date;
    state.chart.data.datasets = [dataset];
    state.chart.update();
  }
}

async function load() {
  drawControls();
  const q = request();
  state.seq += 1;
  const mine = state.seq;
  try {
    const url = `/api/calculator?${new URLSearchParams(q).toString()}`;
    const response = await fetch(url);
    const body = await response.json();
    if (mine !== state.seq) return;                 // a newer request was made meanwhile
    if (!response.ok) throw new Error(body.error || `Request failed (${response.status})`);
    state.data = body;
    $("error-banner").hidden = true;
    drawResult();
  } catch (e) {
    $("error-banner").textContent = I18N.t("calc.load_error", { msg: I18N.tr(e.message) });
    $("error-banner").hidden = false;
  }
}

async function init() {
  await I18N.ready;
  I18N.onChange(() => { drawControls(); drawResult(); });
  for (const name of ["amount", "strategy", "cost", "window"]) {
    for (const r of document.querySelectorAll(`input[name="${name}"]`)) r.addEventListener("change", load);
  }
  $("btc").addEventListener("input", load);
  await load();
}

init();
