# Handoff log (newest at the bottom). Four lines per turn, written by the person who ran the assistant.

## YYYY-MM-DD HH:MM  <assistant>  (<student>)
Changed:
Tests:
Untested / next:

## 2026-10-19 (step 1)  Claude Code, Opus 5.5  (student: ?)
Changed: R/core.R (all section 3.3 functions), tests/testthat/test_core.R (T1–T12 + input checks + sweep_btc)
Tests: 14 passed / 0 failed (43 expectations)
Untested / next: data.R, api.R, www/ not started; T13–T15 not written yet

## 2026-10-19 18:54  Claude Code, Opus 5.5  (student: ?)
Changed: R/data.R (pull_raw, newest_raw_file, build_db, load_panel, read_meta, refresh_data); data/raw/ 5 CSVs pulled 2026-10-19 + MANIFEST.csv; data/qim.sqlite built (145 common month-ends 2014-09-30 → 2026-09-30, 20 dropped, all before BTC start)
Tests: 14 passed / 0 failed (43 expectations); no tests for data.R yet (test_data.R not written)
Untested / next: offline fallback not tried with network off; test_data.R and T13 (BTC −76.6% looks like a daily-price figure, month-ends give less) need a team decision; do not touch data/raw/ files

## 2026-10-19 19:02  Claude Code, Opus 5.5  (student: ?)
Changed: R/api.R (GET /api/meta, /api/results, /api/sweep, /api/assets, /api/honesty, / + static www/; 400 on bad btc/start/end/rebalance); run.R (install missing packages, pull or fall back, build DB, serve 127.0.0.1:8000); tests/testthat/test_api.R (T14)
Tests: 15 passed / 0 failed (51 expectations); live check: /api/results?btc=0.05 -> 200 JSON, btc=0.11 -> 400
Untested / next: www/ front end (step 4); offline run with network off; T13, T15, test_data.R; package versions not pinned (renv.lock / install.R)

