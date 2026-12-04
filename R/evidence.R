# R/evidence.R: GA2 evidence for the volatility-targeting rule (RULE_CARD.md), TRAIN and VALIDATION only.
# Run from the project folder with one command:   Rscript R/evidence.R
# Writes evidence/E1..E8 CSV files, evidence/forecast_choice.csv and evidence/evidence.json,
# and appends new configurations to trials.csv (existing lines are never changed or deleted).
#
# The TEST period (Jan 2023 onward) is never loaded: prices are read only up to 2022-12-31.
# All formulas live in R/core.R (tested in tests/testthat); this file only wires data to them.

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(jsonlite)
})
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))

# ---- settings (RULE_CARD.md R2, R7; DECISIONS.md) --------------------------------------
RULE_VERSION <- "ga2-v1"
W_BTC        <- 0.05                      # 57 / 38 / 5
TARGET       <- 0.10
CAP          <- 1
W0           <- 0                         # position before the first signal
MAIN_WINDOW  <- 12
LAMBDA       <- 0.90
NEIGHBOURS   <- c(6, 12, 24)
COSTS        <- c(0, 0.001, 0.005)
REAL_COST    <- 0.001                     # realistic cost (DECISIONS.md, Schwab)
SWITCH_PP    <- c(0.02, 0.05, 0.10)
BOOT         <- list(block = 6, B = 2000, seed = 20261204)
LAST_PRICE   <- "2022-12-31"              # nothing after this date is read
TEST_START   <- as.Date("2023-01-01")
SAMPLES <- list(
  train      = c(start = "2015-10-01", end = "2020-12-31"),   # first 12 months are warm-up
  validation = c(start = "2021-01-01", end = "2022-12-31")
)
E4_STARTS <- c("2015-10-01", "2018-01-01", "2020-01-01")       # each to 2022-12-31

out_dir <- "evidence"
dir.create(out_dir, showWarnings = FALSE)

# ---- data: newest raw files -> temporary database -> panel up to 2022-12-31 ------------
# build_db() is the GA1 pipeline (no download). The temporary database is deleted at the end.
tmp_db <- tempfile(fileext = ".sqlite")
invisible(build_db(db = tmp_db))
meta  <- read_meta(tmp_db)
panel <- load_panel(tmp_db, end = LAST_PRICE)$panel
unlink(tmp_db)

dates_p <- as.Date(panel$date)
if (max(dates_p) >= TEST_START) stop("Test-period prices were loaded: stop.", call. = FALSE)

R <- data.frame(SPY  = simple_returns(panel$SPY),
                BOND = simple_returns(panel$BOND),
                BTC  = simple_returns(panel$BTC),
                SHV  = simple_returns(panel$SHV))
dates <- dates_p[-1]                                  # date of each monthly return
port  <- portfolio_returns(R[, c("SPY", "BOND", "BTC")], weights_60_40(W_BTC), "monthly")
rf    <- R$SHV

idx_of <- function(start, end) which(dates >= as.Date(start) & dates <= as.Date(end))
fmt_d  <- function(i) format(dates[range(i)], "%Y-%m")

# ---- the rule -----------------------------------------------------------------------------
run_rule <- function(method, window, cost) {
  sigma <- if (method == "SD") vol_forecast_sd(port, window) else vol_forecast_ewma(port, LAMBDA, window)
  w     <- target_weight(sigma, TARGET, CAP)
  list(sigma = sigma, w = w, rr = rule_returns(port, rf, w, cost = cost, w0 = W0))
}

perf <- function(r, i) {
  s <- sharpe_se_lo(r[i], rf[i])
  list(n = length(i), window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
       cagr = cagr(r[i]), vol = vol_annual(r[i]),
       sharpe = s$sharpe_annual, sharpe_se = s$se_annual,
       mdd = max_drawdown(r[i])$max_drawdown)
}

