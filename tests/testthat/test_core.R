# Known-answer tests for R/core.R (AGENTS.md section 6, T1-T12).
# Every input below is SYNTHETIC: made-up numbers with answers we can check by hand.

source(file.path("..", "..", "R", "core.R"), chdir = TRUE)

tol <- 1e-5

test_that("T1 simple_returns: prices 100, 110, 99 give +10%, -10%", {
  # SYNTHETIC
  p <- c(100, 110, 99)
  expect_equal(simple_returns(p), c(0.10, -0.10), tolerance = tol)
  # log_returns used only for correlations: ln(110/100), ln(99/110)
  expect_equal(log_returns(p), c(log(1.1), log(0.9)), tolerance = tol)
})

test_that("T2 cagr: 12 months of +1% give 12.6825%", {
  # SYNTHETIC
  r <- rep(0.01, 12)
  expect_equal(cagr(r), 0.126825, tolerance = tol)
  expect_equal(ann_mean(r), 0.12, tolerance = tol)
  expect_equal(growth_index(r)[13], 1.01^12, tolerance = tol)
})

test_that("T3 vol_annual: monthly SD of 2% gives 6.9282% a year", {
  # SYNTHETIC: -2%, 0%, +2% has sample SD exactly 2%
  r <- c(-0.02, 0, 0.02)
  expect_equal(vol_monthly(r), 0.02, tolerance = tol)
  expect_equal(vol_annual(r), 0.069282, tolerance = tol)
})

test_that("T4 max_drawdown: index 1, 1.2, 0.9, 1.1 gives -25%, not recovered", {
  # SYNTHETIC: returns that produce the growth index 1 -> 1.2 -> 0.9 -> 1.1
  r <- c(1.2 / 1 - 1, 0.9 / 1.2 - 1, 1.1 / 0.9 - 1)
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31"))
  dd <- max_drawdown(r, dates)
  expect_equal(dd$max_drawdown, -0.25, tolerance = tol)
  expect_equal(dd$peak_value, 1.2, tolerance = tol)
  expect_equal(dd$trough_value, 0.9, tolerance = tol)
  expect_equal(dd$peak_date, as.Date("2020-01-31"))
  expect_equal(dd$trough_date, as.Date("2020-02-29"))
  expect_true(is.na(dd$recovery_date))
  expect_equal(worst_month(r, dates)$worst_month, -0.25, tolerance = tol)
})

test_that("T5 correlation: x = 1, 2, 3 and y = 2, 4, 6 give 1", {
  # SYNTHETIC
  expect_equal(correlation(c(1, 2, 3), c(2, 4, 6)), 1, tolerance = tol)
})

test_that("T6 sharpe: r = 2%, -1%, 3%, 0%, rf = 0.5% gives 0.27386 monthly", {
  # SYNTHETIC
  r  <- c(0.02, -0.01, 0.03, 0)
  rf <- rep(0.005, 4)
  expect_equal(sharpe(r, rf), 0.27386, tolerance = tol)
  expect_equal(sharpe(r, rf, annualise = TRUE), 0.27386 * sqrt(12), tolerance = 1e-4)
})

test_that("T7 downside_dev, sortino, upside_potential: r = 2%, -1%, 3%, -2%, rf = 0", {
  # SYNTHETIC
  r  <- c(0.02, -0.01, 0.03, -0.02)
  rf <- rep(0, 4)
  expect_equal(downside_dev(r, rf), 0.011180, tolerance = tol)
  expect_equal(sortino(r, rf), 0.44721, tolerance = tol)
  expect_equal(sortino(r, rf, annualise = TRUE), 1.54919, tolerance = tol)
  expect_equal(upside_potential(r, rf), 1.11803, tolerance = tol)
})

test_that("T8 beta: r = 2 x r_m gives beta 2", {
  # SYNTHETIC
  r_m <- c(0.01, -0.02, 0.03, 0)
  b <- beta(2 * r_m, r_m)
  expect_equal(b$beta, 2, tolerance = tol)
  expect_equal(b$se, 0, tolerance = tol)
})

