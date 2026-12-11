# Data contract: fresh-series pipeline (Final project)

One command runs the FROZEN rule (tag freeze-ga2) on one unseen price series:

```
Rscript R/run_fresh.R <path_to_csv> [--rf <path_to_rf_csv>] [--out <folder>]
```

Default output folder: `evidence/fresh/` (`data_log.txt`, `E1.csv`, `monthly.csv`, `wealth.png`).
Nothing is downloaded. Historical simulation, not a forecast, not investment advice.

## Input file

| Item | Contract |
|---|---|
| Format | CSV with a header row. Separator `,` (or `;` if the header has no comma). |
| Date column | Named `date` (any capitals/spaces, e.g. `Date`). Format `YYYY-MM-DD` or `YYYY/MM/DD`; a time after the date is ignored. Other formats stop the run (we do not guess day/month order). |
| Price column | First match wins: `adj_close` / `Adj Close` / `adjusted close` > `price` > `close`. `close` is accepted only as a last resort and logged as possibly not adjusted for dividends/splits. Other columns are ignored. |
| Price values | Positive numbers with a `.` decimal point, no thousands separators. Empty, `NA`, `null`, `-` = missing. |
| Frequency | Daily, weekly or monthly, detected from the median gap between dates (<= 4 days daily, 5-10 weekly, 20-40 monthly). Anything else stops the run. |
| Length | At least 24 monthly returns (25 month-end prices): 12 months warm up the forecast, then at least 12 are judged. |
| Currency | Any, but one currency for the whole file. Returns are in that currency. |

## Checks (all written to `data_log.txt`; nothing is fixed silently)

| Check | What happens |
|---|---|
| Missing price | Row dropped, dates listed. No value is filled in. |
| Non-numeric price | Row dropped, values listed. |
| Non-positive price | **Stop.** |
| Bad or missing date | **Stop.** |
| Unsorted dates | Rows sorted by date, logged. Prices unchanged. |
| Duplicate dates, same price | One copy kept, dates listed. |
| Duplicate dates, different prices | **Stop** (we cannot know which is right). |
| Gaps | Listed (daily > 5 days, weekly > 10, monthly > 35). Not filled. |
| Detected frequency | Logged. |
| Unfinished last month | Dropped and logged: daily data whose last date + 3 days, or weekly data whose last date + 7 days, is still in the same month. Monthly data: kept. |
| Whole calendar month without a price | **Stop** (a return would span two months). |
| Extreme month (return beyond +-50%) | Listed and **kept** (not removed or capped). |
| Fewer than 24 monthly returns | **Stop.** |

Month-end price = the last valid price in each calendar month.

## Risk-free (cash) series

- `--rf <file>`: a price series of a cash-like fund, same contract and same checks (log lines marked `(rf)`).
- No `--rf`: the newest `data/raw/yahoo_SHV_*.csv` (adjusted close), same checks.
- Months not covered by the rf series get rf = 0, and the log says which months.

## The rule (frozen, not changed)

Settings read from `evidence/evidence.json` (written before tag freeze-ga2), formulas from `R/core.R`:
sigma_hat_t = SD of the last 12 monthly returns x sqrt(12); w_t = min(1, 0.10 / sigma_hat_t);
position in month t+1 = w_t, the rest in cash (rf); cost 0.1% per unit of turnover; position 0 before the first signal.
Benchmark: buy-and-hold of the same series, always 100% invested, no cost, the same months.
Evaluated months: from month 13 (the first month that holds a position from a signal) to the last month.

## Output E1.csv

Rows: `Rule SD-12 net 0.1%`, `Rule SD-12 gross`, `Buy-and-hold`. Columns: n, window, CAGR, annualised vol,
annualised Sharpe = mean(r - rf)/sd(r) x sqrt(12) with Lo (2002) SE, max drawdown, worst month and its date,
5% historical VaR (monthly, type 7), average position, turnover per year, and the Sharpe difference
(rule - buy-and-hold) with the 95% paired circular block bootstrap interval (block 6, B 2000, seed 20261204).

## Rehearsal

`data/rehearsal/GLD_daily_public_style.csv` is built from `data/raw/yahoo_GLD_2026-10-22.csv` by
`Rscript data/rehearsal/make_gld_csv.R`, in the column layout of a Yahoo Finance download.