# ---- R7: forecast choice on validation (RMSE), SD-12 vs EWMA-0.90 ------------------------
iv <- idx_of(SAMPLES$validation["start"], SAMPLES$validation["end"])
sig_sd   <- vol_forecast_sd(port, MAIN_WINDOW)
sig_ewma <- vol_forecast_ewma(port, LAMBDA, MAIN_WINDOW)
fc <- data.frame(method   = c("SD", "EWMA"),
                 param    = c(sprintf("window=%d", MAIN_WINDOW), sprintf("lambda=%.2f;start window=%d", LAMBDA, MAIN_WINDOW)),
                 months_judged = length(iv),
                 window_start = fmt_d(iv)[1], window_end = fmt_d(iv)[2],
                 rmse     = c(forecast_rmse(sig_sd, port, iv), forecast_rmse(sig_ewma, port, iv)))
METHOD <- fc$method[which.min(fc$rmse)]
fc$chosen <- fc$method == METHOD

# ---- E1-E8 per sample --------------------------------------------------------------------
main_gross <- run_rule(METHOD, MAIN_WINDOW, 0)$rr
main_net   <- run_rule(METHOD, MAIN_WINDOW, REAL_COST)$rr
bench_stats <- position_stats(rep(1, length(port)), rep(0, length(port)), SWITCH_PP)

E1 <- E2 <- E3 <- E5 <- E8 <- list()
for (s in names(SAMPLES)) {
  i <- idx_of(SAMPLES[[s]]["start"], SAMPLES[[s]]["end"])
  ps <- position_stats(main_net$position[i], main_net$turnover[i], SWITCH_PP)
  row <- function(name, r, p) data.frame(sample = s, series = name, perf(r, i),
                                         avg_position = p$avg_position, turnover_per_year = p$turnover_per_year,
                                         t(p$switches), check.names = FALSE)
  E1[[s]] <- rbind(row(sprintf("Rule %s-%d gross", METHOD, MAIN_WINDOW), main_gross$gross, ps),
                   row(sprintf("Rule %s-%d net 0.1%%", METHOD, MAIN_WINDOW), main_net$net, ps),
                   row("Benchmark 57/38/5", port, bench_stats))

  E2[[s]] <- do.call(rbind, lapply(c(0, REAL_COST), function(cst) {
    rr <- run_rule(METHOD, MAIN_WINDOW, cst)$rr
    b  <- sharpe_diff_boot(rr$net[i], port[i], rf[i], block = BOOT$block, B = BOOT$B, seed = BOOT$seed)
    data.frame(sample = s, cost = cst, window_start = fmt_d(i)[1], window_end = fmt_d(i)[2], n = length(i),
               sharpe_rule = sharpe(rr$net[i], rf[i], TRUE), sharpe_bench = sharpe(port[i], rf[i], TRUE),
               diff = b$diff, lower_2.5 = b$lower, upper_97.5 = b$upper,
               block = b$block, B = b$B, seed = b$seed)
  }))

  be <- break_even_cost(main_gross$gross[i], main_gross$turnover[i], port[i], rf[i])
  E3[[s]] <- do.call(rbind, lapply(COSTS, function(cst) {
    rr <- run_rule(METHOD, MAIN_WINDOW, cst)$rr
    data.frame(sample = s, cost = cst, window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
               sharpe_rule = sharpe(rr$net[i], rf[i], TRUE), sharpe_bench = sharpe(port[i], rf[i], TRUE),
               sharpe_diff = sharpe(rr$net[i], rf[i], TRUE) - sharpe(port[i], rf[i], TRUE),
               cagr_rule = cagr(rr$net[i]), cagr_bench = cagr(port[i]),
               mdd_rule = max_drawdown(rr$net[i])$max_drawdown, mdd_bench = max_drawdown(port[i])$max_drawdown,
               cost_per_year = sum(rr$cost[i]) * 12 / length(i), break_even_c = be)
  }))

  E5[[s]] <- do.call(rbind, lapply(NEIGHBOURS, function(win) {
    rr <- run_rule(METHOD, win, REAL_COST)$rr
    first_pos <- dates[which(rr$position > 0)[1]]
    data.frame(sample = s, method = METHOD, window = win, cost = REAL_COST,
               window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
               first_month_invested = format(first_pos, "%Y-%m"),
               sharpe_rule = sharpe(rr$net[i], rf[i], TRUE), sharpe_bench = sharpe(port[i], rf[i], TRUE),
               sharpe_diff = sharpe(rr$net[i], rf[i], TRUE) - sharpe(port[i], rf[i], TRUE),
               cagr_rule = cagr(rr$net[i]), mdd_rule = max_drawdown(rr$net[i])$max_drawdown,
               avg_position = mean(rr$position[i]))
  }))

  wm_rule  <- worst_month(main_net$net[i], dates[i])
  wm_bench <- worst_month(port[i], dates[i])
  E8[[s]] <- data.frame(sample = s, series = c(sprintf("Rule %s-%d net 0.1%%", METHOD, MAIN_WINDOW), "Benchmark 57/38/5"),
                        window_start = fmt_d(i)[1], window_end = fmt_d(i)[2], n = length(i),
                        worst_month = c(wm_rule$worst_month, wm_bench$worst_month),
                        worst_month_date = format(as.Date(c(wm_rule$date, wm_bench$date)), "%Y-%m"),
                        var_5pct = c(var_hist(main_net$net[i], 0.05), var_hist(port[i], 0.05)))
}

