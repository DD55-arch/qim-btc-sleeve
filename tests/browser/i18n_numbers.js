// tests/browser/i18n_numbers.js: the RU / EN switch changes words only, never numbers (static copy in docs/).
// Run: node tests/browser/i18n_numbers.js <path to docs>   (needs Node.js and Playwright with Chromium)
// Called by tests/testthat/test_i18n.R (skipped there if Node.js or Playwright is missing).
// For every page and several states: the numbers in the page text and every chart's data and labels must be the
// same in English and in Russian; going back to English must give the same text as before; the choice must
// survive a reload (localStorage); a browser without localStorage must still work (English).
// Prints one JSON line: {"ok": true/false, "checks": n, "failures": [...]}.

"use strict";

const http = require("http");
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const docs = path.resolve(process.argv[2] || "docs");
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json", ".css": "text/css", ".md": "text/plain" };
const PREFIX = "/qim-btc-sleeve/";                       // same sub-folder as GitHub Pages

const server = http.createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (!url.startsWith(PREFIX)) { res.writeHead(404); res.end(); return; }
  const file = path.join(docs, url.slice(PREFIX.length) || "index.html");
  if (!file.startsWith(docs) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "Content-Type": TYPES[path.extname(file)] || "application/octet-stream" });
  fs.createReadStream(file).pipe(res);
});

const failures = [];
let checks = 0;
const check = (ok, what) => { checks += 1; if (!ok) failures.push(what); };

// Numbers in the visible text (the language buttons hold no numbers) and every chart's data and labels.
async function snapshot(page) {
  return page.evaluate(() => {
    const text = document.body.innerText;
    const numbers = (text.match(/[−+-]?\d+(?:[.,]\d+)*/g) || []).sort();
    const charts = [...document.querySelectorAll("canvas")].map((c) => {
      const ch = window.Chart && window.Chart.getChart(c);
      return ch ? JSON.stringify({ labels: ch.data.labels, data: ch.data.datasets.map((d) => d.data) }) : null;
    });
    return { text, numbers, charts, lang: document.documentElement.lang };
  });
}

async function setLang(page, code) {
  await page.click(`.lang-switch button[data-lang="${code}"]`);
  await page.waitForTimeout(400);
}

async function compareState(page, name) {
  const en = await snapshot(page);
  check(en.lang === "en", `${name}: page should start in English`);
  await setLang(page, "ru");
  const ru = await snapshot(page);
  check(ru.lang === "ru", `${name}: switch to Russian`);
  check(/[А-Яа-яЁё]/.test(ru.text), `${name}: Russian text shown`);
  check(JSON.stringify(ru.numbers) === JSON.stringify(en.numbers),
    `${name}: numbers differ EN vs RU: ${en.numbers.filter((x, i) => x !== ru.numbers[i]).slice(0, 5).join(" ")} / ${ru.numbers.filter((x, i) => x !== en.numbers[i]).slice(0, 5).join(" ")} (${en.numbers.length} vs ${ru.numbers.length})`);
  check(JSON.stringify(ru.charts) === JSON.stringify(en.charts), `${name}: chart data or labels differ EN vs RU`);
  await setLang(page, "en");
  const back = await snapshot(page);
  check(back.text === en.text, `${name}: back to English does not give the same text`);
}

