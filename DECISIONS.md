# Decision record 
1. Fixed grid 0–10% instead of optimisation. The paper used maths to find the “best” Bitcoin share. We just show every share from 0% to 10%. Optimisation is Week 9, which is not part of this assignment, and the user wants to see what each share does anyway.
AI: Claude suggested this, we agreed.

2. Bitcoin data from Yahoo, not CoinMarketCap, AlphaVantage. Yahoo is free, needs no key, and all our other prices come from it too. The downside: Yahoo’s Bitcoin data only starts in September 2014.
AI: Claude suggested this, we agreed.

3. Data up to the last full month (September 2026). The paper stopped in April 2021, before the big 2022 crash. We include 2022, which matters most for the “worst fall”.
AI:Claude suggested this, we agreed.

4. Bitcoin is added while keeping 60:40 for the rest. With 5% Bitcoin, we hold 57% stocks and 38% bonds. The paper did the same, so the portfolio is still “60/40 plus a bit of Bitcoin”.
AI: Claude suggested this, we agreed.

5. Sharpe = (average return − risk-free rate) / standard deviation of returns. This is the same formula as the paper, so we can compare our numbers with its numbers.
AI: Claude suggested this, we agreed.

6. Downside deviation divides by all months, not only the losing months. This is the standard Sortino definition. Dividing only by losing months would make the risk look too big.
AI: Claude suggested this, we agreed.

7. We added maximum drawdown and a rebalancing switch. The user asks about the “worst fall”, which the paper did not measure. Rebalancing is a Week 8 topic.
AI: Claude suggested this, we agreed.

8. Twist: a view in tenge (KZT) using the official National Bank rate. Our user lives in Almaty and thinks in tenge. We don’t use Yahoo’s KZT=X rate because it doesn’t match the official rate before 2014.
AI: Claude suggested the idea, our team chose it.

9. Converting to tenge: (1 + USD return) × (rate now / rate last month) − 1. We use the rate on the same month-end dates as the prices. Check: +10% in USD while the rate goes from 450 to 495 gives +21% in KZT.
AI: Claude suggested this, we checked it by hand.

10. Sharpe and Sortino are shown in USD only. Our risk-free rate (SHV) is a dollar rate. A tenge version would need a tenge deposit rate, and we don’t have that data.
AI: Claude suggested this, we agreed.

11. The rate for 31 July 2023 (445.68 ₸) was added by hand. The National Bank’s website doesn’t return this date. We took the official rate from a site that publishes National Bank rates and saved it as a separate file. We didn’t make up a number or use the 27 July rate instead.
AI: Claude Code asked us what to do. We rejected both of its options and used the real official rate.

12. In KZT, beta is measured against SPY in KZT; the asset table stays in USD. You should compare things in the same currency. The asset table describes the assets themselves, like in the paper.
AI: Claude Code suggested this, we agreed.

13. The backup rate file is used only without internet. Fresh data from the National Bank is more exact and tied to each date. The backup file is only there so the app still works offline.
AI: Claude suggested this, we agreed.


