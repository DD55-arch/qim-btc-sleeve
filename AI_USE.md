# AI use (syllabus 9.3)

All code in this repository was written by AI assistants under our instructions. We wrote the question, the method
(AGENTS.md, from Mukherji 2022), the hand values for the tests, and every methodological decision (DECISIONS.md).
Each assistant turn is logged in HANDOFF.md.

| # | Tool | Where in the code | Prompt (short) | What we changed / decided | How we verified |
|---|---|---|---|---|---|
| 0 | Claude (claude.ai) | `AGENTS.md`, `PROJECT_INSTRUCTIONS.md`, project skeleton | "Create instructions for the AI agent based on Mukherji (2022)" | [team: what you edited in AGENTS.md by hand] | Read against the paper (pp. 6–8, eq. 1–4) and the assignment brief |
| 1 | Claude Code (Claude Opus 5.5, desktop app) | `R/core.R`, `tests/testthat/test_core.R` | "Read AGENTS.md fully. Step 1 only: write R/core.R with every function of section 3.3, tests T1–T12, run them" | Hand values for T1, T2, T4, T6, T7, T10, T11 come from our paper calculations (AGENTS.md section 6). Accepted the AI's choices: `annualise` argument for Sharpe/Sortino; beta SE computed from `lm` residuals | 14 tests, 0 failed; hand values re-checked on paper |
| 2 | Claude Code | `R/data.R`, `data/raw/` (5 Yahoo CSVs + `MANIFEST.csv`), `data/qim.sqlite` | "Step 2: write R/data.R per section 4, download SPY, BOND, SHV, BTC-USD, GLD, build the database, show first/last common date and dropped dates" | Accepted: ETF prices on the exact month-end date; BTC on or before within the same month; a month is complete if it ended before the pull date. 20 dates dropped (all before BTC's start) | Database inspected; 145 month-ends 2014-09-30 to 2026-09-30; tests still green |
| 3 | Claude Code | `R/api.R`, `run.R`, `tests/testthat/test_api.R` (T14) | "Step 3: plumber API per section 5.1 and run.R; test T14 (btc=0.11 gives 400); check /api/results?btc=0.05" | Accepted: `start`/`end` are return months; a window outside the data gives 400 instead of being clipped | 15 tests; live request: 200 JSON with headline, btc=0.11 → 400 |
| 4 | Claude Code | `www/index.html`, `www/style.css`, `www/app.js`, `www/vendor/` (Chart.js 4.4.7) | "Step 4: front end per section 5.2, Chart.js local, no calculations in app.js; check the slider in the browser" | English labels kept (as in AGENTS.md) | Browser check: slider 0/5/10% changes headline and all three charts; grep of `app.js` for `Math.`, `reduce(`, `- 1)`: none |
| 5 | Claude Code | `R/core.R` (`to_kzt_returns`), `R/data.R` (NBK pull + fallback), `R/api.R`, `www/`, `PRODUCT_CARD.md`, `DATA.md`, `DECISIONS.md` | "Team confirmed the KZT view: official NBK rate per month-end, fallback to the QIM file, r_KZT = (1 + r_USD) × (FX_t / FX_t−1) − 1, Sharpe/Sortino USD only" | We gave the formula and the hand value (T16: 10%, 450 → 495 → 21%). The AI found that NBK has no rate for 31.07.2023 and proposed to show an error; **we rejected that** and supplied the official rate 445.68 (mybuh.kz) as a separate raw file (DECISIONS row 11). We accepted the AI's proposal for beta in KZT (row 12) | T16 green; NBK and QIM-file rates agree on 3 dates (DATA.md); KZT headline checked in the browser |
| 6 | Claude Code | `R/data.R` (offline logic), `tests/testthat/test_data.R`, T13, T15 | "Step 5: newest saved file of each series offline (today's NBK file, QIM file only if none); write T13, T15, test_data.R; run the section 9 checklist" | T13 uses **daily** BTC closes (−76.6% is a daily peak-to-trough; month-ends give about −70%) | 25 tests; network failure simulated with a dead proxy: app ran from saved files with the Offline banner; one on-screen number recomputed independently from `data/raw` (0.113309893332) |
| 7 | Claude Code | `install.R`, `run.R`, `README.md`, `AI_USE.md`, `note/` | "Step 6: pinned packages, clean-laptop run per README, README, AI_USE, numbers and charts for the note" | Packages pinned through a dated CRAN snapshot (2026-10-16) instead of renv | Clean run (empty package library, no database): app up in 37 s; tests per README: 99 passed, 0 failed |

Rules we kept for the assistant (AGENTS.md): it never saw a `.env` file (there is none), never edited files in `data/raw/`,
never changed a test's expected value to make it pass, and proposed methodological choices for DECISIONS.md instead
of deciding them.

All Claude Code turns were run by Daniyar Abdukarimov. No code was edited
by hand; every code change came from Claude Code after the team's hand
values, and the team reviewed each diff.

## GA2 — The Rule Desk (draft for the team to check and complete)

| Date | Tool | Task | Where | What the team kept or changed |
|---|---|---|---|---|
| 3-4 Dec 2026 | Claude (chat) | Explained the options for the decisions: rule type, what the rule reduces, volatility forecast, target, cash, costs, train / validation / test split | DECISIONS.md (GA2 section) | The team chose every decision (volatility targeting, whole portfolio, SD-12 vs EWMA, 10% target, SHV as cash, split); Claude only explained the options |
| 3-4 Dec 2026 | Team (no AI); reviewed by Claude | R3–R5 of the Rule Card (signal, position, timing) | RULE_CARD.md R3–R5 | Written by the team. Claude checked them for look-ahead; Claude Code only fixed two typos ("than" → "then", "chrged" → "charged") |
| 4 Dec 2026 | Team, Excel (no AI) | Toy hand calculation (SD and EWMA) and evidence checks (Sharpe SE, worst month, 5% VaR) | tests/hand calc/Hand calculation.xlsx | Made by the team; Claude Code only read the file and used its values as test answers |
| 4 Dec 2026 | Claude Code (Claude Opus 5.5) | Git: repository, tag `ga1`, branch `ga2`, author name fix | GitHub DD55-arch/qim-btc-sleeve | Team set the author identity and the commit messages |
| 4 Dec 2026 | Claude Code | Rule and evidence functions with tests, written test-first after the team's hand values | R/core.R, tests/testthat/test_rule.R, test_evidence.R | Team gave every hand value and decided: position before the first signal = 0; EWMA with mean 0 and start = mean of squares; one Sharpe = GA1 sharpe() |
| 3-4 Dec 2026 | Claude | Proposed the drop rule R8 | RULE_CARD.md R8 | Accepted by the team |
| 4 Dec 2026 | Claude Code | E7 formula: expected best Sharpe of N noise rules | R/core.R `expected_max_sharpe` | From Bailey & López de Prado (2014), because the Week 11 slides were not available; team decision in DECISIONS.md |
| 4 Dec 2026 | Claude Code | Evidence script on train + validation; test period opened once after tag `freeze-ga2` | R/evidence.R, R/evidence_test.R, evidence/, trials.csv | Team confirmed the choices before the test (0.1% main cost, N includes cost variants, noise bar vs Sharpe 0, E5 = SD windows, E4 not in trials.csv). R8 applied mechanically; verdict text written by the team only |
| 4 Dec 2026 | Claude Code | Rule Lab page and endpoint, growth-of-$1 file for the chart, documents (RESULT_CARD skeleton, this table, REUSE_CHANGES) | www/rule_lab.*, R/api.R, R/evidence_series.R, *.md | [team: what you changed] |

[team: add the name of the student who ran each turn, and any text you edited by hand.]

Report template and defense prep sheet drafted by Claude (chat), 4 Dec 2026; the team wrote the report and studied the prep sheet.

## Final project

| Date | Tool | Task | Where |
|---|---|---|---|
| 11 Dec 2026 | Claude (chat) | Drafted the Final DOSSIER (D1-D6) and decision memo; AI use permitted by the instructor for the retake. | DOSSIER, decision memo |
| 11 Dec 2026 | Claude Code | Diagnostics, forward ledger, fresh-series pipeline, Rule Lab update. | R/diagnostics.R, R/diagnostics_fns.R, R/forward_ledger.R, R/fresh_fns.R, R/run_fresh.R, R/api.R, www/rule_lab.*, tests/testthat/test_diagnostics.R, test_fresh.R, test_rule_lab.R |

11 Dec 2026, Claude (chat): drafted the Final DOSSIER (D1-D6) and decision memo; AI use permitted by the instructor for the retake.
Claude Code: diagnostics, forward ledger, fresh-series pipeline, Rule Lab update.
Claude Code (11 Dec 2026): top menu, Final page, About page in the local app, JB hidden from the pages, gold theme
(www/nav.js, www/final.*, www/about.*, www/style.css, R/api.R /api/about and fresh_wealth, R/build_static.R, tests).
Verified by the test suite (numbers equal to the files) and a browser check of every page on desktop and phone width.
Claude Code (11 Dec 2026): historical calculator (R/calculator_fns.R, /api/calculator in R/api.R, www/calculator.*,
R/build_static.R, tests test_calculator_fns.R and test_calculator.R). Verified against a fresh calculation from
data/raw, the frozen wealth series and the GA1 KZT results.

