# Bitcoin Sleeve Lab

A local web app that shows what adding 0–10% Bitcoin did to a 60/40 stock–bond portfolio's return, volatility and worst fall (maximum drawdown) over a past window you choose, in US dollars or in tenge.
It compares 60/40 + w% BTC with plain 60/40 and with 100% SPY, using Yahoo Finance prices and the official National Bank of Kazakhstan USD/KZT rate; it is a historical simulation, not a forecast, not investment advice.

## Requirements

- **R 4.5.3** (tested; any R ≥ 4.1 should work). Windows or macOS. No admin rights, no RStudio, no compiler needed.
- Internet on the first run (packages and fresh data). Without internet the app runs from the saved files in `data/raw/` and says so.
- No API keys. Nothing goes in a `.env` file (if a key is ever added, it belongs in `.env`, which is in `.gitignore`).

Pinned R packages (installed by `install.R` from the dated CRAN snapshot `https://packagemanager.posit.co/cran/2026-10-16`, together with their dependencies as of that day):

| Package | Version | Used for |
|---|---|---|
| quantmod | 0.4.29 | Yahoo Finance download |
| DBI | 1.3.0 | database interface |
| RSQLite | 3.53.3 | SQLite database `data/qim.sqlite` |
| plumber | 1.3.3 | local web API |
| jsonlite | 2.0.0 | JSON |
| testthat | 3.3.2 | tests |

Front end: plain HTML/CSS/JavaScript with a local copy of Chart.js 4.4.7 (`www/vendor/`), so the page also works offline.

## Install and run (one command)

- **Windows:** double-click **`run.bat`** in this folder.
- **Mac:** open Terminal in this folder and run **`bash run.command`** (or double-click `run.command` after `chmod +x run.command` once).

Both find R by themselves (Windows: `Rscript` on the PATH, else the newest `C:\Program Files\R\R-*\bin`; Mac: PATH, `/usr/local/bin`, `/opt/homebrew/bin`, `/Library/Frameworks/R.framework/Resources/bin`). If R is not installed they say so: install it from https://cran.r-project.org. The window stays open while the app runs; close it (Windows) or press Ctrl+C (Mac) to stop.

Fallback, any system, from a terminal in this folder:

```
Rscript run.R
```

If the app is already running, starting it again does not fail: it says so and opens http://127.0.0.1:8000.

`run.R` installs the pinned packages into your R user library (`install.R`; skipped when they are already there), downloads fresh prices (Yahoo: SPY, BOND, SHV, BTC-USD, GLD) and USD/KZT rates (National Bank of Kazakhstan) into new dated files in `data/raw/`, rebuilds `data/qim.sqlite`, starts the server and opens **http://127.0.0.1:8000** in your browser.

Measured on 19 Oct 2026 (Windows 11, R 4.5.3, empty package library, no `data/qim.sqlite`): the app was up **37 s** after `Rscript run.R`, package install included. A day with no saved files yet adds the data download (about 25 s: Yahoo ~5 s, 145 NBK requests ~20 s). Later runs: under 30 s.
If `Rscript` is not found on Windows, use its full path, e.g. `"C:\Program Files\R\R-4.5.3\bin\Rscript.exe" run.R`.

Only install the packages: `Rscript install.R`.

## Public static copy (no R needed)

**Link: https://dd55-arch.github.io/qim-btc-sleeve/** (GitHub Pages, served from the `docs/` folder of branch `ga2`).
Top menu on every page (also in the local app): Portfolio (GA1) (`index.html`) | Rule Lab (GA2) (`rule_lab.html`) |
Final (`final.html`: diagnostics, rolling charts, forward ledger, fresh-series rehearsal) |
Calculator (`calculator.html`: a preset amount in USD or tenge through a strategy and window; historical only) | About (`about.html`).

- Every number is precomputed by the same R code as the local app and saved as JSON in `docs/data/`;
  the pages only read those files (no server, no maths in JavaScript).
