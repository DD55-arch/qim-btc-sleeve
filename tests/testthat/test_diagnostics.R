# Known-answer tests for the post-freeze diagnostics (R/diagnostics_fns.R; DECISIONS.md, "Post-freeze diagnostics").
# Descriptive only: these functions are not used by the rule. Every input below is SYNTHETIC unless stated.

source(file.path("..", "..", "R", "core.R"), chdir = TRUE)
source(file.path("..", "..", "R", "diagnostics_fns.R"), chdir = TRUE)

# SYNTHETIC: 30 made-up monthly returns with some ups and downs (fixed numbers, no random seed needed).
x30 <- c(0.012, -0.034, 0.021, 0.005, -0.018, 0.044, -0.007, 0.016, -0.029, 0.031,
         0.002, -0.011, 0.027, -0.041, 0.009, 0.019, -0.003, 0.038, -0.022, 0.006,
         0.014, -0.016, 0.033, -0.009, 0.001, 0.024, -0.037, 0.011, 0.017, -0.005)   # SYNTHETIC

# ---- a) Ljung-Box: our function equals stats::Box.test ----------------------------------
test_that("ljung_box equals stats::Box.test (type Ljung-Box) on returns and squared returns, lags 6 and 12", {
  for (lag in c(6, 12)) {
    for (y in list(x30, x30^2)) {
      ours <- ljung_box(y, lag)
      ref  <- stats::Box.test(y, lag = lag, type = "Ljung-Box")
      expect_equal(ours$statistic, unname(ref$statistic), tolerance = 1e-12)
      expect_equal(ours$p_value,   unname(ref$p.value),   tolerance = 1e-12)
      expect_equal(ours$df, lag)
      expect_equal(ours$n, length(y))
    }
  }
})

test_that("ljung_box: hand value on a tiny series", {
  # SYNTHETIC: x = 1, 2, 3, 4, lag 1. Mean 2.5, deviations -1.5, -0.5, 0.5, 1.5, sum of squares 5.
  # rho_1 = (0.75 - 0.25 + 0.75) / 5 = 0.25. Q = n (n + 2) rho_1^2 / (n - 1) = 4 * 6 * 0.0625 / 3 = 0.5.
  out <- ljung_box(c(1, 2, 3, 4), 1)
  expect_equal(out$statistic, 0.5, tolerance = 1e-12)
  expect_equal(out$p_value, pchisq(0.5, 1, lower.tail = FALSE), tolerance = 1e-12)
  expect_error(ljung_box(c(1, 2, 3), 3), "lag")
  expect_error(ljung_box(c(1, NA, 3, 4), 1), "NA")
})

# ---- b) ARCH-LM (Engle): hand toy --------------------------------------------------------
test_that("arch_lm: hand toy with 1 lag", {
  # SYNTHETIC toy: r = 1%, 1%, 2%, 1%, 3%  ->  r^2 (in %^2) = 1, 1, 4, 1, 9.
  # Regression of r^2_t on r^2_{t-1} (n = 4 pairs):  y = 1, 4, 1, 9  on  x = 1, 1, 4, 1.
  # mean x = 1.75, mean y = 3.75; Sxy = -8.25, Sxx = 6.75, Syy = 42.75.
  # R^2 = Sxy^2 / (Sxx * Syy) = 68.0625 / 288.5625 = 0.235867...
  # LM = n * R^2 = 4 * 0.235867 = 0.943470; p = P(chi2(1) > 0.943470) = 0.33139.
  r <- c(0.01, 0.01, 0.02, 0.01, 0.03)
  out <- arch_lm(r, lags = 1)
  expect_equal(out$n, 4)
  expect_equal(out$r_squared, 68.0625 / 288.5625, tolerance = 1e-10)
  expect_equal(out$statistic, 4 * 68.0625 / 288.5625, tolerance = 1e-10)
  expect_equal(out$statistic, 0.943470, tolerance = 1e-6)
  expect_equal(out$p_value, 0.33139, tolerance = 1e-5)
  expect_equal(out$df, 1)
})