test_that("T9 weights_60_40: 5% BTC gives 57 / 38 / 5, error for 11%", {
  # SYNTHETIC
  w <- weights_60_40(0.05)
  expect_equal(unname(w["SPY"]),  0.57, tolerance = tol)
  expect_equal(unname(w["BOND"]), 0.38, tolerance = tol)
  expect_equal(unname(w["BTC"]),  0.05, tolerance = tol)
  expect_equal(sum(w), 1, tolerance = tol)
  expect_error(weights_60_40(0.11))
})

test_that("T10 portfolio_returns: rebalanced 0.9964, buy-and-hold 0.9940", {
  # SYNTHETIC: SPY +10% then -10%, BOND flat
  R <- data.frame(SPY = c(0.10, -0.10), BOND = c(0, 0))
  w <- c(SPY = 0.6, BOND = 0.4)
  rp_m <- portfolio_returns(R, w, rebalance = "monthly")
  rp_b <- portfolio_returns(R, w, rebalance = "none")
  expect_equal(prod(1 + rp_m), 0.9964, tolerance = tol)
  expect_equal(prod(1 + rp_b), 0.9940, tolerance = tol)
})

test_that("T11 skewness, excess_kurtosis, jarque_bera: r = -2..2", {
  # SYNTHETIC
  r <- c(-2, -1, 0, 1, 2)
  expect_equal(skewness(r), 0, tolerance = tol)
  expect_equal(excess_kurtosis(r), -1.3, tolerance = tol)
  jb <- jarque_bera(r)
  expect_equal(jb$statistic, 0.352083, tolerance = tol)
  expect_equal(jb$p_value, exp(-0.352083 / 2), tolerance = tol)  # chi-square(2) tail
})

test_that("T12 rf_from_annual_yield: 12.6825% a year gives 1.00% a month", {
  # SYNTHETIC
  expect_equal(rf_from_annual_yield(0.126825), 0.0100, tolerance = tol)
})

test_that("T16 to_kzt_returns: +10% in USD while USD/KZT goes 450 -> 495 gives +21% in KZT", {
  # SYNTHETIC: (1 + 0.10) x (495 / 450) - 1 = 1.1 x 1.1 - 1 = 0.21
  expect_equal(to_kzt_returns(0.10, c(450, 495)), 0.21, tolerance = tol)
  # Two months: flat rate leaves USD returns unchanged
  expect_equal(to_kzt_returns(c(0.02, -0.01), c(450, 450, 450)), c(0.02, -0.01), tolerance = tol)
  expect_error(to_kzt_returns(c(0.1, 0.2), c(450, 495)), "length")
})

test_that("Input checks: NA and non-numeric inputs stop with a message", {
  # SYNTHETIC
  expect_error(cagr(c(0.01, NA)), "NA")
  expect_error(vol_annual("a"), "numeric")
  expect_error(sharpe(c(0.01, 0.02), c(0.001)), "length")
})

test_that("sweep_btc: one row per weight, deltas zero at w_btc = 0", {
  # SYNTHETIC: 6 months of made-up returns
  R <- data.frame(SPY  = c(0.02, -0.01, 0.03, -0.02, 0.01, 0.00),
                  BOND = c(0.00, 0.01, -0.005, 0.002, 0.003, 0.001),
                  BTC  = c(0.30, -0.20, 0.10, -0.40, 0.25, 0.05))
  rf <- rep(0.001, 6)
  s <- sweep_btc(R, rf, rebalance = "monthly")
  expect_equal(nrow(s), 11)
  expect_equal(s$w_btc, seq(0, 0.10, 0.01), tolerance = 1e-12)
  expect_equal(s$d_max_drawdown[1], 0)
  expect_equal(s$d_vol_annual[1], 0)
  expect_error(sweep_btc(R, rf, grid = c(0, 0.2)))
})
