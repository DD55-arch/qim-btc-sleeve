# AGENTS.md: Bitcoin Sleeve Lab (QIM Group Assignment 1, Track 5)

> **Read this whole file before you write any code.** You are the coding assistant (the *builder*).
> The students own the question, the method, the data, the known answers and the product.
> You write the code they ask for, inside the scope fence of each request, and you never decide
> methodology on your own. If something here is ambiguous, stop and ask; do not guess.
> `CLAUDE.md` and `.cursorrules` in this folder only point to this file.

---

## 0. One-paragraph summary

A local web app that answers one question for one user:

> **"What does adding 0–10% Bitcoin do to a 60/40 stock–bond portfolio's return, volatility and worst fall?"**

- **Back end:** R (developed in RStudio). Pure maths in `R/core.R`, data in `R/data.R`, a small
  `plumber` API in `R/api.R`.
- **Data store:** SQLite (`data/qim.sqlite`), built only from the raw CSV files in `data/raw/`.
- **Front end:** plain HTML + CSS + vanilla JavaScript (`www/`). Chart.js is vendored locally.
- **Run:** one command, `Rscript run.R`, which serves the app at `http://127.0.0.1:8000`.
- **Methodology guide:** Mukherji, S. (2022). *The Asset Class of Bitcoin and Its Contributions to
  Investment Portfolios.* Journal of Business and Accounting, 15(1), 2–19. Section 3 of this file
  turns that paper into rules.

---

## 1. Hard rules (read twice)

1. **History only, never a forecast.** The app simulates what *would have happened* over a past window.
   It must not predict future prices, returns or volatility. No ARIMA, no GARCH forecasts, no machine
   learning. Every screen says: *"Historical simulation, not a forecast, not investment advice."*
   (The assignment brief puts return forecasts and machine learning out of scope.)
2. **No portfolio optimisation.** Mukherji maximises the Sharpe ratio to *choose* weights. That is
   Week 9 material and out of scope. We use a **fixed grid of Bitcoin weights 0%, 1%, …, 10%**
   and *report* what each one did. Do not add `optim()`, `quadprog`, `PortfolioAnalytics` or similar.
3. **Three layers, kept apart.**
   - `R/data.R` downloads, saves raw files and loads the database. No formulas.
   - `R/core.R` holds pure functions only: numbers in, numbers out. No internet, no database, no API code.
   - `www/*.js` displays numbers that the API returns. **No arithmetic on prices or returns in JavaScript.**
     Formatting (rounding, `%` signs, thousands separators) is the only maths allowed there.
     The examiner searches the screen code for return arithmetic (acceptance check 6).
4. **Raw data is append-only.** Never edit a file in `data/raw/` by hand or by code. A new pull
   creates a new file whose name carries the pull date. The SQLite database can be deleted and
   rebuilt from `data/raw/` at any time.
5. **Offline must work.** If the download fails, load the newest saved raw files, build the database
   and show a visible banner: *"Offline: using saved data pulled on YYYY-MM-DD."*
   Chart.js is a local file, not a CDN link, so the page also renders offline.
6. **No secrets.** This project needs no API key (Yahoo via `quantmod` needs none). If a key is ever
   added it lives in `.env`, which is listed in `.gitignore`. Never open, print or commit `.env`.
7. **Every formula has a test with a known answer** before it is used by the API (section 6).
8. **Stay inside the scope fence** of each request. Touch only the files the request names. If another
   file must change, say so and wait.

---

## 2. The product

| Item | Value |
|---|---|
| User | A KBTU student or young professional with savings in a 60/40 ETF portfolio, who is curious about "a little Bitcoin" |
| Question | What does 0–10% Bitcoin do to a 60/40 portfolio's return, volatility and worst fall? |
| Decision supported | Whether to add a small Bitcoin sleeve, and how large, knowing the historical cost in drawdown |
| **Headline number** | **Change in maximum drawdown (percentage points) of the 60/40 + w% BTC portfolio versus plain 60/40**, over the chosen window, shown next to the change in annualised return and annualised volatility. Example wording: *"With 5% Bitcoin, the worst fall was −23.4% instead of −20.1% (−3.3 pp), Oct 2014 – Sep 2026, monthly rebalancing."* |
| Benchmark | The same 60/40 portfolio with 0% Bitcoin. A second line shows 100% SPY. |
| Twist (team to confirm) | Recommended: an optional **KZT view** that converts USD results into tenge with the official National Bank of Kazakhstan rate, for an Almaty-based investor. Only build it if the team confirms. |