# E4: start dates, each to the end of validation (2022-12), realistic cost and gross.
E4 <- do.call(rbind, lapply(E4_STARTS, function(st) {
  i <- idx_of(st, LAST_PRICE)
  data.frame(start = format(as.Date(st), "%Y-%m"), end = fmt_d(i)[2], n = length(i),
             sharpe_rule_gross = sharpe(main_gross$gross[i], rf[i], TRUE),
             sharpe_rule_net = sharpe(main_net$net[i], rf[i], TRUE),
             sharpe_bench = sharpe(port[i], rf[i], TRUE),
             diff_net = sharpe(main_net$net[i], rf[i], TRUE) - sharpe(port[i], rf[i], TRUE),
             cagr_rule_net = cagr(main_net$net[i]), cagr_bench = cagr(port[i]),
             mdd_rule_net = max_drawdown(main_net$net[i])$max_drawdown,
             mdd_bench = max_drawdown(port[i])$max_drawdown)
}))

# ---- trials.csv: every configuration evaluated, appended once ----------------------------
configs <- unique(rbind(data.frame(method = c("SD", "EWMA"), window = MAIN_WINDOW),
                        data.frame(method = METHOD, window = NEIGHBOURS)))
new_trials <- do.call(rbind, lapply(seq_len(nrow(configs)), function(k) {
  m <- configs$method[k]; win <- configs$window[k]
  do.call(rbind, lapply(COSTS, function(cst) {
    rr <- run_rule(m, win, cst)$rr
    do.call(rbind, lapply(names(SAMPLES), function(s) {
      i <- idx_of(SAMPLES[[s]]["start"], SAMPLES[[s]]["end"])
      note <- if (s == "validation" && win == MAIN_WINDOW) {
        sprintf("R7 forecast RMSE on validation = %.6f%s", fc$rmse[fc$method == m], if (m == METHOD) " (chosen)" else "")
      } else ""
      data.frame(date = format(Sys.Date()), config_id = sprintf("%s-w%d-c%.4f", m, win, cst),
                 rule_version = RULE_VERSION,
                 param = sprintf("method=%s;window=%d;%starget=%.2f;cap=%g;w0=%g;cost=%g;btc=%.2f",
                                 m, win, if (m == "EWMA") sprintf("lambda=%.2f;", LAMBDA) else "",
                                 TARGET, CAP, W0, cst, W_BTC),
                 window_start = fmt_d(i)[1], window_end = fmt_d(i)[2],
                 sharpe = sharpe(rr$net[i], rf[i], TRUE), cagr = cagr(rr$net[i]),
                 mdd = max_drawdown(rr$net[i])$max_drawdown, sample = s, comment = note)
    }))
  }))
}))

