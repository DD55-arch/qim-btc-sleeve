# REUSE_CHANGES.md — GA1 code reused in GA2 (The Rule Desk)

GA1 version: tag `ga1` (commit 025da5d). GA2 work: branch `ga2`; frozen before the test period at tag `freeze-ga2`.

## Reused unchanged from GA1

| What | Where | GA1 test | Used in GA2 for |
|---|---|---|---|
| Raw data files and data loader: `newest_raw_file`, `build_db`, `load_panel`, `read_meta` | `R/data.R`, `data/raw/` | `test_data.R` | month-end prices of SPY, BOND, BTC-USD, SHV (no new download) |
| `simple_returns(p)` | `R/core.R` | T1 | monthly returns |
| `weights_60_40(w_btc)` | `R/core.R` | T9 | the 57/38/5 risky part (w_btc = 0.05) |
| `portfolio_returns(R, w, "monthly")` | `R/core.R` | T10 | benchmark and the risky part of the rule |
| `growth_index(r)` | `R/core.R` | T2 | growth of $1 for the Rule Lab chart |
| `cagr(r)` | `R/core.R` | T2 | E1, E3, E4, trials.csv |
| `vol_annual(r)` | `R/core.R` | T3 | E1 |
| `max_drawdown(r)` | `R/core.R` | T4 | E1, E3, E4, trials.csv, R8 |
| `worst_month(r, dates)` | `R/core.R` | — (GA2 hand value −0.055 in `test_evidence.R`) | E8 |
| `sharpe(r, rf, annualise)` = mean(r − rf) / sd(r) | `R/core.R` | T6 | the one Sharpe of GA2 (E1–E8, DECISIONS.md) |
| App shell: plumber API with static files, `style.css`, local Chart.js, test harness | `R/api.R`, `www/`, `tests/testthat/` | T14, T15 | Rule Lab page and its endpoint |

## New in GA2

| What | Where | Tests |
|---|---|---|
| Rule functions: `vol_forecast_sd`, `vol_forecast_ewma`, `target_weight`, `rule_returns` | `R/core.R` | `test_rule.R`: toy hand values (team Excel), look-ahead canaries, costs, 0 ≤ w ≤ 1 |
| Evidence functions: `sharpe_se_lo`, `var_hist`, `sharpe_diff_boot`, `break_even_cost`, `forecast_rmse`, `position_stats`, `expected_max_sharpe` | `R/core.R` | `test_evidence.R`, `test_rule.R`: hand values (team Excel, sheet "Evidence checks"), bootstrap and break-even properties |
| Evidence scripts: train + validation (`R/evidence.R`), test opened once (`R/evidence_test.R`), growth of $1 for display (`R/evidence_series.R`) | `R/`, outputs in `evidence/`, `trials.csv` | `test_rule_lab.R` (series reproduces frozen CAGRs) |
| Rule Lab: `/api/rule_lab` endpoint, `www/rule_lab.html`, `www/rule_lab.js` | `R/api.R`, `www/` | `test_rule_lab.R` (every number equals the evidence files), T15 (no arithmetic in JS) |
| Documents: RULE_CARD.md, RESULT_CARD.md, trials.csv, this file | root | — |

## Changed

- **No GA1 function in `R/core.R` or `R/data.R` was changed.** GA2 only added functions below the GA1 code.
- `R/api.R`: one endpoint added (`/api/rule_lab`); the GA1 endpoints are unchanged.
- `www/index.html`: one link to the Rule Lab added under the header.

## Dropped (not used in GA2; still in the GA1 app, unchanged)

- KZT view, the 0–10% BTC sweep, buy-and-hold rebalancing, Sortino / upside potential, skewness / Jarque–Bera, beta, the Mukherji asset tables and correlation matrix.
- Ideas considered and not used in GA2 (see DECISIONS.md): GARCH forecast, a 10-month trend filter on BTC, the Kazakh stock market.