### Course concepts (at least 4, from at least 3 weeks)

| Concept | Week | Feature on screen | Test with known answer |
|---|---|---|---|
| Simple returns from adjusted prices; compounding; CAGR | W3 | Growth-of-$1 chart, CAGR row | T1, T2 |
| Volatility (monthly and annualised) | W4 | Risk table | T3 |
| Maximum drawdown, worst month | W4 | Drawdown chart, headline | T4 |
| Correlation matrix (log returns) | W4 | Correlation table | T5 |
| Risk-free rate, Sharpe ratio | W5 | Risk-adjusted table | T6 |
| Sortino ratio, upside potential ratio (Mukherji eq. 3–4) | W5 | Risk-adjusted table | T7 |
| Beta versus SPY | W6 | Risk table | T8 |
| Portfolio weights, monthly rebalancing vs buy-and-hold | W8 | Rebalancing toggle | T9, T10 |
| Skewness, excess kurtosis, Jarque–Bera (Mukherji eq. 1) | W1 statistics | Distribution table | T11 |

---

## 3. Methodology (from Mukherji 2022, adapted)

### 3.1 What we keep from the paper

| Paper (Mukherji 2022) | Our implementation |
|---|---|
| **Monthly** returns, not daily or weekly | Same. Month-end prices only. |
| Month-end = the **last day ETFs traded** in that month; Bitcoin price taken on that same day (BTC trades every day) | Same. Take the last ETF trading date of each month from SPY, then take BTC's close on that date (or the last BTC close on or before it). |
| ETFs adjusted for dividends and splits (Yahoo) | Same: Yahoo **adjusted close**. |
| Stocks = **SPY**, bonds = **BOND** (PIMCO Active Bond ETF), gold = **GLD** | Same tickers. GLD is shown only as a comparison asset, not as part of the portfolio. |
| Risk-free = monthly return of **SHV** (iShares Short Treasury Bond ETF) | Same (adjusted close of SHV, monthly return). Cross-check against FRED `DGS3MO` converted with `(1 + y)^(1/12) − 1`, shown in DATA.md. |
| BTC added to 60/40 while **keeping the 60:40 proportion** of the rest (Table 7: 58.17 / 38.78 / 3.05) | Same rule: `w_SPY = 0.6 × (1 − w_BTC)`, `w_BOND = 0.4 × (1 − w_BTC)`. |
| Sharpe = (mean return − mean rf) / SD of returns (eq. 2) | Same. Monthly, then annualised as `× √12` and labelled. |
| Sortino = (mean return − mean rf) / downside deviation below rf (eq. 3) | Same (section 3.3). |
| Upside potential ratio (eq. 4) | Same. |
| Skewness, excess kurtosis, Jarque–Bera `JB = n/6 × (S² + EK²/4)` (eq. 1) | Same, population moments (section 3.3). |
| Correlations on **log** returns (continuously compounded), because returns are not normal | Same. Every other metric uses **simple** returns. |
| Beta vs SPY | Same. OLS slope of asset (or portfolio) simple returns on SPY simple returns. |

### 3.2 What we change, and why (write each one into DECISIONS.md)

