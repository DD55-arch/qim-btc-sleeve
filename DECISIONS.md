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


## GA2 — The Rule Desk (decided 4 Dec 2026, before any code or results)

Rule type. We chose volatility targeting, following Johansson & Boyd (2024).
Alternative was a 10-month trend filter on BTC. Decided by the team.

Main BTC weight: 5%. It is the GA1 headline weight, and at 5% the extra risk
is already visible (volatility 10.0% for 60/40 vs 11.3% with 5% BTC in GA1).
Other weights are extra trials.

What the rule reduces: the whole portfolio, not only BTC. Sales are in the
same 57/38/5 proportion. Reason: this is how Johansson & Boyd do it, and if
only BTC were cut, the 10% target could not be reached in years like 2022,
when 60/40 alone was more volatile than 10%.

Volatility forecast: standard deviation of the last 12 monthly returns as the
main method, EWMA (lambda 0.90) as the second. GARCH was considered and
rejected: it needs much more data than our ~70 monthly returns in train.

Target volatility: 10% a year, equal to plain 60/40 volatility in GA1.
Meaning: "hold bitcoin without adding risk above plain 60/40".

No leverage: position is at most 100%. The rule can only lower risk.

Cash is SHV (short US Treasury bills), the same risk-free rate as in GA1's
Sharpe. Not BOND, because long bonds can fall (they did in 2022). Not a bank
deposit: no single public data series, and it is in tenge, not dollars.

Benchmark: the same 60/40 + 5% BTC, always fully invested.

Costs: 0%, 0.1% and 0.5% per unit of turnover. 0.1% is our assumption for
large ETFs, not a measured fact.

Switch definition: a position change of more than 5 percentage points.
This only affects the switch count in the table, not returns or costs.

Train / validation / test: Oct 2014 – Dec 2020 / 2021–2022 / Jan 2023 onward.
Validation includes 2022, when stocks, bonds and BTC all fell.
The test is opened once. Test opening date: Test period opened once on 4 Dec 2026 at 07:28:18 (UTC+5, computer clock), after tag freeze-ga2.

Drop rule (R8): proposed by Claude, accepted by the team (see RULE_CARD.md).

Not used: the Kazakh stock market and a local stock/bond package, because
their history is too short for a train/validation/test split. Idea raised by
Daniyar, data problem pointed out by Claude, decision by the team.

Sharpe = mean(r - rf)/sd(r), as in GA1 (Mukherji 2022), used in E1, E2,
E3 and E5. Decided by the team on 4 Dec 2026.

Sharpe = mean(r - rf)/sd(r), as in GA1, used in E1-E8. Team, 4 Dec 2026.

Realistic cost 0.1% per unit of turnover: Schwab assumes
0.15% per round trip for an active ETF investor (~0.075% per side); we round up
because BTC spreads are wider. Source: https://www.schwab.com/learn/story/etfs-how-much-do-they-really-cost

Data: Oct 2014 - Sep 2026, 144 monthly returns, no new
download. Train 75 returns, validation 24, test 45. The first 12 months are
warm-up; rule and benchmark are both evaluated from Oct 2015.
Position before the first signal = 0 (as in the toy).

E7 (multiple testing): the Week 11 slides are not available to us, so the formula is taken from
the paper, not the slides: expected maximum Sharpe of N noise rules, Bailey & Lopez de Prado (2014),
E[max SR] = SE * ((1 - g) * qnorm(1 - 1/N) + g * qnorm(1 - 1/(N * e))), g = 0.5772157 (Euler-Mascheroni).
Known value: N = 100, SE = 1 gives about 2.53. Team, 4 Dec 2026.

Test months were read a second time on 4 Dec 2026
(R/evidence_series.R) only to draw the chart, frozen settings, all CAGRs
equal to the first opening to 1e-10. Team decision: keep the chart and
report this.

After freeze-ga2 we added one canary test (same-month
position) found by review; no change to core.R, parameters or evidence.