(async () => {
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}${PREFIX}`;
  const browser = await chromium.launch();
  const errors = [];
  const watch = (page) => {
    page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
    page.on("pageerror", (e) => errors.push(String(e)));
  };
  try {
    // Main page, several states.
    let ctx = await browser.newContext();
    let page = await ctx.newPage(); watch(page);
    await page.goto(`${base}index.html`); await page.waitForTimeout(1500);
    await compareState(page, "index default");
    await page.$eval("#btc", (e) => { e.value = "0.1"; e.dispatchEvent(new Event("input")); }); await page.waitForTimeout(700);
    await compareState(page, "index btc 10%");
    await page.check('input[name="currency"][value="KZT"]'); await page.waitForTimeout(700);
    await compareState(page, "index KZT");
    await page.check('input[name="rebalance"][value="none"]'); await page.waitForTimeout(700);
    await page.click("#paper-window"); await page.waitForTimeout(700);
    await compareState(page, "index KZT buy-and-hold paper window");

    // Choice remembered after a reload, on every page.
    await setLang(page, "ru");
    for (const p of ["index.html", "rule_lab.html", "final.html", "calculator.html", "about.html"]) {
      await page.goto(`${base}${p}`); await page.waitForTimeout(1200);
      check((await snapshot(page)).lang === "ru", `${p}: Russian remembered after reload`);
    }
    await setLang(page, "en");
    await ctx.close();

    // Rule Lab and About.
    ctx = await browser.newContext();
    page = await ctx.newPage(); watch(page);
    await page.goto(`${base}rule_lab.html`); await page.waitForTimeout(1500);
    await compareState(page, "rule_lab default");
    await page.check('input[name="cost"][value="c05"]');
    await page.waitForTimeout(500);
    await compareState(page, "rule_lab cost 0.5%");
    await setLang(page, "ru");
    check(await page.$eval("#verdict-ru", (e) => !e.hidden && e.textContent.startsWith("перевод / translation")),
      "rule_lab: Russian summary of the verdict, marked перевод / translation");
    check(await page.$eval("#verdict-text", (e) => /^The difference in Sharpe/.test(e.textContent)), "rule_lab: verdict stays in English");
    await setLang(page, "en");
    await page.goto(`${base}final.html`); await page.waitForTimeout(1500);
    await compareState(page, "final default (train)");
    await page.check('input[name="diag-sample"][value="FULL"]'); await page.waitForTimeout(500);
    await compareState(page, "final full sample");
    await page.goto(`${base}calculator.html`); await page.waitForTimeout(1500);
    await compareState(page, "calculator default");
    await page.check('input[name="amount"][value="kzt5m"]'); await page.check('input[name="strategy"][value="bh"]');
    await page.$eval("#btc", (e) => { e.value = "0.1"; e.dispatchEvent(new Event("input")); });
    await page.check('input[name="window"][value="test"]'); await page.waitForTimeout(700);
    await compareState(page, "calculator KZT buy-and-hold 10% test");
    await page.check('input[name="strategy"][value="rule"]'); await page.check('input[name="cost"][value="0.005"]'); await page.waitForTimeout(700);
    check(await page.$eval("#btc", (e) => e.disabled) && (await page.textContent("#btc-label")) === "5%", "calculator: rule locks BTC at 5%");
    check(/^Historical simulation, not a forecast or advice\.$/.test((await page.textContent(".banner-big")).trim()), "calculator: big banner");
    await compareState(page, "calculator KZT rule 0.5% test");
    await page.goto(`${base}about.html`); await page.waitForTimeout(1000);
    await compareState(page, "about");
    await ctx.close();

    // Top menu on every page (four tabs, current one marked) and a phone-size screen: no sideways scrolling.
    ctx = await browser.newContext({ viewport: { width: 390, height: 844 } });
    page = await ctx.newPage(); watch(page);
    const PAGES = ["index.html", "rule_lab.html", "final.html", "calculator.html", "about.html"];
    for (const p of PAGES) {
      await page.goto(`${base}${p}`); await page.waitForTimeout(1200);
      const nav = await page.evaluate(() => ({
        tabs: [...document.querySelectorAll(".topnav .tab")].map((a) => a.getAttribute("href")),
        current: (document.querySelector('.topnav .tab[aria-current="page"]') || {}).textContent,
        lang: !!document.querySelector(".topnav .lang-switch"),
        overflow: document.documentElement.scrollWidth - window.innerWidth,
      }));
      check(JSON.stringify(nav.tabs) === JSON.stringify(PAGES), `${p}: menu tabs ${nav.tabs.join(",")}`);
      check(nav.current === ["Portfolio (GA1)", "Rule Lab (GA2)", "Final", "Calculator", "About"][PAGES.indexOf(p)], `${p}: current tab marked (${nav.current})`);
      check(nav.lang, `${p}: RU/EN switch in the menu`);
      check(nav.overflow <= 0, `${p}: phone width, page wider than the screen by ${nav.overflow}px`);
    }
    await ctx.close();

    // No localStorage (blocked): still works, in English.
    ctx = await browser.newContext();
    await ctx.addInitScript(() => {
      Object.defineProperty(window, "localStorage", { get() { throw new Error("blocked"); } });
    });
    page = await ctx.newPage(); watch(page);
    await page.goto(`${base}index.html`); await page.waitForTimeout(1500);
    const s = await snapshot(page);
    check(s.lang === "en" && /worst fall/.test(s.text), "no localStorage: page works in English");
    await setLang(page, "ru");
    check((await snapshot(page)).lang === "ru", "no localStorage: switch still works");
    await ctx.close();
  } catch (e) {
    failures.push(`script error: ${e.message}`);
  }
  check(errors.length === 0, `console errors: ${errors.slice(0, 3).join(" | ")}`);
  await browser.close();
  server.close();
  console.log(JSON.stringify({ ok: failures.length === 0, checks, failures }));
  process.exit(failures.length === 0 ? 0 : 1);
})();
