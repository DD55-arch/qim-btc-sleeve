# Tests for the fresh-series pipeline (R/fresh_fns.R, R/run_fresh.R; DATA_CONTRACT.md).
# Every CSV below is SYNTHETIC: made-up prices written to a temporary folder, never to data/.

root <- normalizePath(file.path("..", ".."))
source(file.path(root, "R", "core.R"))
source(file.path(root, "R", "fresh_fns.R"))
source(file.path(root, "R", "run_fresh.R"))          # defines fresh_run(); the command-line part does not run

# SYNTHETIC daily prices on weekdays, a smooth made-up path (no random numbers).
toy_daily <- function(from = "2016-01-01", to = "2018-12-31") {
  d <- seq(as.Date(from), as.Date(to), by = "day")
  d <- d[!format(d, "%u") %in% c("6", "7")]
  k <- seq_along(d)
  data.frame(date = format(d), adj_close = round(100 * exp(cumsum(0.0004 + 0.012 * sin(k / 9) * cos(k / 31))), 4))
}
write_toy <- function(df, name = "toy.csv") {
  p <- file.path(tempfile("fresh_"), name)
  dir.create(dirname(p))
  write.csv(df, p, row.names = FALSE, quote = FALSE)
  p
}
run_toy <- function(csv, ...) {
  out <- tempfile("out_")
  res <- tryCatch(fresh_run(csv, out_dir = out, root = root, ...), error = function(e) e)
  list(res = res, out = out, log = readLines(file.path(out, "data_log.txt")))
}
has <- function(log, pattern) any(grepl(pattern, log, fixed = TRUE))

# ---- planted toy: duplicate date, missing price, unsorted rows ---------------------------------
test_that("planted toy: duplicate date, missing price and unsorted rows all appear in the log", {
  df <- toy_daily()
  df$adj_close[df$date == "2017-03-15"] <- NA                        # missing price
  df <- rbind(df, df[df$date == "2017-06-07", ])                     # duplicate date (same price), at the end
  df <- df[c(1:100, 102, 101, 103:nrow(df)), ]                       # two rows swapped -> unsorted
  csv <- write_toy(df)
  x <- run_toy(csv)
  expect_false(inherits(x$res, "error"))
  expect_true(has(x$log, "[CHECK] Missing values: FOUND 1 row(s) with no price, date(s) 2017-03-15."))
  expect_true(has(x$log, "[CHECK] Duplicate dates: FOUND 1 date(s) that appear more than once: 2017-06-07."))
  expect_true(has(x$log, "[CHECK] Unsorted dates: FOUND"))
  expect_true(has(x$log, "[ACTION] Rows are sorted by date"))
  expect_true(has(x$log, "[CHECK] Frequency: daily"))
  expect_true(file.exists(file.path(x$out, "E1.csv")) && file.exists(file.path(x$out, "wealth.png")))
  # the clean run on the same prices without the planted problems gives the same monthly table
  clean <- run_toy(write_toy(toy_daily()))
  m1 <- read.csv(file.path(x$out, "monthly.csv")); m2 <- read.csv(file.path(clean$out, "monthly.csv"))
  expect_equal(m1, m2)                                               # mid-month problems do not move month-ends
  expect_false(has(clean$log, "FOUND"))
})

test_that("duplicate date with DIFFERENT prices stops the run and says why", {
  df <- toy_daily()
  extra <- df[df$date == "2017-06-07", ]; extra$adj_close <- extra$adj_close + 1
  x <- run_toy(write_toy(rbind(df, extra)))
  expect_true(inherits(x$res, "error"))
  expect_match(conditionMessage(x$res), "DIFFERENT prices: 2017-06-07")
  expect_true(has(x$log, "[STOP] Duplicate date(s) with DIFFERENT prices"))
})

test_that("non-positive price, bad date, missing month and short history stop with a clear message", {
  df <- toy_daily(); df$adj_close[50] <- 0
  x <- run_toy(write_toy(df))
  expect_match(conditionMessage(x$res), "Prices must be positive")
  expect_true(has(x$log, "[CHECK] Non-positive prices: FOUND 1"))

  df <- toy_daily(); df$date[10] <- "15/01/2016"
  x <- run_toy(write_toy(df))
  expect_match(conditionMessage(x$res), "YYYY-MM-DD")

  df <- toy_daily(); df <- df[substr(df$date, 1, 7) != "2017-05", ]   # whole month missing
  x <- run_toy(write_toy(df))
  expect_match(conditionMessage(x$res), "whole month has no price")
  expect_true(has(x$log, "[CHECK] Gaps: FOUND 1"))
  expect_true(has(x$log, "Missing months: FOUND 1 calendar month(s) with no price: 2017-05."))

  x <- run_toy(write_toy(toy_daily("2016-01-01", "2017-12-31")))   # 24 month-ends -> 23 returns
  expect_match(conditionMessage(x$res), "Only 23 monthly returns. At least 24 are needed")
  expect_true(has(x$log, "[STOP] Only 23 monthly returns"))
})

# ---- frequency and month-end conversion ----------------------------------------------------------
test_that("frequency is detected: daily, weekly, monthly", {
  d <- as.Date("2016-01-04")
  expect_equal(fresh_frequency(seq(d, by = "day", length.out = 40))$freq, "daily")
  expect_equal(fresh_frequency(seq(d, by = "week", length.out = 40))$freq, "weekly")
  expect_equal(fresh_frequency(seq(as.Date("2016-01-31"), by = "month", length.out = 40) )$freq, "monthly")
  expect_equal(fresh_frequency(seq(d, by = "quarter", length.out = 20))$freq, "unknown")
})