## Final project — post-freeze diagnostics and forward ledger (11 Dec 2026)

Post-freeze diagnostics added after GA2 feedback (professor asked about
autocorrelation, heteroskedasticity and correlations). Descriptive only; rule
and parameters unchanged; not counted as trials because no configuration was
changed. Note: 144 monthly observations, tests have low power.

Freeze tag: tag freeze-w13 does not exist in this repository; our freeze tag
is freeze-ga2. R/core.R and evidence/evidence.json are identical to freeze-ga2.

What was added (one command: Rscript R/diagnostics.R; base R only):
- R/diagnostics_fns.R (new pure functions: ljung_box, arch_lm, rolling_cor,
  forecast_quality), tested first in tests/testthat/test_diagnostics.R.
- evidence/diagnostics.csv: Ljung-Box on returns and on squared returns (lags 6
  and 12), ARCH-LM (r^2 on 6 lags of r^2, LM = n*R^2, chi-square(6), squared
  returns not demeaned), and forecast quality of the frozen SD(12) forecast vs
  |r(t+1)|*sqrt(12), compared with a naive constant forecast = annualised SD of
  the TRAIN returns of the same series. Series: 57/38/5 portfolio, SPY, BOND,
  BTC. Samples: TRAIN (Oct 2014 - Dec 2020, 75 returns) and FULL (Oct 2014 -
  Sep 2026, 144 returns). Forecasts are judged from Oct 2015 (first 12 months
  have no forecast).
- evidence/rolling_corr.csv: 24-month rolling correlations SPY-BTC, SPY-BOND,
  BTC-BOND on LOG returns (our GA1 rule for correlations, Mukherji 2022).
- evidence/rolling_vol.csv: 12-month rolling annualised volatility of the
  portfolio and BTC (core.R vol_forecast_sd, unchanged).
- The FULL sample reads the test months again. This is descriptive only: no
  setting was chosen or changed from it, and trials.csv was not touched.
- The naive constant uses the TRAIN volatility, so on TRAIN it is an
  in-sample number (it knows the train average); this favours the naive line.

Forward ledger: forward_ledger.csv, one line per data update, written by
Rscript R/forward_ledger.R with the frozen functions (no new download).
First line: data through Sep 2026, so the signal is for Oct 2026, a month that
has already passed on 11 Dec 2026; it becomes a true forward record only from
the next data pull. commit_hash is the commit checked out when the line was
computed (a file cannot contain the hash of the commit that adds it).
AI: Claude Code wrote the code and tests; team specified the tests and wording.


## Final project — fresh-series pipeline (11 Dec 2026)

Post-freeze, descriptive. The frozen rule runs on one unseen price CSV with one
command: Rscript R/run_fresh.R <csv> [--rf path]. Contract and checks: DATA_CONTRACT.md.
Rule and parameters unchanged (read from evidence/evidence.json; formulas from
R/core.R, unchanged since freeze-ga2). Not counted as trials: no configuration
was changed or chosen; trials.csv is not touched.

Choices made by Claude Code for this pipeline (team to accept or reject):
- Data problems are never fixed silently. Missing / non-numeric prices: row
  dropped and logged. Unsorted: sorted and logged. Duplicate dates with the same
  price: one copy kept, logged. Stop (with the reason in the log) for: bad dates,
  non-positive prices, duplicate dates with different prices, a whole calendar
  month without a price, unknown frequency, fewer than 24 monthly returns.
- Extreme months (beyond +-50%) are listed and kept, not removed.
- Month-end = last valid price in each calendar month (not SPY trading days,
  because the fresh series may have its own calendar). An unfinished last month
  of daily/weekly data is dropped and logged.
- 24 monthly returns minimum: 12 to warm up SD-12, at least 12 to judge.
- Evaluated months start at month 13 for both rule and buy-and-hold, as in GA2.
- rf: --rf file if given; else SHV from data/raw; months without rf get rf = 0,
  logged.
