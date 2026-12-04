# Known-answer tests for the GA2 volatility-targeting rule (RULE_CARD.md R3-R5).
# The toy values come from the team's hand calculation: tests/hand calc/Hand calculation.xlsx (sheet "Toy").
# Every input below is SYNTHETIC: made-up numbers, not market data.

source(file.path("..", "..", "R", "core.R"), chdir = TRUE)

tol <- 1e-12

# ---- a) TOY: the team's hand calculation ------------------------------------------
# SYNTHETIC toy: window 3 months, target 10%, cost c = 0.001, SHV 0.3% every month,
# position before the first signal = 0.
toy_port <- c(0.02, -0.04, 0.01, 0.03, -0.06, 0.02, 0.01)   # SYNTHETIC
toy_shv  <- rep(0.003, 7)                                    # SYNTHETIC

test_that("Toy: sigma_hat at end of months 3..7 = sd(months t-2..t) x sqrt(12)", {
  s <- vol_forecast_sd(toy_port, window = 3)
  expect_length(s, 7)
  expect_true(all(is.na(s[1:2])))                            # no forecast before 3 months of data
  expect_equal(s[3:7], c(0.11135528725660042, 0.12489995996796795, 0.16370705543744898,
                         0.1708800749063506, 0.150996688705415), tolerance = tol)
})

test_that("Toy: w at end of months 3..7 = min(1, 0.10 / sigma_hat)", {
  w <- target_weight(vol_forecast_sd(toy_port, window = 3), target = 0.10, cap = 1)
  expect_true(all(is.na(w[1:2])))
  expect_equal(w[3:7], c(0.8980265101338747, 0.8006407690254358, 0.6108472217815262,
                         0.585205735980653, 0.6622661785325219), tolerance = tol)
})

test_that("Toy: gross, turnover and net rule returns in months 4..7", {
  w  <- target_weight(vol_forecast_sd(toy_port, window = 3), target = 0.10, cap = 1)
  rr <- rule_returns(toy_port, toy_shv, w, cost = 0.001, w0 = 0)
  expect_equal(nrow(rr), 7)
  # gross = w(t-1) * port(t) + (1 - w(t-1)) * shv(t)
  expect_equal(rr$gross[4:7], c(0.027246715773614615, -0.04744036844860245,
                                0.013384402770285945, 0.007096440151864571), tolerance = tol)
  # tau = |w(t-1) - w(t-2)|, w before the first signal = 0
  expect_equal(rr$turnover[4:7], c(0.8980265101338747, 0.0973857411084389,
                                   0.18979354724390962, 0.02564148580087322), tolerance = tol)
  # net = gross - c * tau
  expect_equal(rr$net[4:7], c(0.02634868926348074, -0.04753775418971089,
                              0.013194609223042036, 0.007070798666063698), tolerance = tol)
  # Months 1..3: no signal yet, so the position is w0 = 0 (all SHV) and nothing is traded.
  expect_equal(rr$position[1:3], c(0, 0, 0), tolerance = tol)
  expect_equal(rr$gross[1:3], toy_shv[1:3], tolerance = tol)
  expect_equal(rr$turnover[1:3], c(0, 0, 0), tolerance = tol)
})

# ---- b) CANARY: no look-ahead ------------------------------------------------------
test_that("Canary: changing returns after month k does not change any signal up to month k", {
  set.seed(20261204)
  n <- 60; k <- 30
  r  <- rnorm(n, 0.006, 0.035)                               # SYNTHETIC
  rf <- rep(0.002, n)                                        # SYNTHETIC
  w  <- target_weight(vol_forecast_sd(r, window = 12))

  r2 <- r
  r2[(k + 1):n] <- rnorm(n - k, -0.05, 0.20)                 # SYNTHETIC: a very different future
  w2 <- target_weight(vol_forecast_sd(r2, window = 12))
  expect_equal(w2[1:k], w[1:k], tolerance = tol)
  expect_false(isTRUE(all.equal(w2[(k + 1):n], w[(k + 1):n])))   # the future did change

  # Only month k+1 changed: the signal at month k must stay the same.
  r3 <- r
  r3[k + 1] <- r[k + 1] + 0.30                               # SYNTHETIC
  w3 <- target_weight(vol_forecast_sd(r3, window = 12))
  expect_equal(w3[k], w[k], tolerance = tol)

  # Rule returns of months 1..k use only signals from months 0..k-1, so they do not change either.
  expect_equal(rule_returns(r2, rf, w2)$net[1:k], rule_returns(r, rf, w)$net[1:k], tolerance = tol)
})

