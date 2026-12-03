# Product card - Bitcoin Sleeve Lab

Team: [names, student IDs]      Track: 5 (Crypto sleeve) + twist: **KZT view for an Almaty-based investor** (confirmed by the team)
What would make the user stop trusting it: a number on screen that cannot be traced to a file in data/raw.
User: a KBTU student or young professional in Almaty with savings in a 60/40 ETF portfolio, curious about "a little Bitcoin".
Question: What does 0-10% Bitcoin do to a 60/40 portfolio's return, volatility and worst fall?
Decision it supports: whether to add a small Bitcoin sleeve, and how large, knowing its historical cost in drawdown.
Headline number: change in maximum drawdown (percentage points) of 60/40 + w% BTC vs plain 60/40, over the chosen window, with the change in annualised return and volatility.
Benchmark: the same 60/40 with 0% Bitcoin; second line 100% SPY.

Twist - KZT view: a "Currency: USD / KZT" switch. In KZT, every monthly USD return is converted with the official
National Bank of Kazakhstan (NBK) USD/KZT rate on the month-end dates: r_KZT = (1 + r_USD) x (FX_t / FX_t-1) - 1
(core.R `to_kzt_returns`, test T16). The page then shows return, volatility, drawdown and growth of 1 tenge as the
Almaty investor lived them (tenge devaluations included). Sharpe, Sortino and upside potential stay USD only, because
the risk-free rate (SHV) is a dollar rate. Yahoo KZT=X is not used.

Course concepts used (at least 4, from at least 3 weeks):
| Concept | Week | Feature on screen | Test with known answer |
|---|---|---|---|
| Returns, compounding, CAGR | W3 | Growth-of-$1 / growth-of-1-tenge chart | T1, T2 |
| Currency conversion of returns | W3 | KZT view | T16 |
| Volatility, max drawdown | W4 | Risk table, drawdown chart, headline | T3, T4 |
| Sharpe, Sortino, risk-free | W5 | Risk-adjusted table | T6, T7 |
| Beta vs SPY | W6 | Risk table | T8 |
| Weights, rebalancing vs buy-and-hold | W8 | Rebalancing toggle | T9, T10 |

Data contract: see DATA.md.
One hand calculation we will reproduce in a test: T10 (60/40, SPY +10% then -10%, BOND 0%: rebalanced 0.9964, buy-and-hold 0.9940).
Second hand calculation for the twist: T16 (+10% in USD while USD/KZT goes 450 -> 495: 1.1 x 1.1 - 1 = +21% in KZT).
