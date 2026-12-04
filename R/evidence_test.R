# R/evidence_test.R: opens the GA2 TEST period (Jan 2023 - Sep 2026) ONCE, frozen configuration.
#   Rscript R/evidence_test.R check   -> dry check on VALIDATION only (no test data): must reproduce
#                                        evidence/E1 and E2 validation rows; writes nothing.
#   Rscript R/evidence_test.R open    -> opens the test period once; writes evidence/test_*.csv,
#                                        evidence/evidence_test.json and appends sample = test rows to trials.csv.
# The settings are NOT typed here: they are read from evidence/evidence.json, written before tag freeze-ga2.
# All formulas are in R/core.R (unchanged since freeze-ga2). R8 is applied mechanically; no verdict text.

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(jsonlite)
})
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))

mode <- commandArgs(trailingOnly = TRUE)[1]
if (is.na(mode) || !mode %in% c("check", "open")) stop("Usage: Rscript R/evidence_test.R check|open", call. = FALSE)

# ---- frozen settings from evidence/evidence.json ---------------------------------------------
frozen <- fromJSON(file.path("evidence", "evidence.json"), simplifyVector = TRUE)$meta
stopifnot(frozen$chosen_forecast == "SD", frozen$main_window == 12, frozen$target == 0.10,
          frozen$cap == 1, frozen$w0 == 0, frozen$realistic_cost == 0.001,
          grepl("^57% SPY / 38% BOND / 5% BTC", frozen$portfolio))
RULE_VERSION <- frozen$rule_version
METHOD <- frozen$chosen_forecast; WINDOW <- frozen$main_window
TARGET <- frozen$target; CAP <- frozen$cap; W0 <- frozen$w0
REAL_COST <- frozen$realistic_cost; BOOT <- frozen$bootstrap
W_BTC <- 0.05
COSTS <- c(0, 0.001, 0.005)                              # RULE_CARD.md R7
SWITCH_PP <- c(0.02, 0.05, 0.10)

if (mode == "check") {
  LAST_PRICE <- "2022-12-31"; WIN <- c("2021-01-01", "2022-12-31")      # validation: no test data
} else {
  trials_now <- read.csv("trials.csv", stringsAsFactors = FALSE)
  if (any(trials_now$sample == "test") || file.exists(file.path("evidence", "evidence_test.json"))) {
    stop("The test period has already been opened once. Not running again.", call. = FALSE)
  }
  LAST_PRICE <- "2026-09-30"; WIN <- c("2023-01-01", "2026-09-30")
}
opened_at <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")

# ---- data: newest raw files -> temporary database -> panel -----------------------------------
tmp_db <- tempfile(fileext = ".sqlite")
invisible(build_db(db = tmp_db))
meta  <- read_meta(tmp_db)
panel <- load_panel(tmp_db, end = LAST_PRICE)$panel
unlink(tmp_db)
dates_p <- as.Date(panel$date)
R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND),
                BTC = simple_returns(panel$BTC), SHV = simple_returns(panel$SHV))
dates <- dates_p[-1]
port  <- portfolio_returns(R[, c("SPY", "BOND", "BTC")], weights_60_40(W_BTC), "monthly")
rf    <- R$SHV

idx_of <- function(start, end) which(dates >= as.Date(start) & dates <= as.Date(end))
fmt_d  <- function(i) format(dates[range(i)], "%Y-%m")

# The rule runs on the whole history without a restart: the first test position is the signal at Dec 2022.
run_rule <- function(cost) {
  w <- target_weight(vol_forecast_sd(port, WINDOW), TARGET, CAP)
  rule_returns(port, rf, w, cost = cost, w0 = W0)
}
gross <- run_rule(0); net <- run_rule(REAL_COST)

i <- idx_of(WIN[1], WIN[2])
sample_name <- if (mode == "check") "validation" else "test"
if (mode == "open") stopifnot(length(i) == 45, fmt_d(i) == c("2023-01", "2026-09"))