## 2026-10-19 19:11  Claude Code, Opus 5.5  (student: ?)
Changed: www/index.html, www/style.css, www/app.js (fetch + display only); www/vendor/chart.umd.min.js (Chart.js v4.4.7 from jsdelivr, SHA-256 206B6E8B…5F5D0E) + chart.js.LICENSE.md
Tests: 15 passed / 0 failed (51 expectations); browser check via run.R: slider 0/5/10% updates headline, KPIs, growth, drawdown, sweep marker, metric table; paper window, buy-and-hold, tables, honesty panel render; no console errors; grep of www/*.js for Math. / reduce( / - 1) finds nothing
Untested / next: offline run with network off; T13, T15 (as a testthat test), test_data.R; KZT twist not built (team to confirm); do not edit www/vendor/

## 2026-10-19 19:25  Claude Code, Opus 5.5  (student: ?)
Changed: R/core.R (to_kzt_returns); R/data.R (complete_month_ends, month_ends_from_raw, fetch_nbk_usd, pull_nbk_usdkzt with fallback to nbk_USDKZT_kzt_lab_2026-09-30.csv, fx_daily/fx_monthly tables, load_fx); R/api.R (currency=USD|KZT, USD-only ratios blanked in KZT, fx block in /api/honesty); www/ (currency switch, "USD only" cells, fx facts); tests (T16, KZT API test); PRODUCT_CARD.md, DATA.md, DECISIONS.md (rows 8-13); data/raw/nbk_USDKZT_2026-10-19.csv + MANIFEST row
Tests: 17 passed / 0 failed (61 expectations); browser: KZT headline, growth of 1 tenge, "USD only" Sharpe/Sortino; NBK fallback checked in a temp folder
Untested / next: NBK has no rate for 2023-07-31, so the full window fails in KZT (DECISIONS row 11 needs a team decision); DECISIONS row 12 to accept/reject; offline run with network off; T13, T15, test_data.R

## 2026-10-19 19:33  Claude Code, Opus 5.5  (student: ?)
Changed: data/raw/nbk_USDKZT_manual_2023-07-31.csv (new, 445.68 from mybuh.kz, checked on the page) + MANIFEST row; R/data.R (read_manual_fx, manual rates fill only missing dates, newest_fx_file skips manual files); R/api.R + www/ (honesty "Hand-entered rate"); tests/testthat/test_api.R (KZT full window = 200); DECISIONS.md row 11, DATA.md
Tests: 17 passed / 0 failed (62 expectations); KZT full window Oct 2014 – Sep 2026 works in API and browser, no FX dates missing
Untested / next: DECISIONS row 12 still to accept/reject; with the offline fallback file 2026-09-30 has no rate; offline run with network off; T13, T15, test_data.R; existing raw files not changed

## 2026-10-19 19:40  Claude Code, Opus 5.5  (student: ?)
Changed: DECISIONS.md row 12 accepted; R/data.R (pull_raw and pull_nbk_usdkzt always try the network, keep today's file if online, else newest saved file; complete_month_ends drops tapply dim); tests/testthat/test_data.R (new: T13 on daily BTC, month-end rule, file choice, NBK + Yahoo offline fallback, DB vs raw, MANIFEST); test_api.R (T15)
Tests: 25 passed / 0 failed (99 expectations); offline simulated with a dead proxy: run.R served in 16 s with the Offline banner, USD/KZT from nbk_USDKZT_2026-10-19.csv (incl. 2026-09-30); checklist 2-8 pass, 1 partly (not on a clean laptop)
Untested / next: clean-laptop run; package versions not pinned (renv.lock / install.R); README, NOTE.pdf, AI_USE.md, CONTRIBUTIONS.md; spreadsheet check by a student (independent R recompute matched)

## 2026-10-19 19:51  Claude Code, Opus 5.5  (student: ?)
Changed: install.R (new: 6 pinned packages from CRAN snapshot 2026-10-16); run.R (sources install.R); README.md (rewritten); AI_USE.md (filled from HANDOFF); note/make_note.R, note/note_numbers.json, note/chart_sweep.png, note/screenshot.png, note/tests.md (new); local quantmod 0.4.28 -> 0.4.29
Tests: 25 tests / 99 expectations passed, 0 failed (README command); clean-laptop run (copy without qim.sqlite, empty R library): app up in 37 s, tests 99 passed
Untested / next: NOTE.pdf text (team writes it, max 3 pages); CONTRIBUTIONS.md; student names in HANDOFF and AI_USE; spreadsheet check by a student; GLD column of the per-asset table scrolls off screen at 1280 px

## 2026-10-19 20:34  Claude Code, Opus 5.5  (student: ?)
Changed: run.bat (new, CRLF), run.command (new, LF), run.R (port 8000 check: our app -> message + open browser; other program -> clear error), README.md (launch section); earlier this evening: www/index.html + style.css (per-asset table full width), note/screenshot.png retaken
Tests: 99 expectations passed, 0 failed; run.bat on Windows: fresh start 9 s, second start says "already running", no R -> install message, exit 1
Untested / next: run.command not run on a Mac and not executable yet (chmod +x needs a Mac or git); team names still to fill in

## 2026-12-04 04:40  Claude Code, Opus 5.5  (student: ?)
Changed: put project under Git (no code changed): .gitignore (+ ~$*); commit c7aef67 on main with all 54 files incl. data/raw/ 10-19 and 10-22 pulls, tag ga1; pushed main + ga1 to github.com/DD55-arch/qim-btc-sleeve; new branch ga2 pushed; repo-local author Daniyar Abdukarimov with GitHub noreply email
Tests: not run (no code changed)
Untested / next: GA2 work goes on branch ga2; main and tag ga1 stay as the GA1 record; run.command still not chmod +x

## 2026-12-04 05:30  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: trials.csv (header only); REUSE_CHANGES.md (GA1 core.R functions reused unchanged; Changes empty); www/rule_lab.html (layout-only placeholder, no JS, no numbers); www/index.html (link to Rule Lab). Data check from data/raw (scratch DB, no download): SPY/BOND/BTC/SHV common panel 2014-09-30 to 2026-09-30, 144 monthly returns (train 75, validation 24, test 45)
Tests: 104 expectations passed, 0 failed
Untested / next: rule logic (signal, position, strategy returns) not written, waits for the team's hand-calculated toy example; Rule Lab page not wired to the API; DECISIONS.md says ~70 train returns, data gives 75

## 2026-12-04 07:00  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/core.R (new, GA1 functions untouched: vol_forecast_sd, target_weight, rule_returns); tests/testthat/test_rule.R (new: toy hand values from "tests/hand calc/Hand calculation.xlsx", look-ahead canary, costs, drawdown -0.5, 0 <= w <= 1). Written test-first: 8 of 9 rule tests failed before the code (functions missing), drawdown test passed (GA1 max_drawdown)
Tests: 139 expectations passed, 0 failed (all files; test_rule.R 35)
Untested / next: vol_forecast_ewma not written (no hand value yet; mean and starting value to be decided by the team); rule not wired to real data, API or Rule Lab; months before the first signal are held at w0 = 0 (all SHV): whether they count in train results is a team decision; nothing committed

## 2026-12-04 08:00  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/core.R (new vol_forecast_ewma: lambda 0.90, mean 0, start = mean(r^2) of first full window, sigma_hat = sqrt(12 s2); other functions untouched); tests/testthat/test_rule.R (EWMA toy hand values from xlsx columns J-L, EWMA look-ahead canary); "tests/hand calc/Hand calculation.xlsx" updated by the team (committed as given). Test-first: 2 new tests failed before the code
Tests: 147 expectations passed, 0 failed
Untested / next: choice SD vs EWMA by validation RMSE (R7) not built; rule not wired to real data, API or Rule Lab

## 2026-12-04 09:00  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/core.R (new, existing functions untouched: sharpe_se_lo, var_hist, sharpe_diff_boot, break_even_cost; worst month uses GA1 worst_month); tests/testthat/test_evidence.R (new: hand values from sheet "Evidence checks", bootstrap and break-even property tests). Test-first: 8 tests failed before the code
Tests: 175 expectations passed, 0 failed
Untested / next: sharpe_se_lo divides by sd(r - rf) (hand sheet) while GA1 sharpe(), used by the bootstrap and break-even, divides by sd(r): same when rf is constant, differs slightly on real SHV; team to decide in DECISIONS.md. Updated xlsx (Evidence checks sheet) not committed: outside the scope fence

## 2026-12-04 09:30  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/core.R sharpe_se_lo now uses GA1 sharpe(), mean(r - rf)/sd(r) (team decision); tests/testthat/test_evidence.R (new test with a month-to-month rf: failed 3 before the change); DECISIONS.md (one line on the Sharpe definition)
Tests: 179 expectations passed, 0 failed; hand values unchanged (rf constant in the toy)
Untested / next: E3 is named in DECISIONS.md but has no function yet; rule not wired to real data, API or Rule Lab

## 2026-12-04 11:00  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: DECISIONS.md (A1-A4 lines); R/core.R (new: forecast_rmse, position_stats, expected_max_sharpe; tests first, 3 failed before); tests (test_rule.R g-h, test_evidence.R E7); R/evidence.R (new, Rscript R/evidence.R; prices read only to 2022-12-31; temp DB from newest raw files); evidence/*.csv + evidence.json; trials.csv (+24 rows, append-only, no duplicates on re-run)
Tests: 191 expectations passed, 0 failed. Evidence: SD-12 chosen (val RMSE 0.0819 vs EWMA 0.0826); rule below benchmark in train and validation, E2 intervals contain 0, break-even NA
Untested / next: TEST PERIOD NOT OPENED (team decision, date to DECISIONS.md). Team to confirm: E1/E4/E5/E7/E8 at cost 0.1%; E7 N counts cost variants; E7 noise bar vs Sharpe 0, not vs benchmark; window-24 neighbour is all cash Oct 2015-Sep 2016

## 2026-12-04 07:35  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: tag freeze-ga2 on 48620d1 (pushed) BEFORE any test data; then R/evidence_test.R (new: reads frozen settings from evidence/evidence.json, no change to core.R or parameters; "check" mode reproduced validation E1/E2 to 1e-16; refuses a second opening); test period opened ONCE 2026-12-04 07:28:18 UTC+5 (Jan 2023 - Sep 2026, 45 months); evidence/test_*.csv + evidence_test.json; trials.csv +3 rows sample = test; DECISIONS.md opening time
Tests: 191 expectations passed, 0 failed. R8 conditions (mechanical, cost 0.1%): 1a TRUE, 1b TRUE, 1 TRUE, 2 TRUE, at least one TRUE
Untested / next: verdict text is for the team (no AI); Rule Lab page still a placeholder; limits note: 24-month neighbour holds cash in its first year. Do NOT run R/evidence_test.R open again

## 2026-12-04 08:30  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/api.R (+ /api/rule_lab, reads evidence files only); www/rule_lab.html + rule_lab.js (formatting only); R/evidence_series.R + evidence/wealth_series.csv (growth of $1 for the chart: re-reads the test months once more for DISPLAY ONLY with the frozen settings; checked equal to frozen E1/E3 CAGRs to 1e-10; no result changed); tests/testthat/test_rule_lab.R (endpoint = evidence files, series = frozen CAGRs; written first: 8 failed); RESULT_CARD.md (placeholder skeleton: assignment template not in the repo); AI_USE.md, REUSE_CHANGES.md, CONTRIBUTIONS.md (GA2 drafts)
Tests: 375 expectations passed, 0 failed. Browser: tables, 0.5% toggle, chart, trial counter (27), verdict placeholder; no console errors
Untested / next: team writes RESULT_CARD.md (replace headings with the assignment template, keep "## Verdict"), fills AI_USE dates/names and CONTRIBUTIONS; index.html link still says "work in progress"

## 2026-12-04 09:15  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: RESULT_CARD.md (team text, word for word); DECISIONS.md (second reading of test months for the chart); AI_USE.md ("[team: date]" -> "3-4 Dec 2026"); www/index.html (link text "Rule Lab (GA2)")
Tests: 375 expectations passed, 0 failed (README command). Rscript run.R checked OFFLINE (dead proxy, so no new raw files): app up from saved 22 Oct data with the Offline message; /, /rule_lab.html, /api/rule_lab, /api/meta all 200; verdict shown on the page; data/raw unchanged
Untested / next: run.R online would add new dated raw files (append-only) that then become the newest files; CONTRIBUTIONS.md GA2 lines to be filled and signed by the team

## 2026-12-04 09:45  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: tests/testthat/test_rule.R (new canary i: a crash in month k must not change the position or turnover in month k). Checked in a scratch copy with the one-month shift broken (h_t = w_t): new canary fails 2 of 3 checks, the two older canaries pass, toy and cost tests fail. No change to R/core.R
Tests: 378 expectations passed, 0 failed on the real code
Untested / next: nothing open from this request

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new R/diagnostics_fns.R, R/diagnostics.R, R/forward_ledger.R, tests/testthat/test_diagnostics.R; new evidence/diagnostics.csv, rolling_corr.csv, rolling_vol.csv; new forward_ledger.csv; DECISIONS.md (post-freeze note). No change to R/core.R, parameters, trials.csv or data/raw
Tests: 425 expectations passed, 0 failed, 0 skipped (60 tests, all 7 test files)
Untested / next: forward_ledger.csv needs a new line after each new data pull (Rscript R/forward_ledger.R); freeze-w13 tag does not exist (freeze tag is freeze-ga2)

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new R/fresh_fns.R, R/run_fresh.R, tests/testthat/test_fresh.R, DATA_CONTRACT.md, data/rehearsal/ (GLD rehearsal CSV + builder), evidence/fresh/ (GLD rehearsal output); DECISIONS.md. No change to R/core.R, parameters, trials.csv or data/raw
Tests: 477 expectations passed, 0 failed, 0 skipped (69 tests, all 8 test files)
Untested / next: a real unseen file from the examiner; non-ISO date formats stop the run by design

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: R/api.R (/api/rule_lab gains "final": diagnostics, rolling_corr, rolling_vol, ledger, fresh_e1 read as files); www/rule_lab.html, www/rule_lab.js (Diagnostics table with train/full toggle, rolling correlation and volatility charts, forward ledger, fresh series; formatting only); tests/testthat/test_rule_lab.R (page numbers = files); AI_USE.md (Final section). No change to R/core.R, parameters, evidence files or trials.csv
Tests: 532 expectations passed, 0 failed, 0 skipped (71 tests, all 8 test files). Browser: Rule Lab loads with no console errors; train/full toggle switches the 36 diagnostics rows
Untested / next: nothing open from this request

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new R/build_static.R, static_src/ (static_api.js, about.html, about.js), docs/ (built site, 101 JSON answers), tests/testthat/test_static.R; R/api.R (optional QIM_DB, one line); README.md (public link, rebuild); DECISIONS.md. No change to R/core.R, parameters, evidence, trials.csv or data/raw
Tests: 1008 expectations passed, 0 failed, 0 skipped (77 tests, all 9 test files). Browser (docs/ served from a sub-folder like GitHub Pages): slider 0/5/10%, KZT, buy-and-hold, paper window, Rule Lab, About; no console errors
Untested / next: turn on GitHub Pages (Settings > Pages > branch ga2, folder /docs); rebuild docs/ after any change

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new www/i18n.js, www/i18n.json, tests/testthat/test_i18n.R, tests/browser/i18n_numbers.js; www/index.html, www/rule_lab.html, www/app.js, www/rule_lab.js, www/style.css (switch, text through i18n); static_src/ (about page, static layer); R/build_static.R (banner, copies i18n files); docs/ rebuilt; README.md, DECISIONS.md. No change to R/core.R, R/api.R, parameters or evidence
Tests: 2288 expectations passed, 0 failed, 0 skipped (85 tests, all 10 test files; browser test ran). Local app checked in the browser: RU/EN on both pages, same numbers, no console errors
Untested / next: team to read the Russian text once; update ru_summary in i18n.json if the verdict or R1 text changes

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new www/nav.js, www/final.html, www/final.js, tests/testthat/helper_md.R; www/about.* (moved from static_src/, reads /api/about); www/index.html, rule_lab.html, rule_lab.js (Final sections moved out), app.js (JB rows hidden, chart colours), style.css (gold theme), i18n.js, i18n.json; R/api.R (/api/about, md_section, fresh_wealth via growth_index); R/build_static.R; docs/ rebuilt (102 answers); tests test_rule_lab, test_static, test_i18n, browser test (structure only); README, DECISIONS, AI_USE. No change to R/core.R, parameters, evidence or data
Tests: 2416 expectations passed, 0 failed, 0 skipped (88 tests, all 10 test files; browser test 79 checks incl. phone width). Local app checked: 4 pages, no console errors
Untested / next: team to read the new explanation lines and the Russian text once; rebuild docs/ after any change (Rscript R/build_static.R)

## 2026-12-11  Claude Code, Opus 5.5  (student: Daniyar Abdukarimov)
Changed: new R/calculator_fns.R, www/calculator.html, www/calculator.js, tests/testthat/test_calculator_fns.R, test_calculator.R; R/api.R (/api/calculator); R/build_static.R (250 calculator answers, 352 in all); www/nav.js (Calculator tab), style.css, i18n.json; structure tests (test_rule_lab, test_static, test_i18n, browser test); docs/ rebuilt; README, DECISIONS, AI_USE. No change to R/core.R, parameters, evidence or data
Tests: 5689 expectations passed, 0 failed, 0 skipped (97 tests, all 12 test files; browser test 104 checks). Local app: Calculator, Portfolio, About load with no console errors
Untested / next: team to accept or reject the calculator choices in DECISIONS.md (rule locked at 5% BTC, common windows, money definitions)
