# Known-answer and property tests for the GA2 evidence functions (Sharpe SE, VaR, bootstrap, break-even).
# Hand values: tests/hand calc/Hand calculation.xlsx, sheet "Evidence checks".
# Every input below is SYNTHETIC: made-up numbers, not market data.

source(file.path("..", "..", "R", "core.R"), chdir = TRUE)

tol <- 1e-12

# SYNTHETIC: 20 monthly rule returns, SHV 0.2% every month (the team's hand sheet)
ev_r  <- c(0.012, -0.021, 0.034, 0.005, -0.048, 0.019, 0.008, -0.013, 0.027, 0.003,
           -0.031, 0.016, 0.022, -0.007, 0.011, -0.055, 0.029, 0.004, -0.017, 0.014)
ev_rf <- rep(0.002, 20)

# ---- E1: Sharpe and its standard error (Lo 2002) ------------------------------------
test_that("sharpe_se_lo: monthly and annual Sharpe and the Lo (2002) SE match the hand sheet", {
  s <- sharpe_se_lo(ev_r, ev_rf)
  expect_equal(s$n, 20)
  expect_equal(s$sharpe_monthly, -0.05657996903453894, tolerance = tol)
  expect_equal(s$sharpe_annual, -0.19599876211699047, tolerance = tol)
  expect_equal(s$se_annual, 0.7752163490721701, tolerance = tol)
})

test_that("sharpe_se_lo uses the GA1 Sharpe mean(r - rf) / sd(r) (team decision, 4 Dec 2026)", {
  # SYNTHETIC: rf that changes every month, so sd(r) and sd(r - rf) differ
  rf_var <- seq(0.000, 0.0095, by = 0.0005)
  expect_false(isTRUE(all.equal(sd(ev_r), sd(ev_r - rf_var))))
  s <- sharpe_se_lo(ev_r, rf_var)
  expect_equal(s$sharpe_monthly, sharpe(ev_r, rf_var), tolerance = tol)
  expect_equal(s$sharpe_annual, sharpe(ev_r, rf_var, annualise = TRUE), tolerance = tol)
  expect_equal(s$se_annual, sqrt(12) * sqrt((1 + sharpe(ev_r, rf_var)^2 / 2) / 20), tolerance = tol)
})

# ---- E8: worst month and historical VaR ----------------------------------------------
test_that("worst month (GA1 worst_month, unchanged) is -0.055", {
  expect_equal(worst_month(ev_r)$worst_month, -0.055, tolerance = tol)
})

test_that("var_hist: 5% historical VaR = 5th percentile, type 7 (Excel PERCENTILE.INC)", {
  # Sorted: -0.055, -0.048, ...; position 1 + 0.05 * 19 = 1.95 -> -0.055 + 0.95 * 0.007 = -0.04835
  expect_equal(var_hist(ev_r, p = 0.05), -0.04835, tolerance = tol)
  expect_equal(var_hist(ev_r), -0.04835, tolerance = tol)     # p = 0.05 is the default
  expect_error(var_hist(ev_r, p = 1.5))
})

# ---- E2: paired circular block bootstrap of the Sharpe difference ---------------------
set.seed(11)
bt_n     <- 120
bt_rf    <- rep(0.002, bt_n)                                  # SYNTHETIC
bt_bench <- rnorm(bt_n, 0.007, 0.035)                         # SYNTHETIC
bt_rule  <- 0.7 * bt_bench + 0.3 * bt_rf + rnorm(bt_n, 0.0005, 0.004)   # SYNTHETIC, correlated with bench

test_that("Bootstrap: identical series give difference 0 and interval [0, 0]", {
  b <- sharpe_diff_boot(bt_bench, bt_bench, bt_rf, block = 6, B = 500, seed = 1)
  expect_equal(b$diff, 0, tolerance = tol)
  expect_equal(c(b$lower, b$upper), c(0, 0), tolerance = tol)
})

