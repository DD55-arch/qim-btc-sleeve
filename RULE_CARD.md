# Rule Card — Volatility-targeted 60/40 + 5% BTC

## R1 Question
If we had held 60/40 + 5% BTC, but moved part of the money to cash
whenever the forecast volatility of the portfolio was above 10% a year,
would we have been better off than always holding the portfolio fully,
and how sure are we?

## R2 Universe and data
- Assets: SPY (stocks), BOND (bonds), BTC-USD (bitcoin), SHV (cash / risk-free).
- Source: Yahoo Finance, the same raw files as GA1 (data/raw/, append-only).
- Price type: adjusted close.
- Frequency: monthly returns at ETF month-ends.
- Window: October 2014 to the last full month in our raw data.
- Portfolio inside the risky part: 57% SPY, 38% BOND, 5% BTC
  (60/40 of the remaining 95%, as weights_60_40 in GA1), rebalanced monthly.

## R3 Signal (formula at close of month t)
TODO — written by the team, no AI.

## R4 Position held in month t+1
TODO — written by the team, no AI.

## R5 Timing (information -> decision -> return)
TODO — written by the team, no AI.

## R6 Benchmark and why
60/40 + 5% BTC (57/38/5), always 100% invested, rebalanced monthly,
same months as the rule.
Why: it differs from the rule in only one thing — it has no rule.
If the rule does better, the difference comes from the rule.

## R7 Parameters and allowed ranges
- Volatility forecast: standard deviation of the last 12 monthly returns x sqrt(12).
  Allowed neighbours: 6 and 24 months.
- Second forecast method: EWMA with lambda = 0.90.
  Choice between the two is made on the validation period only,
  by forecast accuracy (RMSE), not by Sharpe.
- Target volatility: 10% a year. Fixed, not tuned.
- Maximum position: 100% (no leverage).
- Main BTC weight: 5%. Other weights (0%..10%) are extra trials in trials.csv.
- Costs: 0%, 0.1%, 0.5% per unit of turnover.
- Switch: a month where the position changes by more than 5 percentage points
  (also reported for 2 and 10 pp).
- Train: Oct 2014 – Dec 2020. Validation: Jan 2021 – Dec 2022.
  Test: Jan 2023 – last month, opened once; the date is recorded in DECISIONS.md.

## R8 When we drop the rule (decided before the test)
We drop the rule if, on the test period, at least one is true:
1. The interval for the Sharpe difference (rule minus benchmark) contains 0,
   AND the rule's maximum drawdown is less than 2 percentage points better.
2. With costs of 0.1%, the rule's Sharpe is lower than the benchmark's.
Main metric for the verdict: the Sharpe difference with its interval (E2).
Other metrics are supporting only.
