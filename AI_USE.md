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

[team: add the name of the student who ran each turn, and any code you edited by hand.]
