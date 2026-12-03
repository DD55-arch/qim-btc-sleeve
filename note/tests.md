# Test list (NOTE.pdf annex)

Run: `Rscript -e "testthat::test_dir('tests/testthat')"` (after `Rscript run.R` has built the database).
Result on 19 Oct 2026: **25 tests, 99 expectations, 0 failed, 0 skipped** (also on a clean R library).
"Hand" = expected value calculated by hand on paper (shown in the annex). "SYNTHETIC" = made-up input, tests only.

## Formulas: `tests/testthat/test_core.R` (R/core.R)

| ID | Function | Input | Expected | Hand | Input type |
|---|---|---|---|---|---|
| T1 | `simple_returns`, `log_returns` | prices 100, 110, 99 | +0.10, −0.10; log: ln 1.1, ln 0.9 | ✔ | SYNTHETIC |
| T2 | `cagr`, `ann_mean`, `growth_index` | 12 months of +1% | CAGR 0.126825 (= 1.01¹² − 1); arithmetic ×12 = 0.12; index end 1.01¹² | ✔ | SYNTHETIC |
| T3 | `vol_monthly`, `vol_annual` | −2%, 0%, +2% (sample SD exactly 2%) | 0.02 monthly; 0.069282 annual (0.02 × √12) | | SYNTHETIC |
| T4 | `max_drawdown`, `worst_month` | returns giving the index 1 → 1.2 → 0.9 → 1.1 | −0.25 (0.9 / 1.2 − 1); peak 1.2 (Jan), trough 0.9 (Feb); not recovered; worst month −0.25 | ✔ | SYNTHETIC |
| T5 | `correlation` | x = 1, 2, 3; y = 2, 4, 6 | 1 | | SYNTHETIC |
| T6 | `sharpe` | r = 2%, −1%, 3%, 0%; rf = 0.5% | 0.27386 monthly (0.005 / 0.018257); × √12 annualised | ✔ | SYNTHETIC |
| T7 | `downside_dev`, `sortino`, `upside_potential` | r = 2%, −1%, 3%, −2%; rf = 0 | DD 0.011180 (√(0.0005 / 4)); Sortino 0.44721, annualised 1.54919; UPR 1.11803 | ✔ | SYNTHETIC |
| T8 | `beta` | r_m = 1%, −2%, 3%, 0%; r = 2 × r_m | beta 2, standard error 0 | | SYNTHETIC |
| T9 | `weights_60_40` | w_btc = 0.05; 0.11 | SPY 0.57, BOND 0.38, BTC 0.05, sum 1; error for 0.11 | | SYNTHETIC |
| T10 | `portfolio_returns` | 60/40; SPY +10% then −10%, BOND 0% | end value: monthly rebalanced 0.9964 (1.06 × 0.94); buy-and-hold 0.9940 (0.594 + 0.4) | ✔ | SYNTHETIC |
| T11 | `skewness`, `excess_kurtosis`, `jarque_bera` | −2, −1, 0, 1, 2 | skew 0; EK −1.3 (6.8 / 2² − 3); JB 0.352083 (5/6 × 1.69/4); p = e^(−JB/2) | ✔ | SYNTHETIC |
| T12 | `rf_from_annual_yield` | y = 12.6825% | 0.0100 a month | | SYNTHETIC |
| T16 | `to_kzt_returns` | +10% in USD, USD/KZT 450 → 495 | +0.21 (1.1 × 1.1 − 1); flat rate leaves returns unchanged; error if fx has the wrong length | ✔ | SYNTHETIC |
| – | input checks | NA; text; vectors of different length | stop with a message ("NA", "numeric", "length") | | SYNTHETIC |
| – | `sweep_btc` | 6 made-up months | 11 rows, weights 0, 0.01, …, 0.10; deltas 0 at w = 0; error for a weight of 0.2 | | SYNTHETIC |

## Data: `tests/testthat/test_data.R` (R/data.R, data/raw, data/qim.sqlite)

| ID | What | Input | Expected | Input type |
|---|---|---|---|---|
| T13 | BTC fall Nov 2021 → Nov 2022 | Yahoo BTC-USD daily adjusted close, 1 Nov 2021 – 30 Nov 2022 (`yahoo_BTC-USD_2026-10-19.csv`) | −76.6% ± 1 pp (got −76.63%: 67,566.83 on 8 Nov 2021 → 21 Nov 2022); peak in Nov 2021, trough in Nov 2022. On month-end prices the fall is about −70% | real data |
| – | `complete_month_ends` | trading days in Jan–Mar 2024, pull 5 Mar 2024 | 31 Jan and 29 Feb 2024 only (March not complete) | SYNTHETIC |
| – | `newest_raw_file`, `newest_fx_file` | empty dated files | newest dated pull wins; QIM file `nbk_USDKZT_kzt_lab_…` only if no dated pull; manual file never chosen | SYNTHETIC |
| – | offline NBK | dead address (port 9) | uses today's saved pull; QIM file only if no pull; nothing new written | SYNTHETIC |
| – | offline Yahoo | dead proxy (port 9) | uses the newest saved file, `offline = TRUE`, no new file | SYNTHETIC |
| – | database = raw files | `data/qim.sqlite` vs `data/raw` | no NA; month-ends are SPY trading days; SPY and BTC month-end prices equal the raw close; first SPY return = ratio of two raw prices; USD/KZT on every month-end; 2023-07-31 = 445.68 | real data |
| – | MANIFEST | `data/raw/MANIFEST.csv` | every raw file we created is listed with the right row count | real data |

## API and screen: `tests/testthat/test_api.R` (R/api.R, www/)

| ID | What | Input | Expected |
|---|---|---|---|
| T14 | input validation | `/api/results?btc=0.11`; `btc=abc`; start after end; window < 24 months; `rebalance=weekly` | HTTP 400 with an error message; `btc=0.05` gives 200 and a headline |
| T15 | layer check | every `www/*.js` (not `vendor/`) | no `Math.`, `reduce(`, `- 1)`: the screen does no arithmetic on returns |
| – | KZT view | `currency=EUR`; `btc=0.05&end=2023-06&currency=KZT`; full window in KZT | EUR → 400; KZT → 200, headline mentions tenge, Sharpe and Sortino are null (USD only), drawdown is a number; full window → 200 (uses the hand-entered 31.07.2023 rate) |
