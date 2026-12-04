\# Contributions



Abdukarimov Daniyar: chose the topic and paper, ran Claude Code to build the app (data, core, tests, screen), wrote DECISIONS.md, edited NOTE, submitted.

Askhat Bekarys: recomputed the headline number in Excel (note/recompute.xlsx), read lectures and explained some lecture stuff.

Mustafayev Timur: also helped to choose the topic, , wrote report.



Signed: Abdukarimov Daniyar, Askhat Bekarys, Mustafayev Timur. 19 Oct 2026.


## GA2 — The Rule Desk

**Daniyar Abdukarimov**
Built: decisions 1–11 and the Rule Card (R3–R5 written myself); the toy hand calculation and the evidence-check sheet in Excel; the verdict and limits in RESULT_CARD.md; Git/GitHub setup; directed Claude Code.
Checked: that the code reproduces our hand values (toy, EWMA, Sharpe SE, VaR); the evidence tables for look-ahead with Claude's review; the written report.
Can explain without a computer: R3–R5, why the target is 10% and cash is SHV, how w is computed, the toy calculation, and the verdict.

**Bekarys Askhat**
Built: the written report together with Timur Mustafayev: results for train / validation / test, the strengths and limitations table, and the conclusion that the rule lowers risk (volatility 8.7% vs 10.0%, drawdown −4.4% vs −5.7%) but does not improve Sharpe.
Checked: that every number in the report matches the evidence tables and the Rule Lab page; that the wording of the verdict follows the pre-written R8.
Can explain without a computer: why we reject the rule by R8; what the 5% VaR and the drawdown comparison show; why the test sample (45 months) limits our conclusions; who the rule could still be useful for.

**Timur Mustafayev**
Built: the written report together with Bekarys Askhat.
Checked / reviewed: the robustness checks (windows 6/12/24, three start dates) and the cost sensitivity (0% / 0.1% / 0.5%); the paired block bootstrap and Sharpe SE for the Sharpe difference; the 27-trial log (trials.csv); that net equals gross when c = 0; that the numbers on the Rule Lab page match the evidence tables; that breaking the one-month shift in rule_returns makes the canary and toy tests fail.
Can explain without a computer: the timing chain and why look-ahead makes results look better; how the bootstrap interval [−0.180; 0.060] is built and why zero inside means "cannot tell"; where the 0.1% cost comes from; what the 27 trials are and why the E7 check matters.

Signed: Daniyar Abdukarimov, Bekarys Askhat, Timur Mustafayev
