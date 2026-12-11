# R/diagnostics_fns.R: pure functions for the POST-FREEZE descriptive diagnostics (DECISIONS.md).
# Numbers in, numbers out. Base R only (stats). Not used by the rule; R/core.R is unchanged.
# Tested in tests/testthat/test_diagnostics.R.

diag_check <- function(x, name = "x", min_len = 2) {
  if (!is.numeric(x)) stop(sprintf("'%s' must be numeric.", name), call. = FALSE)
  if (anyNA(x)) stop(sprintf("'%s' contains NA.", name), call. = FALSE)
  if (length(x) < min_len) stop(sprintf("'%s' needs at least %d values.", name, min_len), call. = FALSE)
  invisible(TRUE)
}

# Ljung-Box (1978): rho_k = sum_{t>k} (x_t - m)(x_{t-k} - m) / sum (x_t - m)^2,
# Q = n (n + 2) sum_{k=1..lag} rho_k^2 / (n - k); p-value from chi-square with `lag` df (no fitted model).
# Same definition as stats::Box.test(type = "Ljung-Box").
ljung_box <- function(x, lag) {
  diag_check(x, "x")
  n <- length(x)
  if (length(lag) != 1 || lag < 1 || lag != round(lag) || lag >= n) {
    stop("'lag' must be a whole number from 1 to length(x) - 1.", call. = FALSE)
  }
  d   <- x - mean(x)
  den <- sum(d^2)
  rho <- vapply(seq_len(lag), function(k) sum(d[(k + 1):n] * d[1:(n - k)]) / den, numeric(1))
  q   <- n * (n + 2) * sum(rho^2 / (n - seq_len(lag)))
  list(statistic = q, df = lag, p_value = pchisq(q, lag, lower.tail = FALSE), n = n)
}

# ARCH-LM (Engle 1982), as the team asked: regress r_t^2 on r_{t-1}^2 .. r_{t-lags}^2 with an intercept
# (squared returns, not demeaned). LM = n * R^2, n = number of regression rows = length(r) - lags;
# p-value from chi-square with `lags` df.
arch_lm <- function(r, lags = 6) {
  diag_check(r, "r")
  y <- r^2
  N <- length(y)
  if (length(lags) != 1 || lags < 1 || lags != round(lags) || N - lags < lags + 2) {
    stop("'lags' must be a whole number >= 1 with at least lags + 2 regression rows.", call. = FALSE)
  }
  X   <- sapply(seq_len(lags), function(k) y[(lags + 1 - k):(N - k)])
  yy  <- y[(lags + 1):N]
  r2  <- summary(lm(yy ~ X))$r.squared
  n   <- length(yy)
  lm_stat <- n * r2
  list(statistic = lm_stat, df = lags, p_value = pchisq(lm_stat, lags, lower.tail = FALSE),
       n = n, r_squared = r2)
}

# Rolling correlation over the last `window` months, ending at month t (uses months t-window+1 .. t only).
# NA for the first window - 1 months.
rolling_cor <- function(x, y, window = 24) {
  diag_check(x, "x"); diag_check(y, "y")
  if (length(x) != length(y)) stop("'x' and 'y' must have the same length.", call. = FALSE)
  if (length(window) != 1 || window < 3 || window != round(window)) {
    stop("'window' must be a whole number of months, at least 3.", call. = FALSE)
  }
  n   <- length(x)
  out <- rep(NA_real_, n)
  if (n >= window) for (t in window:n) out[t] <- cor(x[(t - window + 1):t], y[(t - window + 1):t])
  out
}

# Forecast quality: the forecast made at the end of month t (sigma_hat[t]) is judged against the size of the
# next month's return, annualised: a_{t+1} = |r_{t+1}| * sqrt(12). target_months are the months t+1.
# Returns correlation and RMSE of the forecast, and of a constant `naive` forecast (its correlation is NA).
forecast_quality <- function(sigma_hat, r, target_months, naive) {
  diag_check(r, "r")
  if (length(sigma_hat) != length(r)) stop("'sigma_hat' and 'r' must have the same length.", call. = FALSE)
  if (!is.numeric(target_months) || any(target_months != round(target_months)) ||
      any(target_months < 2) || any(target_months > length(r))) {
    stop("'target_months' must be month numbers from 2 to length(r).", call. = FALSE)
  }
  f <- sigma_hat[target_months - 1]
  if (anyNA(f)) stop("A judged month has no forecast before it (NA).", call. = FALSE)
  a <- abs(r[target_months]) * sqrt(12)
  list(n = length(a), corr = cor(f, a), rmse = sqrt(mean((f - a)^2)),
       corr_naive = NA_real_, rmse_naive = sqrt(mean((naive - a)^2)),
       mean_forecast = mean(f), mean_realised = mean(a))
}