| Change | Reason |
|---|---|
| **Fixed weight grid 0–10%** instead of Sharpe-maximising optimisation | Optimisation is Week 9, out of scope. A grid answers the user's question directly. |
| **Bitcoin from Yahoo `BTC-USD`** instead of CoinMarketCap | Free, no key, same source as the ETFs. Yahoo's BTC history starts 17 Sep 2014, so our first full month is **October 2014**, not May 2013 as in the paper. State this in the honesty panel. |
| **Window extended to the latest complete month** (paper ends April 2021) | Includes the 2022 crypto winter (BTC −76.6% Nov 2021 → Nov 2022), which the paper never saw. |
| **Add maximum drawdown and worst month** | The user's question asks for the "worst fall". The paper does not measure it. |
| **Add buy-and-hold vs monthly rebalancing** | Week 8 concept. The paper implicitly assumes constant weights (monthly rebalancing). |
| **Replication mode**: a preset window "May 2013 – Apr 2021 (paper)" clipped to the data we have (Oct 2014 – Apr 2021) | Lets the team compare our numbers with the paper's Tables 1–2 and 7, and explain the differences in the note. Exact equality is **not** expected (different BTC source, shorter window). |
| A **start-date selector** | Results depend heavily on the start date (one 2013 month dominates the paper's BTC mean: skewness 6.80). The user must see that. |

### 3.3 Formulas (implement exactly; each is a function in `R/core.R`)

Notation: `P_t` adjusted close at month-end t, `r_t` simple monthly return, `rf_t` monthly risk-free
return, `n` number of months, weights `w_i` summing to 1.

| Function | Formula / rule |
|---|---|
| `simple_returns(p)` | `r_t = P_t / P_{t−1} − 1`. First month has no return and is dropped. |
| `log_returns(p)` | `ln(P_t / P_{t−1})`. Used **only** for correlations. |
| `rf_from_annual_yield(y)` | `(1 + y)^(1/12) − 1` (cross-check only). |
| `growth_index(r, start = 1)` | `V_0 = 1`, `V_t = V_{t−1} × (1 + r_t)`. |
| `cagr(r)` | `(prod(1 + r))^(12 / n) − 1`. |
| `ann_mean(r)` | `mean(r) × 12` (arithmetic, labelled as such). |
| `vol_monthly(r)` | Sample SD, `sd(r)` (divides by n − 1). |
| `vol_annual(r)` | `sd(r) × √12`. |
| `max_drawdown(r)` | `V` = growth index **including the starting value 1**. `peak_t = max(V_0..V_t)`. `DD_t = V_t / peak_t − 1`. Max drawdown = `min(DD_t)`, a **negative** number. Also return the peak date, trough date and recovery date (NA if not recovered). |
| `worst_month(r)` | `min(r)` and its date. |
| `sharpe(r, rf)` | `mean(r − rf) / sd(r)`. Mukherji divides by the SD of **returns**, not of excess returns; follow the paper and say so in DECISIONS.md. Annualised: `× √12`. |
| `downside_dev(r, rf)` | `sqrt( sum( min(r_t − rf_t, 0)^2 ) / n )`. Divide by the **full n**, keep the zeros (Sortino's definition; Mukherji: "treating the differences as zero for returns above the risk-free return"). |
| `sortino(r, rf)` | `mean(r − rf) / downside_dev(r, rf)`. |
| `upside_potential(r, rf)` | `( sum( max(r_t − rf_t, 0) ) / n ) / downside_dev(r, rf)`. |
| `skewness(r)` | Population: `m3 / m2^(3/2)`, with `m_k = mean((r − mean(r))^k)`. |
| `excess_kurtosis(r)` | Population: `m4 / m2^2 − 3`. |
| `jarque_bera(r)` | `n / 6 × (S^2 + EK^2 / 4)`; p-value from χ²(2). |
| `beta(r, r_m)` | `cov(r, r_m) / var(r_m)`, plus its standard error from `lm(r ~ r_m)`. |
| `weights_60_40(w_btc)` | Returns `c(SPY = 0.6*(1−w_btc), BOND = 0.4*(1−w_btc), BTC = w_btc)`. Stops if `w_btc` is outside `[0, 0.10]`. |
| `portfolio_returns(R, w, rebalance = c("monthly", "none"))` | `"monthly"`: `r_p,t = Σ w_i r_i,t` with weights reset every month. `"none"` (buy-and-hold): start with `w`, let each sleeve's value grow with its own returns, never trade. |
| `sweep_btc(R, rf, grid = seq(0, 0.10, 0.01), rebalance)` | One row per BTC weight with every metric above, plus the deltas versus `w_btc = 0`. This table feeds the API and the "0–10%" chart. |

Rules for all functions: input vectors must be numeric with no `NA` after alignment; a function stops
with a clear message otherwise. Never silently drop rows inside `core.R`. Alignment happens in `data.R`
and the number of dropped dates is reported to the honesty panel.

---

## 4. Data

### 4.1 Series (also the DATA.md contract)

| Series | Source / ticker | Currency | Frequency pulled → used | Adjusted? | Official cross-check (≥ 2 dates) |
|---|---|---|---|---|---|
| S&P 500 ETF | Yahoo `SPY` | USD | daily → month-end | Yes (adjusted close) | Compare 2 closes with the issuer site (ssga.com) or another quote source |
| Bond ETF | Yahoo `BOND` | USD | daily → month-end | Yes | PIMCO NAV history on 2 dates |
| Risk-free | Yahoo `SHV` | USD | daily → month-end | Yes | FRED `DGS3MO` on the same 2 months: implied monthly rf should be close |
| Bitcoin | Yahoo `BTC-USD` | USD | daily (7 days a week) → ETF month-end dates | n/a (no dividends) | CoinMarketCap or another exchange quote on 2 dates |
| Gold (comparison only) | Yahoo `GLD` | USD | daily → month-end | Yes | LBMA gold price on 2 dates |
| USD/KZT (only if twist built) | National Bank of Kazakhstan official rate | KZT per USD | daily → month-end | n/a | Do **not** use Yahoo `KZT=X` before Feb 2014; it disagrees with the official rate |

### 4.2 Pipeline (`R/data.R`)

1. `pull_raw(tickers, from = "2013-01-01")` uses `quantmod::getSymbols(src = "yahoo")`. Each ticker is saved as
   `data/raw/yahoo_<TICKER>_<YYYY-MM-DD>.csv` with columns `date, open, high, low, close, adj_close, volume`,
   plus a sidecar row in `data/raw/MANIFEST.csv`: `file, ticker, source, url_or_function, pulled_at_utc, rows, first_date, last_date`.
2. If the pull fails for any ticker, fall back to the newest saved file for that ticker and set `offline = TRUE`.
3. `build_db(db = "data/qim.sqlite")` deletes and rebuilds the database from the newest raw file of each ticker:
   - table `prices_daily(ticker TEXT, date TEXT, adj_close REAL, source TEXT, pulled_at TEXT, PRIMARY KEY(ticker, date))`
   - table `month_ends(date TEXT PRIMARY KEY)`: the last SPY trading date of each **complete** month (drop the current, unfinished month)
   - table `prices_monthly(ticker TEXT, date TEXT, adj_close REAL)`: for BTC, the last close **on or before** each month-end date
   - table `meta(key TEXT PRIMARY KEY, value TEXT)`: pull dates, offline flag, first/last common month, dates dropped in joins
   - view `returns_monthly`, computed in R by `core.R` and written back as a table so SQL holds only stored values, not formulas
4. `load_panel(db, start, end)` returns a wide data frame `date, SPY, BOND, SHV, BTC, GLD` of month-end adjusted prices,
   inner-joined on date, plus the count and list of dates dropped by the join.

Use `DBI` + `RSQLite`. SQL is used to **store and query**. Formulas live in R (`core.R`), so they can be tested.

---

## 5. API and front end

### 5.1 `R/api.R` (plumber)

| Endpoint | Returns (JSON) |
|---|---|
| `GET /api/meta` | Available date range, tickers, pull dates, offline flag, dates dropped |
| `GET /api/results?btc=0.05&start=2014-10&end=2026-09&rebalance=monthly` | Headline sentence and numbers; metric table for 60/40 + w BTC, plain 60/40, 100% SPY; growth-of-$1 series; drawdown series |
| `GET /api/sweep?start=…&end=…&rebalance=…` | The `sweep_btc()` table for weights 0–10% |
| `GET /api/assets?start=…&end=…` | Mukherji Table 1/2-style stats per asset (SPY, BOND, BTC, GLD) and the log-return correlation matrix |
| `GET /api/honesty` | Text and fields for the honesty panel |
| `GET /` | Serves `www/index.html` and static files |

Validate every query parameter: `btc` in `[0, 0.10]`, `start < end`, at least 24 months in the window.
Return a clear JSON error otherwise.

### 5.2 `www/` (HTML + CSS + vanilla JS)

- `index.html`, `style.css`, `app.js`, `vendor/chart.umd.min.js` (local copy, pinned version, licence file kept).
- **Inputs:** BTC weight slider 0–10% (step 1%), start month, end month, preset "Paper window (2014-10 to 2021-04)",
  rebalancing toggle (monthly / buy-and-hold).
- **Headline card:** the sentence from `/api/results`, with units and the window.
- **Charts:** (1) growth of $1 for 60/40, 60/40 + w BTC, SPY; (2) drawdown curves for the same; (3) "0–10%" line chart of
  annualised return, annualised volatility and max drawdown against BTC weight, from `/api/sweep`.
- **Tables:** metric comparison; per-asset stats; correlation matrix.
- **Honesty panel (always visible):** sources and pull dates; adjusted close yes/no per series; currency USD (and the
  KZT conversion rate if the twist is on); frequency monthly; window; dates dropped in joins; survivorship note
  ("SPY, BOND, SHV, GLD are surviving ETFs; BTC is the surviving leading cryptocurrency: thousands of others failed");
  the paper-replication caveat; offline banner when relevant; and *"Historical simulation, not a forecast,
  not investment advice."*
- `app.js` only fetches JSON and draws it. Allowed: `toFixed`, `toLocaleString`, string building. Not allowed:
  computing returns, means, SDs, drawdowns or any metric.

---

## 6. Tests (`tests/testthat/`, run with `Rscript -e "testthat::test_dir('tests/testthat')"`)

At least **8 known-answer tests**, at least **3 of them calculated by hand** (shown in the NOTE annex).
Synthetic inputs are allowed **only** in tests and must carry a `# SYNTHETIC` comment.

| ID | Function | Input (SYNTHETIC unless stated) | Expected | Hand? |
|---|---|---|---|---|
| T1 | `simple_returns` | prices 100, 110, 99 | 0.10, −0.10 | ✔ |
| T2 | `cagr` | 12 months of +1% | 0.126825 (12.6825%) | ✔ |
| T3 | `vol_annual` | monthly SD of 2% | 0.069282 | |
| T4 | `max_drawdown` | growth index 1, 1.2, 0.9, 1.1 | −0.25, peak at 1.2, trough at 0.9, not recovered | ✔ |
| T5 | correlation helper | x = 1, 2, 3; y = 2, 4, 6 | 1 | |
| T6 | `sharpe` | r = 2%, −1%, 3%, 0%; rf = 0.5% each month | 0.27386 (monthly) | ✔ |
| T7 | `downside_dev`, `sortino`, `upside_potential` | r = 2%, −1%, 3%, −2%; rf = 0 | DD 1.1180%; Sortino 0.44721 monthly (1.54919 annualised); UPR 1.11803 | ✔ |
| T8 | `beta` | r_m = 1%, −2%, 3%, 0%; r = 2 × r_m | 2 | |
| T9 | `weights_60_40` | w_btc = 0.05 | SPY 0.57, BOND 0.38, BTC 0.05; sum 1; error for 0.11 | |
| T10 | `portfolio_returns` | 60/40, month 1: SPY +10%, BOND 0%; month 2: SPY −10%, BOND 0% | end value monthly-rebalanced 0.9964; buy-and-hold 0.9940 | ✔ |
| T11 | `excess_kurtosis`, `jarque_bera` | r = −2, −1, 0, 1, 2 | skew 0; EK −1.3; JB 0.352083 (n = 5) | ✔ |
| T12 | `rf_from_annual_yield` | y = 12.6825% | 0.0100 (1.00% a month) | |
| T13 | real-data check (not synthetic) | `BTC-USD` adjusted close, Nov 2021 peak → Nov 2022 trough | drawdown ≈ −76.6% (figure in the assignment brief, Yahoo pull 25 Sep 2026); tolerance ±1 pp | |
| T14 | API contract | `/api/results?btc=0.11` | HTTP 400 with an error message | |
| T15 | layer check | grep `www/*.js` for `Math.`, `reduce(`, `- 1)` on return arrays | none found (formatting only) | |

Every new function gets its test **before** the API uses it. All tests must pass before every commit.

---

## 7. Folder layout

```
btc_sleeve/
├── AGENTS.md              # this file (rules for every assistant)
├── CLAUDE.md              # one line: "Read AGENTS.md"
├── .cursorrules           # one line: "Read AGENTS.md"
├── README.md              # what it does (2 sentences), install, run in one command, run tests, what is reused vs new
├── PRODUCT_CARD.md        # assignment Appendix A format
├── DATA.md                # section 4.1 table filled in with real pull dates and cross-check values
├── DECISIONS.md           # syllabus 9.2: decision, alternatives, evidence, AI advice accepted/rejected
├── AI_USE.md              # syllabus 9.3: tool, where in the code, prompts, what was changed, how verified
├── HANDOFF.md             # 4 lines per assistant turn (see section 8)
├── CONTRIBUTIONS.md       # syllabus 9.4, signed by every member
├── NOTE.pdf               # max 3 pages + annex (hand calculations, test list, screenshots)
├── run.R                  # installs missing packages, pulls/falls back, builds DB, starts API, opens browser
├── renv.lock or install.R # pinned package versions
├── .gitignore             # .env, data/qim.sqlite, .Rhistory, .RData, .Rproj.user/
├── R/
│   ├── data.R
│   ├── core.R
│   └── api.R
├── www/
│   ├── index.html
│   ├── style.css
│   ├── app.js
│   └── vendor/chart.umd.min.js
├── data/
│   ├── raw/               # append-only CSVs + MANIFEST.csv
│   └── qim.sqlite         # rebuilt, not committed
└── tests/testthat/
    ├── test_core.R
    ├── test_data.R
    └── test_api.R
```

R packages (pin versions): `quantmod`, `DBI`, `RSQLite`, `plumber`, `jsonlite`, `testthat`.
Avoid anything else unless the team approves it in DECISIONS.md.

---

## 8. How to work (every request)

1. **Rule in one sentence.** Restate what the formula or feature must do.
2. **Hand value.** Confirm the expected number from section 6, or ask the team for it.
3. **Test first.** Write the failing test with that value.
4. **Code inside the scope fence.** Change only the files named in the request.
5. **Run all tests.** Show the output. Do not claim "tests pass" without running them.
6. **Show the diff** and explain it in plain words a finance student can check.
7. **Handoff entry** in `HANDOFF.md`, four lines:
   ```
   ## YYYY-MM-DD HH:MM  <assistant>  (<student who ran it>)
   Changed: <files and functions>
   Tests: <N passed / failed>
   Untested / next: <what is left; files not to touch>
   ```
8. When you suggest a methodological choice (window, rf proxy, rebalancing rule), write it as a proposal for
   `DECISIONS.md` and let the students accept or reject it. Do not silently decide.

### Never

- Invent, fill or smooth data; use synthetic data outside tests.
- Compute metrics in JavaScript or in SQL.
- Add forecasting, optimisation, machine learning, logins, cloud deployment or extra charts nobody asked for.
- Edit `data/raw/`, read `.env`, or commit a key.
- Change a test's expected value to make it pass. If a test fails, the code is wrong until the team says otherwise.

---

## 9. Acceptance checklist (the examiner's 8 checks; run before submission)

1. Clean laptop: `Rscript run.R` from the README opens the app within 10 minutes.
2. `testthat` runs: all pass, ≥ 8 exist.
3. One on-screen number (e.g. 60/40 + 5% BTC annualised volatility) recomputed in a spreadsheet from `data/raw/` matches.
4. Changing the BTC slider updates the headline and all charts.
5. Network off + restart: app runs from saved data and shows the offline banner.
6. `www/` contains no return arithmetic.
7. No keys or passwords in the repository.
8. Honesty panel shows source, pull date, currency, window and "not a forecast".

---

## 10. Reference

Mukherji, S. (2022). The asset class of Bitcoin and its contributions to investment portfolios.
*Journal of Business and Accounting*, 15(1), 2–19. Key items used: data and method section (pp. 6–8,
equations 1–4); Table 1 (descriptive statistics, 96 months May 2013 – Apr 2021); Table 2 (Sharpe, Sortino,
upside potential); Table 3 (log-return correlations); Table 7 (60/40 + BTC portfolios: 3.05% BTC raised the
Sharpe ratio from 0.32 to 0.37). Known limits to state in the note: window ends before the 2022 crash;
mean BTC return driven by a few extreme months (skewness 6.80); weights chosen by in-sample optimisation.