# ---- c) COSTS ----------------------------------------------------------------------
test_that("Costs: c = 0 gives net = gross", {
  w  <- target_weight(vol_forecast_sd(toy_port, window = 3))
  rr <- rule_returns(toy_port, toy_shv, w, cost = 0)
  expect_equal(rr$net, rr$gross, tolerance = tol)
  expect_equal(rr$cost, rep(0, 7), tolerance = tol)
})

test_that("Costs: a constant w costs nothing after the position is first taken", {
  w  <- rep(0.6, 7)                                          # SYNTHETIC constant signal
  rr <- rule_returns(toy_port, toy_shv, w, cost = 0.001, w0 = 0)
  # Month 1 holds w0 = 0; month 2 is the first month with the 0.6 position: the only trade.
  expect_equal(rr$turnover, c(0, 0.6, 0, 0, 0, 0, 0), tolerance = tol)
  expect_equal(sum(rr$cost[3:7]), 0, tolerance = tol)
  # Already holding 0.6 before month 1: no cost at all.
  rr0 <- rule_returns(toy_port, toy_shv, w, cost = 0.001, w0 = 0.6)
  expect_equal(sum(rr0$cost), 0, tolerance = tol)
})

test_that("Costs: charged in the month the position changes", {
  w  <- c(0.5, 0.5, 0.8, 0.8, 0.8, 0.8, 0.8)                 # SYNTHETIC: signal moves at end of month 3
  rr <- rule_returns(toy_port, toy_shv, w, cost = 0.001, w0 = 0.5)
  # Signal at end of month 3 -> new position held in month 4 -> cost in month 4 only.
  expect_equal(rr$position, c(0.5, 0.5, 0.5, 0.8, 0.8, 0.8, 0.8), tolerance = tol)
  expect_equal(rr$cost, c(0, 0, 0, 0.001 * 0.3, 0, 0, 0), tolerance = tol)
  expect_equal(rr$net, rr$gross - rr$cost, tolerance = tol)
})

# ---- d) DRAWDOWN known answer (GA1 max_drawdown, unchanged) -------------------------
test_that("Drawdown: returns 0.10, -0.50, 0.20 give max drawdown -0.5", {
  # SYNTHETIC: index 1, 1.1, 0.55, 0.66 -> worst fall 0.55 / 1.1 - 1 = -0.5
  dd <- max_drawdown(c(0.10, -0.50, 0.20))
  expect_equal(dd$max_drawdown, -0.5, tolerance = tol)
})

# ---- e) w is always between 0 and 1 -------------------------------------------------
test_that("w is always between 0 and 1", {
  set.seed(7)
  r <- c(rnorm(40, 0.01, 0.002),                             # SYNTHETIC calm months -> w capped at 1
         rnorm(40, -0.01, 0.15),                             # SYNTHETIC wild months -> w well below 1
         rep(0.004, 15))                                     # SYNTHETIC flat months: sd = 0 -> w = 1
  for (win in c(3, 6, 12, 24)) {
    w  <- target_weight(vol_forecast_sd(r, window = win))
    ok <- w[!is.na(w)]
    expect_true(all(ok >= 0 & ok <= 1))
    expect_equal(sum(is.na(w)), win - 1)
  }
  expect_equal(target_weight(0), 1)                          # zero forecast volatility -> capped at 1
  expect_equal(range(target_weight(c(0.01, 0.10, 0.5, 2))), c(0.05, 1))
})

# ---- f) EWMA volatility forecast (team decisions: lambda 0.90, mean 0) --------------
# Start at the end of the first full window: s2 = mean(r^2) of that window.
# Then s2(t) = lambda * s2(t-1) + (1 - lambda) * r(t)^2; sigma_hat = sqrt(12 * s2(t)).
# Hand values: tests/hand calc/Hand calculation.xlsx, columns J-L.

test_that("Toy EWMA: sigma_hat and w at end of months 3..7 (lambda 0.90, window 3)", {
  s <- vol_forecast_ewma(toy_port, lambda = 0.90, window = 3)
  expect_length(s, 7)
  expect_true(all(is.na(s[1:2])))                            # no value before the first full window
  # s2 = sigma_hat^2 / 12: 0.0007, 0.00072, 0.001008, 0.0009472, 0.00086248
  expect_equal(s[3:7]^2 / 12, c(0.0007, 0.00072, 0.001008, 0.0009472, 0.00086248), tolerance = tol)
  expect_equal(s[3:7], c(0.0916515138991168, 0.092951600308978, 0.10998181667894015,
                         0.10661331999332917, 0.10173377020439182), tolerance = tol)
  w <- target_weight(s, target = 0.10, cap = 1)
  expect_equal(w[3:7], c(1, 1, 0.9092412093166351, 0.9379691018557254, 0.9829577710438872),
               tolerance = tol)
})