- Rehearsal on GLD (daily, built from data/raw, Yahoo download layout),
  Feb 2014 - Sep 2026, 152 evaluated months. This re-uses data we already had;
  it is a rehearsal of the pipeline, not new evidence for the rule.
AI: Claude Code wrote the code, tests and DATA_CONTRACT.md; team specified the checks.


## Final project — public static copy on GitHub Pages (11 Dec 2026)

Goal: anyone can open the product by link without R. The local app
(Rscript run.R) is unchanged. Build: Rscript R/build_static.R -> docs/.
Choices made by Claude Code (team to accept or reject):
- No new formulas: the build asks the same API (R/api.R) every question the
  pages can ask and saves each answer as a JSON file (docs/data/). The pages
  are the local www/ pages with app.js and rule_lab.js unchanged, plus
  static_src/static_api.js, which answers fetch("/api/...") from those files.
- Precomputed: BTC weight 0-10% x USD/KZT x monthly/buy-and-hold x two windows
  (full Oct 2014 - Sep 2026, and the paper window Oct 2014 - Apr 2021) = 88
  result answers. Free start/end months are locked in the static copy
  (about 7,400 windows x 44 would be needed); any window: run the app locally.
- Data: a temporary database built from data/raw (no download);
  data/qim.sqlite is not touched. R/api.R got one line: an optional QIM_DB
  environment variable naming that database (default unchanged).
- The build switches R to UTF-8 and defines `%||%` only if R is older than
  4.4 (needed in this container, R 4.3.3; README asks for R 4.5.3).
- manifest.json records the commit checked out at build time (the commit
  before the one that adds docs/), as in forward_ledger.csv.
- tests/testthat/test_static.R: every docs/data answer equals the API answer
  (byte for byte), GA1 headline numbers are recomputed from data/raw with
  core.R, Rule Lab and About data equal the evidence and Markdown files.
  Rebuild docs/ after any change to the app, the evidence or the data.
R/core.R, parameters and evidence files unchanged.
AI: Claude Code wrote the build, the static layer and the tests.


## Final project — RU / EN language switch (11 Dec 2026)

A RU / EN switch in the header of every page, in the local app and the static
copy (same files: www/i18n.js, www/i18n.json, copied to docs/). Default EN;
the choice is kept in localStorage (inside try/catch: without localStorage the
page works in English and the switch still works for that visit).
Choices made by Claude Code (team to accept or reject):
- Words only: numbers are formatted by the page scripts the same way in both
  languages (English number format, decimal point). Sentences with numbers
  that come from the API (headline, honesty panel) are translated by patterns
  that copy the matched parts unchanged.
- Team texts stay in English as written (verdict from RESULT_CARD.md, the R1
  question from RULE_CARD.md). In Russian mode a one-line Russian summary is
  shown under them, marked "перевод / translation". The summaries are written
  by Claude Code, contain no numbers, and are shown only while the team text is
  exactly the text they were written for (a changed verdict shows no summary
  until i18n.json is updated; tests/testthat/test_i18n.R fails as a reminder).
- Not translated: tickers, file names, dates, technical names (e.g. ARCH-LM),
  the month names inside the browser's own month inputs, and rare API error
  messages other than the window errors.
- Tests: test_i18n.R checks both languages for every key, the same numbers in
  Russian and English text, a Russian version of every sentence the pages show,
  and runs tests/browser/i18n_numbers.js (Playwright; skipped if Node.js or
  Playwright is missing): every number and chart identical in RU and EN.
No change to R/core.R, R/api.R, parameters or evidence files.
AI: Claude Code wrote the switch, the Russian text and the tests; the team should
read the Russian text once.

