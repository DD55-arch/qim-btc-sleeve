# Known-answer tests for the historical calculator (R/calculator_fns.R; DECISIONS.md, "historical calculator").
# Every input below is SYNTHETIC. Hand values are worked out in the comments.

source(file.path("..", "..", "R", "core.R"), chdir = TRUE)
source(file.path("..", "..", "R", "calculator_fns.R"), chdir = TRUE)

test_that("calc_summary on a hand example: r = +10%, -20%, +5%, amount 1,000", {
  r <- c(0.10, -0.20, 0.05)                                   # SYNTHETIC
  m <- c("2020-01", "2020-02", "2020-03")
  s <- calc_summary(r, 1000, m, "2019-12")
  # Values: 1000 -> 1100 -> 880 -> 924.
  expect_equal(s$wealth_value, c(1000, 1100, 880, 924), tolerance = 1e-12)
  expect_equal(s$wealth_date, c("2019-12", m))
  expect_equal(s$start_value, 1000)
  expect_equal(s$end_value, 924, tolerance = 1e-12)
  expect_equal(s$gain, -76, tolerance = 1e-12)                 # 924 - 1000
  expect_equal(s$gain_pct, -0.076, tolerance = 1e-12)          # 924 / 1000 - 1
  expect_equal(s$cagr, 0.924^4 - 1, tolerance = 1e-12)        # 3 months: (0.924)^(12/3) - 1 = -0.271067
  expect_equal(s$cagr, -0.2710666, tolerance = 1e-7)
  expect_equal(s$vol_annual, sd(r) * sqrt(12), tolerance = 1e-12)
  # Worst fall: peak 1100 (Jan 2020) -> trough 880 (Feb 2020) = -20%, money 880 - 1100 = -220.
  expect_equal(s$mdd_pct, -0.20, tolerance = 1e-12)
  expect_equal(s$mdd_money, -220, tolerance = 1e-12)
  expect_equal(c(s$mdd_peak_month, s$mdd_trough_month), c("2020-01", "2020-02"))
  # Money change per month: +100, -220, +44 -> worst -220 in Feb 2020 (-20%).
  expect_equal(s$worst_month_money, -220, tolerance = 1e-12)
  expect_equal(s$worst_month_pct, -0.20, tolerance = 1e-12)
  expect_equal(s$worst_month_month, "2020-02")
  # 5% VaR, R quantile type 7 of (-0.20, 0.05, 0.10): h = (3 - 1) * 0.05 = 0.1 -> -0.20 + 0.1 * 0.25 = -0.175.
  expect_equal(s$var5_pct, -0.175, tolerance = 1e-12)
  expect_equal(s$var5_money, -175, tolerance = 1e-12)          # on the start amount
})

test_that("worst month in money can differ from the worst month in %; a peak at the start has the start month", {
  r <- c(-0.15, 1.00, -0.10)                                  # SYNTHETIC
  s <- calc_summary(r, 100, c("2021-01", "2021-02", "2021-03"), "2020-12")
  # Values 100 -> 85 -> 170 -> 153. Money change: -15, +85, -17 -> worst -17 in Mar 2021 (-10%),
  # although the worst % month is Jan 2021 (-15%).
  expect_equal(s$worst_month_money, -17, tolerance = 1e-12)
  expect_equal(s$worst_month_pct, -0.10, tolerance = 1e-12)
  expect_equal(s$worst_month_month, "2021-03")
  # Worst fall: peak 100 at the start (Dec 2020) -> trough 85 (Jan 2021): -15%, -15 (170 -> 153 is only -10%).
  expect_equal(s$mdd_pct, -0.15, tolerance = 1e-12)
  expect_equal(s$mdd_money, -15, tolerance = 1e-12)
  expect_equal(c(s$mdd_peak_month, s$mdd_trough_month), c("2020-12", "2021-01"))
})

test_that("amount scaling: 10x amount gives 10x every money value and the same % values", {
  r <- c(0.031, -0.052, 0.017, 0.008, -0.026, 0.044, -0.013)  # SYNTHETIC
  m <- sprintf("2022-%02d", 1:7)
  a <- calc_summary(r, 1000, m, "2021-12")
  b <- calc_summary(r, 10000, m, "2021-12")
  for (k in c("start_value", "end_value", "gain", "mdd_money", "worst_month_money", "var5_money")) {
    expect_equal(b[[k]], 10 * a[[k]], tolerance = 1e-14, info = k)
  }
  expect_equal(b$wealth_value, 10 * a$wealth_value, tolerance = 1e-14)
  for (k in c("gain_pct", "cagr", "vol_annual", "mdd_pct", "worst_month_pct", "var5_pct")) {
    expect_identical(b[[k]], a[[k]], info = k)
  }
})

test_that("calc_summary stops on bad input", {
  expect_error(calc_summary(c(0.01, NA), 1000, c("2020-01", "2020-02"), "2019-12"), "NA")
  expect_error(calc_summary(c(0.01, 0.02), 0, c("2020-01", "2020-02"), "2019-12"), "amount")
  expect_error(calc_summary(c(0.01, 0.02), 1000, "2020-01", "2019-12"), "months")
})