perf <- function(r) {
  s <- sharpe_se_lo(r[i], rf[i])
  list(n = length(i), window_start = fmt_d(i)[1], window_end = fmt_d(i)[2], cagr = cagr(r[i]), vol = vol_annual(r[i]),
       sharpe = s$sharpe_annual, sharpe_se = s$se_annual, mdd = max_drawdown(r[i])$max_drawdown)
}
ps <- position_stats(net$position[i], net$turnover[i], SWITCH_PP)
bs <- position_stats(rep(1, length(i)), rep(0, length(i)), SWITCH_PP)
row <- function(name, r, p) data.frame(sample = sample_name, series = name, perf(r),
                                       avg_position = p$avg_position, turnover_per_year = p$turnover_per_year,
                                       t(p$switches), check.names = FALSE)
E1 <- rbind(row(sprintf("Rule %s-%d gross", METHOD, WINDOW), gross$gross, ps),
            row(sprintf("Rule %s-%d net 0.1%%", METHOD, WINDOW), net$net, ps),
            row("Benchmark 57/38/5", port, bs))

E2 <- do.call(rbind, lapply(c(0, REAL_COST), function(cst) {
  rr <- run_rule(cst)
  b  <- sharpe_diff_boot(rr$net[i], port[i], rf[i], block = BOOT$block, B = BOOT$B, seed = BOOT$seed)
  data.frame(sample = sample_name, cost = cst, window_start = fmt_d(i)[1], window_end = fmt_d(i)[2], n = length(i),
             sharpe_rule = sharpe(rr$net[i], rf[i], TRUE), sharpe_bench = sharpe(port[i], rf[i], TRUE),
             diff = b$diff, lower_2.5 = b$lower, upper_97.5 = b$upper, block = b$block, B = b$B, seed = b$seed)
}))

if (mode == "check") {
  old1 <- read.csv(file.path("evidence", "E1_performance.csv"), check.names = FALSE)
  old1 <- old1[old1$sample == "validation", ]
  old2 <- read.csv(file.path("evidence", "E2_sharpe_diff_bootstrap.csv"))
  old2 <- old2[old2$sample == "validation", ]
  num1 <- names(E1)[sapply(E1, is.numeric)]; num2 <- names(E2)[sapply(E2, is.numeric)]
  d1 <- max(abs(as.matrix(E1[, num1]) - as.matrix(old1[, num1])))
  d2 <- max(abs(as.matrix(E2[, num2]) - as.matrix(old2[, num2])))
  cat(sprintf("CHECK on validation (no test data loaded; last price %s): max |difference| E1 = %.3g, E2 = %.3g\n",
              format(max(dates_p)), d1, d2))
  if (d1 > 1e-10 || d2 > 1e-10) stop("Check failed: does not reproduce the frozen validation evidence.", call. = FALSE)
  cat("CHECK passed. Nothing written.\n")
  quit(save = "no")
}

# ---- TEST period: E3, E8, E4 (full), R8, trials -------------------------------------------------
be <- break_even_cost(gross$gross[i], gross$turnover[i], port[i], rf[i])
E3 <- do.call(rbind, lapply(COSTS, function(cst) {
  rr <- run_rule(cst)
  data.frame(sample = "test", cost = cst, window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
             sharpe_rule = sharpe(rr$net[i], rf[i], TRUE), sharpe_bench = sharpe(port[i], rf[i], TRUE),
             sharpe_diff = sharpe(rr$net[i], rf[i], TRUE) - sharpe(port[i], rf[i], TRUE),
             cagr_rule = cagr(rr$net[i]), cagr_bench = cagr(port[i]),
             mdd_rule = max_drawdown(rr$net[i])$max_drawdown, mdd_bench = max_drawdown(port[i])$max_drawdown,
             cost_per_year = sum(rr$cost[i]) * 12 / length(i), break_even_c = be)
}))

wm_r <- worst_month(net$net[i], dates[i]); wm_b <- worst_month(port[i], dates[i])
E8 <- data.frame(sample = "test", series = c(sprintf("Rule %s-%d net 0.1%%", METHOD, WINDOW), "Benchmark 57/38/5"),
                 window_start = fmt_d(i)[1], window_end = fmt_d(i)[2], n = length(i),
                 worst_month = c(wm_r$worst_month, wm_b$worst_month),
                 worst_month_date = format(as.Date(c(wm_r$date, wm_b$date)), "%Y-%m"),
                 var_5pct = c(var_hist(net$net[i], 0.05), var_hist(port[i], 0.05)))