## Final project — navigation, Final tab, gold theme (11 Dec 2026)
JB hidden from the product display on 11 Dec 2026 (team choice); still computed in core.R.
(Only the two rows "Jarque–Bera statistic" and "Jarque–Bera p-value" were removed from the per-asset table in
www/app.js. R/core.R, its test T11 and the /api/assets fields jarque_bera, jb_p_value are unchanged.)
Display only; the rule, its parameters, the evidence files and every number are unchanged (no new trial).
- Top menu on every page, local app and static copy (www/nav.js): Portfolio (GA1) | Rule Lab (GA2) | Final | About.
  The RU/EN switch sits at the right end of the menu.
- Final page (www/final.html, final.js): the Final-project sections moved from the Rule Lab page (diagnostics with
  the Train/Full switch, rolling correlation and volatility charts, forward ledger, fresh-series GLD rehearsal),
  plus a one-line plain explanation per test and a "What changed after GA2" list. Data still from /api/rule_lab.
- New in the API (R/api.R): the growth-of-$1 lines of the GLD rehearsal chart, made with growth_index() from
  core.R on the evaluated months of evidence/fresh/monthly.csv (rule net 0.1% and buy-and-hold). Tested: equal to
  the cumulative product of the file and ends at the CAGRs of evidence/fresh/E1.csv.
- The About page is now part of the local app too (www/about.html, /api/about); the static copy saves that
  answer as docs/data/about.json (102 JSON answers instead of 101).
- Gold "bitcoin coin" theme (www/style.css): dark charcoal background, gold #F7931A / #D4A017 accents, a round
  coin logo with the ₿ sign drawn in SVG (no image file, no brand logo). Chart colours changed only (60/40 + BTC
  gold, 60/40 light blue, SPY grey); chart data unchanged. Works on a phone (checked at 390 px width).
Choices made by Claude Code (team to accept or reject): the colours, the text of the explanations and of the
"What changed" list (English and Russian), and showing the GLD chart from the API rather than the saved PNG.

## Final project — historical calculator (11 Dec 2026)
A "Calculator" tab (local app and static copy, RU/EN): a preset amount run through one strategy over one window.
Historical simulation only; big banner "Historical simulation, not a forecast or advice." Display only: the rule,
its parameters and the evidence files are unchanged, and nothing here is a trial.
- Numbers: R/api.R (/api/calculator) with core.R (growth_index, cagr, vol_annual, max_drawdown, var_hist,
  portfolio_returns, rule_returns, to_kzt_returns) and calc_summary() in the new R/calculator_fns.R (known-answer
  tests in tests/testthat/test_calculator_fns.R). The static copy saves the answer for every preset (250 files).
  calculator.js only formats.
- Presets: $1,000, $10,000, $100,000, 1,000,000 ₸, 5,000,000 ₸; BTC 0-10% (step 1%); costs 0 / 0.1% / 0.5%.
Choices made by Claude Code (team to accept or reject):
- The frozen rule runs on 57/38/5 only, so with the rule the BTC weight is locked at 5%. Other weights would be a
  new, untested rule (not shown, not computed).
- Costs apply to the rule only; fixed 60/40 + BTC and buy-and-hold pay no costs (as in GA1).
- Windows are the same for every strategy: "full" = Oct 2015 - Sep 2026 (the rule's whole evaluated period; the
  rule needs the 12 months before it for its first signal), "test" = Jan 2023 - Sep 2026 (GA2 test period). The
  rule runs on the whole history and the window's months are taken, as in the GA2 evidence.
- KZT: the GA1 conversion (to_kzt_returns, NBK rate). Fixed and buy-and-hold convert each asset first, as GA1; the
  rule's signal stays in USD and its monthly result is converted.
- Worst fall in money = value at the trough minus value at the peak of the largest % drawdown. Worst month in
  money = the month with the largest loss in money (value at the start of the month x its return); it can differ
  from the worst % month. 5% VaR in money = historical monthly 5% VaR (type 7) x the start amount.
Checks: tests/testthat/test_calculator.R (3 combinations equal a fresh calculation from data/raw; amount scaling;
rule 5%/0.1% and fixed 57/38/5 equal evidence/wealth_series.csv; KZT fixed equals the GA1 KZT result).