test_that("arch_lm with 6 lags equals a direct lm() on the lagged squares", {
  y <- x30^2
  n <- length(y) - 6
  X <- sapply(1:6, function(k) y[(7 - k):(length(y) - k)])   # column k = r^2 lagged k months
  fit <- lm(y[7:length(y)] ~ X)
  out <- arch_lm(x30, lags = 6)
  expect_equal(out$n, n)
  expect_equal(out$r_squared, summary(fit)$r.squared, tolerance = 1e-12)
  expect_equal(out$statistic, n * summary(fit)$r.squared, tolerance = 1e-12)
  expect_equal(out$p_value, pchisq(n * summary(fit)$r.squared, 6, lower.tail = FALSE), tolerance = 1e-12)
  expect_error(arch_lm(x30[1:7], lags = 6), "lags")
})

# ---- c) rolling correlation ---------------------------------------------------------------
test_that("rolling_cor of a series with itself is 1 after the warm-up, NA before", {
  rc <- rolling_cor(x30, x30, window = 24)
  expect_length(rc, 30)
  expect_true(all(is.na(rc[1:23])))
  expect_equal(rc[24:30], rep(1, 7), tolerance = 1e-12)
  expect_equal(rolling_cor(x30, -x30, 24)[24:30], rep(-1, 7), tolerance = 1e-12)
  # one window by hand: the last 24 months equal cor() of those months
  expect_equal(rolling_cor(x30, x30^2, 24)[30], cor(x30[7:30], x30[7:30]^2), tolerance = 1e-12)
})

# ---- d) no future data used (canary) ------------------------------------------------------
test_that("canary: changing returns after month k does not change rolling values up to month k", {
  k <- 26
  x2 <- x30; x2[(k + 1):30] <- c(-0.50, 0.90, -0.70, 0.40)          # SYNTHETIC crash/boom after month k
  y2 <- -x30; y2[(k + 1):30] <- c(0.80, -0.60, 0.30, -0.90)
  expect_identical(rolling_cor(x2, y2, 24)[1:k], rolling_cor(x30, -x30, 24)[1:k])
  expect_identical(rolling_cor(x2, x30, 24)[1:k], rolling_cor(x30, x30, 24)[1:k])
  # rolling 12-month vol (vol_forecast_sd from core.R, used unchanged for rolling_vol.csv)
  expect_identical(vol_forecast_sd(x2, 12)[1:k], vol_forecast_sd(x30, 12)[1:k])
  # the changed months must change something afterwards (the canary is alive)
  expect_false(identical(rolling_cor(x2, y2, 24)[(k + 1):30], rolling_cor(x30, -x30, 24)[(k + 1):30]))
})

# ---- e) forecast quality ------------------------------------------------------------------
test_that("forecast_quality: forecast at t is judged against |r(t+1)| * sqrt(12); RMSE equals core forecast_rmse", {
  # SYNTHETIC: r = 1%, -2%, 3%, -1%; forecasts known at the end of months 1..3.
  r <- c(0.01, -0.02, 0.03, -0.01)
  f <- c(0.05, 0.10, 0.08, NA)
  q <- forecast_quality(f, r, target_months = 2:4, naive = 0.06)
  a <- c(0.02, 0.03, 0.01) * sqrt(12)                    # realised size of months 2, 3, 4
  expect_equal(q$n, 3)
  expect_equal(q$rmse, sqrt(mean((c(0.05, 0.10, 0.08) - a)^2)), tolerance = 1e-12)
  expect_equal(q$rmse, forecast_rmse(f, r, 2:4), tolerance = 1e-12)
  expect_equal(q$corr, cor(c(0.05, 0.10, 0.08), a), tolerance = 1e-12)
  expect_equal(q$rmse_naive, sqrt(mean((0.06 - a)^2)), tolerance = 1e-12)
  expect_true(is.na(q$corr_naive))                        # a constant forecast has no correlation
  # month 1 has no forecast before it, so it cannot be judged
  expect_error(forecast_quality(f, r, target_months = 1:4, naive = 0.06), "target_months")
})