test_that("month-end price = last valid price in the month; unfinished last month is dropped (hand toy)", {
  log <- fresh_log()
  # SYNTHETIC: Jan 29 = 10, Jan 30 = 11 (month-end Jan = 11), Feb 26 = 12, Feb 29 = 13 (Feb = 13), Mar 2 = 14 (unfinished)
  df <- data.frame(date = as.Date(c("2016-01-29", "2016-01-30", "2016-02-26", "2016-02-29", "2016-03-02")),
                   price = c(10, 11, 12, 13, 14))
  me <- fresh_month_end(df, "daily", log)
  expect_equal(me$month, c("2016-01", "2016-02"))
  expect_equal(me$price, c(11, 13))
  expect_true(has(log$lines, "[ACTION] Month 2016-03 is dropped."))
  me2 <- fresh_month_end(df, "monthly", fresh_log())                 # monthly data: nothing dropped
  expect_equal(me2$price, c(11, 13, 14))
})

test_that("weekly and monthly CSVs run; Yahoo-style 'Adj Close' header is found; extreme months are logged", {
  m <- seq(as.Date("2015-01-31") + 1, by = "month", length.out = 36) - 1   # month-end dates
  p <- 100 * cumprod(c(1, rep(c(1.02, 0.99, 1.01), length.out = 35)))
  p[20:36] <- p[20:36] * 1.8          # SYNTHETIC jump: month 20 (2016-08) = 1.8 x its own +2% step - 1 = +83.6%
  csv <- write_toy(data.frame(Date = format(m), Close = p * 1.01, `Adj Close` = p, check.names = FALSE))
  x <- run_toy(csv)
  expect_false(inherits(x$res, "error"))
  expect_true(has(x$log, "Price column used: 'Adj Close'"))
  expect_true(has(x$log, "[CHECK] Frequency: monthly"))
  expect_true(has(x$log, "[CHECK] Extreme returns: FOUND 1 month(s) with a return beyond +-50%: 2016-08 +83.6%."))

  w <- seq(as.Date("2016-01-01"), as.Date("2018-12-28"), by = "week")
  xw <- run_toy(write_toy(data.frame(date = format(w), price = 50 + seq_along(w) %% 7)))
  expect_false(inherits(xw$res, "error"))
  expect_true(has(xw$log, "[CHECK] Frequency: weekly"))
})

# ---- risk-free ----------------------------------------------------------------------------------
test_that("rf: SHV from data/raw for overlapping months; rf = 0 and logged when the rf file does not overlap", {
  x <- run_toy(write_toy(toy_daily()))
  expect_true(has(x$log, "[INFO] Risk-free: SHV (yahoo_SHV_"))
  expect_true(has(x$log, "monthly returns for 35 of 35 months."))
  mon <- read.csv(file.path(x$out, "monthly.csv"))
  expect_true(all(mon$rf != 0))

  rf_old <- write_toy(data.frame(date = format(seq(as.Date("1990-01-31") + 1, by = "month", length.out = 30) - 1),
                                 price = 100 + 0.2 * (1:30)), "rf.csv")
  y <- run_toy(write_toy(toy_daily()), rf_path = rf_old)
  expect_true(has(y$log, "[CHECK] Risk-free: 35 month(s) not covered by rf file"))
  expect_true(has(y$log, "[ACTION] rf = 0 in those months."))
  expect_true(all(read.csv(file.path(y$out, "monthly.csv"))$rf == 0))
})

# ---- frozen rule on the fresh path --------------------------------------------------------------
test_that("fresh path uses the frozen rule exactly (core.R functions, settings from evidence.json)", {
  s <- fresh_settings(root)
  expect_equal(c(s$window, s$target, s$cap, s$w0, s$cost), c(12, 0.10, 1, 0, 0.001))
  x <- run_toy(write_toy(toy_daily()))
  mon <- read.csv(file.path(x$out, "monthly.csv"))
  w <- target_weight(vol_forecast_sd(mon$r, 12), 0.10, 1)
  expect_equal(mon$signal_w, w)
  expect_equal(mon$net, rule_returns(mon$r, mon$rf, w, cost = 0.001, w0 = 0)$net)
  e1 <- read.csv(file.path(x$out, "E1.csv"))
  expect_equal(e1$series, c("Rule SD-12 net 0.1%", "Rule SD-12 gross", "Buy-and-hold"))
  expect_equal(e1$n, rep(nrow(mon) - 12, 3))
  i <- 13:nrow(mon)
  expect_equal(e1$cagr[3], cagr(mon$r[i]))
  expect_equal(e1$var_5[1], var_hist(mon$net[i], 0.05))
  expect_equal(e1$sharpe_diff_vs_bh[1],
               sharpe(mon$net[i], mon$rf[i], TRUE) - sharpe(mon$r[i], mon$rf[i], TRUE))
})

test_that("canary on the fresh path: changing prices after month k does not change signals up to k or positions up to k+1", {
  df <- toy_daily()
  a <- run_toy(write_toy(df))
  k_month <- "2017-09"                                             # month k
  df2 <- df
  after <- substr(df2$date, 1, 7) > k_month
  df2$adj_close[after] <- df2$adj_close[after] * seq(0.3, 3, length.out = sum(after))   # SYNTHETIC crash and boom
  b <- run_toy(write_toy(df2))
  ma <- read.csv(file.path(a$out, "monthly.csv")); mb <- read.csv(file.path(b$out, "monthly.csv"))
  k <- which(ma$month == k_month)
  expect_identical(mb$sigma_hat[1:k], ma$sigma_hat[1:k])
  expect_identical(mb$signal_w[1:k], ma$signal_w[1:k])
  expect_identical(mb$position[1:(k + 1)], ma$position[1:(k + 1)])
  expect_false(identical(mb$signal_w[(k + 1):nrow(mb)], ma$signal_w[(k + 1):nrow(ma)]))   # canary is alive
})