- Precomputed: Bitcoin weight 0%..10% (step 1%), USD and KZT, monthly rebalancing and buy-and-hold,
  for two windows: the full window and the paper window. Any other start/end month needs the local app.
- Data: the saved files in `data/raw/` (no download when building).
- RU / EN switch in the header of every page (also in the local app); text in `www/i18n.json`. Numbers are the
  same in both languages; texts written by the team stay in English with a short Russian summary.

Rebuild after any change to the app, the evidence files or the data (one command, from this folder):

```
Rscript R/build_static.R
```

Then run the tests (`tests/testthat/test_static.R` checks that every number in `docs/` equals its source)
and commit `docs/`.

## Run the tests

After `run.R` has built the database once (the real-data tests use it; without it they are skipped):

```
Rscript -e "testthat::test_dir('tests/testthat')"
```

25 tests: `tests/testthat/test_core.R` (formulas T1–T12, T16, with hand-calculated values), `test_data.R` (T13 on real Bitcoin data, offline fallback, database = raw files), `test_api.R` (T14 bad input → HTTP 400, T15 no arithmetic in `www/*.js`, KZT view). The full list with expected values is in `note/tests.md`.

## What is where

| Layer | File | Rule |
|---|---|---|
| Data | `R/data.R`, `data/raw/` | Downloads, saves append-only raw CSVs + `MANIFEST.csv`, falls back to saved files offline, builds SQLite. No formulas. |
| Core | `R/core.R` | Pure functions for every formula (returns, CAGR, volatility, drawdown, Sharpe, Sortino, upside potential, skewness, kurtosis, Jarque–Bera, beta, 60/40 weights, rebalancing, 0–10% sweep, KZT conversion). |
| API | `R/api.R` | plumber endpoints; validates inputs; calls core functions only. |
| Screen | `www/` | Fetches JSON and draws it. No calculations (test T15). |
| Tests | `tests/testthat/` | Known-answer tests. |

## Reused vs new

The course's reference folders (Week 4 X-Ray: `risk_core.py`, `data.py`, `app.py`; Week 5–6 Company Scorecard: `perf_core.py`, `av_client.py`) are Python. **No code was copied from them**: this project is written in R from scratch by an AI assistant under our instructions (see `AI_USE.md`).

Reused (ideas, not code):
- The concepts those folders cover, re-implemented in `R/core.R` and tested: volatility, maximum drawdown, correlation, the Sharpe family (Sharpe, Sortino), regression beta with its standard error.
- The three-layer architecture (data / core / screen + tests) from the Week 4 lecture.
- The project-folder shape: `AGENTS.md`, `HANDOFF.md`, `DECISIONS.md`.

New in this project:
- Our own question (0–10% Bitcoin in a 60/40 portfolio) and method guide: Mukherji (2022), including BTC added while keeping the 60:40 proportion, Sortino as in eq. 3, the upside potential ratio (eq. 4), skewness, excess kurtosis and the Jarque–Bera test (eq. 1), and correlations on log returns.
- Our own data: Yahoo SPY, BOND, SHV (risk-free), BTC-USD, GLD; the official NBK USD/KZT rate pulled per month-end date; one hand-entered NBK rate (31.07.2023) with its source. All of it is saved append-only with a manifest.
- Features not in the reference code: the fixed 0–10% Bitcoin weight sweep (no optimisation), monthly rebalancing vs buy-and-hold, the paper-window preset, the **KZT view for an Almaty investor** (our twist), offline fallback for every series, and the honesty panel.
- Our own hand-calculated tests (T1, T2, T4, T6, T7, T10, T11, T16) and data tests (T13 on real Bitcoin data).

## Limits

History only: the numbers show what would have happened over a past window, not what will happen. Yahoo's Bitcoin history starts on 17 Sep 2014, so the first month is October 2014. See the honesty panel on the page, `DATA.md` and `DECISIONS.md`.