test_that("Bootstrap: same seed -> identical result; different seed -> similar, not identical", {
  b1 <- sharpe_diff_boot(bt_rule, bt_bench, bt_rf, block = 6, B = 2000, seed = 20261204)
  b2 <- sharpe_diff_boot(bt_rule, bt_bench, bt_rf, block = 6, B = 2000, seed = 20261204)
  b3 <- sharpe_diff_boot(bt_rule, bt_bench, bt_rf, block = 6, B = 2000, seed = 99)
  expect_identical(b1, b2)
  expect_false(identical(c(b1$lower, b1$upper), c(b3$lower, b3$upper)))
  expect_equal(b3$diff, b1$diff, tolerance = tol)             # point estimate does not depend on the seed
  expect_lt(abs(b3$lower - b1$lower), 0.1)                    # bounds move only a little
  expect_lt(abs(b3$upper - b1$upper), 0.1)
  expect_lt(b1$lower, b1$diff)
  expect_gt(b1$upper, b1$diff)
})

test_that("Bootstrap: point estimate = sharpe(rule) - sharpe(bench), annualised, on the full sample", {
  b <- sharpe_diff_boot(bt_rule, bt_bench, bt_rf, block = 6, B = 200, seed = 20261204)
  expect_equal(b$diff, sharpe(bt_rule, bt_rf, annualise = TRUE) - sharpe(bt_bench, bt_rf, annualise = TRUE),
               tolerance = tol)
})

test_that("Bootstrap: does not change the caller's random numbers", {
  set.seed(5); a <- runif(3)
  set.seed(5); invisible(sharpe_diff_boot(bt_rule, bt_bench, bt_rf, B = 50, seed = 1)); b <- runif(3)
  expect_identical(a, b)
})

# ---- E5: break-even cost -----------------------------------------------------------
sharpe_gap <- function(gross, turnover, bench, rf, c) {
  sharpe(gross - c * turnover, rf, annualise = TRUE) - sharpe(bench, rf, annualise = TRUE)
}

test_that("Break-even cost: Sharpe difference is ~0 at c*, positive below it", {
  set.seed(21)
  be_tau   <- runif(bt_n, 0, 0.2)                             # SYNTHETIC turnover
  be_gross <- bt_rule + 0.002                                 # SYNTHETIC: rule clearly better at c = 0
  expect_gt(sharpe_gap(be_gross, be_tau, bt_bench, bt_rf, 0), 0)
  cs <- break_even_cost(be_gross, be_tau, bt_bench, bt_rf)
  expect_true(is.finite(cs) && cs > 0 && cs < 0.05)
  expect_lt(abs(sharpe_gap(be_gross, be_tau, bt_bench, bt_rf, cs)), 1e-6)
  for (f in c(0, 0.25, 0.5, 0.9, 0.99)) {
    expect_gt(sharpe_gap(be_gross, be_tau, bt_bench, bt_rf, f * cs), 0)
  }
})

test_that("Break-even cost: NA when the rule is worse even at c = 0", {
  be_tau <- rep(0.1, bt_n)                                    # SYNTHETIC
  worse  <- bt_bench - 0.003                                  # SYNTHETIC: lower mean, same SD
  expect_true(is.na(break_even_cost(worse, be_tau, bt_bench, bt_rf)))
})

# ---- E7: expected best Sharpe of N noise rules (Bailey & Lopez de Prado 2014) --------
test_that("expected_max_sharpe: N = 100, SE = 1 gives about 2.53", {
  # (1 - 0.5772157) * qnorm(0.99) + 0.5772157 * qnorm(1 - 1 / (100 e))
  # = 0.4227843 * 2.326348 + 0.5772157 * 2.680210 = 0.98354 + 1.54706 = 2.5306
  expect_equal(expected_max_sharpe(100, se = 1), 2.53, tolerance = 0.01 / 2.53)
  expect_lt(abs(expected_max_sharpe(100, se = 1) - 2.53), 0.01)
  expect_equal(expected_max_sharpe(100, se = 0.5), 0.5 * expected_max_sharpe(100, se = 1), tolerance = 1e-12)
  expect_gt(expected_max_sharpe(1000), expected_max_sharpe(100))   # more trials -> higher best-by-luck
  expect_error(expected_max_sharpe(1))                             # needs at least 2 trials
})