trials_path <- "trials.csv"
old <- read.csv(trials_path, stringsAsFactors = FALSE, colClasses = "character")
key <- function(d) paste(d$config_id, d$rule_version, d$sample, d$window_start, d$window_end)
add <- new_trials[!key(new_trials) %in% key(old), , drop = FALSE]
if (nrow(add) > 0) {
  write.table(add, trials_path, sep = ",", row.names = FALSE, col.names = FALSE, append = TRUE, qmethod = "double")
}
trials <- read.csv(trials_path, stringsAsFactors = FALSE)

# E7: all trials so far, per sample; expected best Sharpe of N noise rules with the main rule's Lo SE.
E7 <- do.call(rbind, lapply(names(SAMPLES), function(s) {
  i  <- idx_of(SAMPLES[[s]]["start"], SAMPLES[[s]]["end"])
  tt <- trials[trials$sample == s, ]
  se <- sharpe_se_lo(main_net$net[i], rf[i])$se_annual
  data.frame(sample = s, trials_N = nrow(tt),
             best_sharpe = max(tt$sharpe), best_config = tt$config_id[which.max(tt$sharpe)],
             median_sharpe = median(tt$sharpe),
             se_used = se, expected_best_noise_sharpe = expected_max_sharpe(nrow(tt), se))
}))

# ---- write ---------------------------------------------------------------------------------
tables <- list(E1_performance = do.call(rbind, E1), E2_sharpe_diff_bootstrap = do.call(rbind, E2),
               E3_costs = do.call(rbind, E3), E4_start_dates = E4, E5_neighbours = do.call(rbind, E5),
               E7_multiple_testing = E7, E8_tail_risk = do.call(rbind, E8))
for (nm in names(tables)) {
  rownames(tables[[nm]]) <- NULL
  write.csv(tables[[nm]], file.path(out_dir, paste0(nm, ".csv")), row.names = FALSE)
}
write.csv(fc, file.path(out_dir, "forecast_choice.csv"), row.names = FALSE)

run_meta <- list(
  run_at = format(Sys.time(), "%Y-%m-%d %H:%M:%S"), rule_version = RULE_VERSION,
  samples = SAMPLES, test_period = "Jan 2023 onward: NOT loaded, NOT computed",
  last_price_date_loaded = format(max(dates_p)), returns_loaded = length(dates),
  first_return = format(dates[1], "%Y-%m"), last_return = format(dates[length(dates)], "%Y-%m"),
  raw_files = meta[grep("^raw_file_", names(meta))],
  portfolio = "57% SPY / 38% BOND / 5% BTC, monthly rebalanced", cash = "SHV",
  target = TARGET, cap = CAP, w0 = W0, main_window = MAIN_WINDOW, lambda = LAMBDA,
  chosen_forecast = METHOD, realistic_cost = REAL_COST, bootstrap = BOOT,
  sharpe = "mean(r - rf) / sd(r), annualised x sqrt(12) (GA1, Mukherji 2022)",
  trials_added_this_run = nrow(add),
  note = "Historical simulation, not a forecast, not investment advice."
)
write_json(c(list(meta = run_meta, forecast_choice = fc), tables),
           file.path(out_dir, "evidence.json"), auto_unbox = TRUE, pretty = TRUE, digits = NA, dataframe = "rows")

cat(sprintf("Evidence written to %s/ (train + validation only; last price %s). Forecast chosen: %s. Trials added: %d.\n",
            out_dir, format(max(dates_p)), METHOD, nrow(add)))
