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

const state = { data: null, cost: "c01", chart: null };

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

async function init() {
  try {
    const response = await fetch("/api/rule_lab");
    const body = await response.json();
    if (!response.ok) throw new Error(body.error || `Request failed (${response.status})`);
    state.data = body;
    drawStatic();
    drawTables();
    drawChart();
  } catch (e) {
    $("error-banner").textContent = `Could not load the Rule Lab data: ${e.message}`;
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
