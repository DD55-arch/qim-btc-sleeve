## Rule
Volatility targeting (10%) on 60/40 + 5% BTC, Oct 2015 – Sep 2026, monthly.

## Result
Test, Jan 2023 – Sep 2026: the rule earned 14.39% a year against 16.66% for the benchmark; maximum drawdown -4.38% against -5.67%; net of costs of 0.1% per unit of turnover the Sharpe difference is -0.066; break-even cost: NA (the rule is behind even at zero cost).

## Verdict
The difference in Sharpe (-0.066, interval [-0.180, 0.060]) is not distinguishable from zero. The rule mainly changes risk. Survives start dates: yes – at all three start dates in E4 (-0.063, -0.131, -0.166) the Sharpe difference stays negative, so the conclusion that the rule lags does not change. Neighbours: plateau – the 12-month window is not an isolated lucky peak: in train it is close to the 6-month window (-0.108 vs -0.142), and in validation close to the 24-month window (-0.109 vs -0.078) and even behind the 6-month window (+0.117). By our R8 we drop the rule.

## Limits
27 configurations were tried (24 train/validation + 3 test). The test period was opened once for the evidence; the test months were read a second time only to draw the wealth chart, with the frozen settings, and no number changed (checked to 1e-10). The result may fail because the test window is short (45 months), the 24-month neighbour sat in cash for its entire first year, and the sample covers only a single Bitcoin cycle.