E4 <- do.call(rbind, lapply(c("2015-10-01", "2018-01-01", "2020-01-01"), function(st) {
  j <- idx_of(st, LAST_PRICE)
  data.frame(start = format(as.Date(st), "%Y-%m"), end = fmt_d(j)[2], n = length(j), includes_test = TRUE,
             sharpe_rule_gross = sharpe(gross$gross[j], rf[j], TRUE), sharpe_rule_net = sharpe(net$net[j], rf[j], TRUE),
             sharpe_bench = sharpe(port[j], rf[j], TRUE),
             diff_net = sharpe(net$net[j], rf[j], TRUE) - sharpe(port[j], rf[j], TRUE),
             cagr_rule_net = cagr(net$net[j]), cagr_bench = cagr(port[j]),
             mdd_rule_net = max_drawdown(net$net[j])$max_drawdown, mdd_bench = max_drawdown(port[j])$max_drawdown)
}))

# R8 (RULE_CARD.md), applied mechanically at the main cost 0.1%. Conditions only; the team writes the verdict.
e2m <- E2[E2$cost == REAL_COST, ]
mdd_r <- max_drawdown(net$net[i])$max_drawdown; mdd_b <- max_drawdown(port[i])$max_drawdown
c1a <- e2m$lower_2.5 <= 0 && e2m$upper_97.5 >= 0
c1b <- (mdd_r - mdd_b) < 0.02
c2  <- sharpe(net$net[i], rf[i], TRUE) < sharpe(port[i], rf[i], TRUE)
R8 <- data.frame(
  condition = c("1a: interval for the Sharpe difference (rule - benchmark, cost 0.1%) contains 0",
                "1b: rule max drawdown is less than 2 pp better than the benchmark's",
                "1: 1a AND 1b",
                "2: with cost 0.1%, rule Sharpe is lower than benchmark Sharpe",
                "At least one of 1 and 2 is true"),
  value = c(sprintf("[%.4f, %.4f]", e2m$lower_2.5, e2m$upper_97.5),
            sprintf("rule %.4f vs bench %.4f: %.2f pp better", mdd_r, mdd_b, (mdd_r - mdd_b) * 100),
            "", sprintf("rule %.4f vs bench %.4f", sharpe(net$net[i], rf[i], TRUE), sharpe(port[i], rf[i], TRUE)), ""),
  true = c(c1a, c1b, c1a && c1b, c2, (c1a && c1b) || c2))

trials_add <- do.call(rbind, lapply(COSTS, function(cst) {
  rr <- run_rule(cst)
  data.frame(date = format(Sys.Date()), config_id = sprintf("%s-w%d-c%.4f", METHOD, WINDOW, cst), rule_version = RULE_VERSION,
             param = sprintf("method=%s;window=%d;target=%.2f;cap=%g;w0=%g;cost=%g;btc=%.2f", METHOD, WINDOW, TARGET, CAP, W0, cst, W_BTC),
             window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
             sharpe = sharpe(rr$net[i], rf[i], TRUE), cagr = cagr(rr$net[i]), mdd = max_drawdown(rr$net[i])$max_drawdown,
             sample = "test", comment = sprintf("test period opened once %s, after tag freeze-ga2", opened_at))
}))
write.table(trials_add, "trials.csv", sep = ",", row.names = FALSE, col.names = FALSE, append = TRUE, qmethod = "double")

tables <- list(test_E1_performance = E1, test_E2_sharpe_diff_bootstrap = E2, test_E3_costs = E3,
               test_E4_start_dates_full = E4, test_E8_tail_risk = E8, test_R8_conditions = R8)
for (nm in names(tables)) write.csv(tables[[nm]], file.path("evidence", paste0(nm, ".csv")), row.names = FALSE)
write_json(c(list(meta = list(opened_at = opened_at, after_tag = "freeze-ga2", test_window = fmt_d(i), n = length(i),
                              last_price_date = format(max(dates_p)), raw_files = meta[grep("^raw_file_", names(meta))],
                              frozen_settings_from = "evidence/evidence.json", main_cost = REAL_COST,
                              note = "Historical simulation, not a forecast, not investment advice.")), tables),
           file.path("evidence", "evidence_test.json"), auto_unbox = TRUE, pretty = TRUE, digits = NA, dataframe = "rows")
cat(sprintf("TEST period opened once at %s: %s to %s, %d months.\n", opened_at, fmt_d(i)[1], fmt_d(i)[2], length(i)))
