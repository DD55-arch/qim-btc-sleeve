# REUSE_CHANGES.md — GA1 code reused in GA2 (The Rule Desk)

GA1 version: tag `ga1` (commit 025da5d). All functions below live in `R/core.R`
and keep their GA1 known-answer tests in `tests/testthat/test_core.R`.

## Reused unchanged

| Function | What it does (GA1) | GA1 test | Used in GA2 for |
|---|---|---|---|
| `simple_returns(p)` | `P_t / P_{t-1} - 1`, first month dropped | T1 | monthly returns of SPY, BOND, BTC, SHV |
| `weights_60_40(w_btc)` | `SPY = 0.6(1-w)`, `BOND = 0.4(1-w)`, `BTC = w`; stops outside 0–10% | T9 | the 57/38/5 risky part (w_btc = 0.05) |
| `portfolio_returns(R, w, rebalance)` | `r_p,t = Σ w_i r_i,t`, monthly rebalanced (or buy-and-hold) | T10 | benchmark and the risky part of the rule |
| `growth_index(r)` | `V_0 = 1`, `V_t = V_{t-1}(1 + r_t)` | T2 | growth-of-$1 chart |
| `cagr(r)` | `prod(1 + r)^(12/n) - 1` | T2 | headline table, trials.csv `cagr` |
| `vol_monthly(r)`, `vol_annual(r)` | sample SD; `sd(r) × √12` | T3 | headline table |
| `max_drawdown(r, dates)` | min of `V_t / max(V_0..V_t) - 1`, with peak / trough / recovery dates | T4 | headline table, trials.csv `mdd`, R8 drop rule |
| `worst_month(r, dates)` | `min(r)` and its date | — | headline table |
| `sharpe(r, rf, annualise)` | `mean(r - rf) / sd(r)` (Mukherji: SD of returns), `× √12` if annualised | T6 | headline table, trials.csv `sharpe`, R8 drop rule |

## Changes

<!-- To be filled by the team: any GA1 function that is changed for GA2, why, and which test covers it. -->