test_that("Canary EWMA: changing returns after month k does not change sigma_hat up to month k", {
  set.seed(20261205)
  n <- 60; k <- 30
  r  <- rnorm(n, 0.006, 0.035)                               # SYNTHETIC
  s  <- vol_forecast_ewma(r, lambda = 0.90, window = 12)
  r2 <- r
  r2[(k + 1):n] <- rnorm(n - k, -0.05, 0.20)                 # SYNTHETIC: a very different future
  s2 <- vol_forecast_ewma(r2, lambda = 0.90, window = 12)
  expect_equal(s2[1:k], s[1:k], tolerance = tol)
  expect_false(isTRUE(all.equal(s2[(k + 1):n], s[(k + 1):n])))   # the future did change
  r3 <- r
  r3[k + 1] <- r[k + 1] + 0.30                               # SYNTHETIC: only month k+1 changes
  expect_equal(vol_forecast_ewma(r3, lambda = 0.90, window = 12)[k], s[k], tolerance = tol)
})

# ---- g) Forecast accuracy (R7): RMSE of sigma_hat(t) vs |r(t+1)| x sqrt(12) ------------
test_that("forecast_rmse: known answer on 3 forecasts", {
  # SYNTHETIC. Forecasts made at end of months 1..3, judged on months 2..4:
  # e = 0.10 - 0.02*sqrt(12) =  0.0307180;  0.05 - 0.03*sqrt(12) = -0.0539230;  0.12 - 0.01*sqrt(12) = 0.0853590
  # RMSE = sqrt((0.0307180^2 + 0.0539230^2 + 0.0853590^2) / 3) = sqrt(0.0037125) = 0.0609301
  r     <- c(0.01, -0.02, 0.03, -0.01)
  sigma <- c(0.10, 0.05, 0.12, 0.20)
  expect_equal(forecast_rmse(sigma, r, target_months = 2:4), 0.060930137090783751, tolerance = tol)
  expect_equal(forecast_rmse(sigma, r, target_months = 2:4), 0.0609301, tolerance = 1e-6)
  expect_error(forecast_rmse(sigma, r, target_months = 1:4))       # month 1 has no forecast before it
  expect_error(forecast_rmse(c(NA, sigma[-1]), r, target_months = 2:4))   # NA forecast is not dropped silently
})

# ---- h) Position statistics: time in market, turnover per year, switches ---------------
test_that("position_stats: known answer", {
  # SYNTHETIC: positions 0, 0.04, 0.11, 0.41, 0.41, 0.42 (6 months)
  pos <- c(0, 0.04, 0.11, 0.41, 0.41, 0.42)
  tau <- c(0, 0.04, 0.07, 0.30, 0, 0.01)
  ps  <- position_stats(pos, tau, thresholds = c(0.02, 0.05, 0.10))
  expect_equal(ps$avg_position, 1.39 / 6, tolerance = tol)         # time in market
  expect_equal(ps$turnover_per_year, 0.42 * 12 / 6, tolerance = tol)   # = 0.84
  expect_equal(ps$switches, c(sw_2pp = 3, sw_5pp = 2, sw_10pp = 1))   # strictly more than the threshold
})

# ---- i) CANARY: the position held in month k does not know month k's return ---------
test_that("Canary: changing the return of month k does not change the position held in month k", {
  # The position in month k must be the signal from the end of month k-1 (RULE_CARD.md R4-R5).
  # A same-month position (h_k = w_k) would use r_k before it happened: this test must catch it.
  set.seed(20261206)
  n <- 60; k <- 30
  r  <- rnorm(n, 0.006, 0.035)                               # SYNTHETIC
  rf <- rep(0.002, n)                                        # SYNTHETIC
  rr <- rule_returns(r, rf, target_weight(vol_forecast_sd(r, window = 12)))

  r2 <- r
  r2[k] <- r[k] - 0.30                                       # SYNTHETIC: a crash in month k only
  rr2 <- rule_returns(r2, rf, target_weight(vol_forecast_sd(r2, window = 12)))

  expect_equal(rr2$position[1:k], rr$position[1:k], tolerance = tol)     # positions up to and including month k
  expect_equal(rr2$turnover[1:k], rr$turnover[1:k], tolerance = tol)
  expect_false(isTRUE(all.equal(rr2$position[k + 1], rr$position[k + 1])))   # the crash moves the NEXT month's position
})
