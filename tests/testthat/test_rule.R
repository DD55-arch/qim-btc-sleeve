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
