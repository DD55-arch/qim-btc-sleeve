# R/core.R: pure functions only (AGENTS.md section 3.3).
# Numbers in, numbers out. No internet, no database, no API code.
# Returns are SIMPLE monthly returns unless the function says log.
# Methodology follows Mukherji (2022), equations 1-4.

# ---- input checks -----------------------------------------------------------

# Stop with a clear message if x is not a numeric vector without NA.
check_num <- function(x, name = "x", min_len = 1) {
  if (!is.numeric(x)) stop(sprintf("'%s' must be numeric.", name), call. = FALSE)
  if (anyNA(x)) stop(sprintf("'%s' contains NA; align the data in data.R first.", name), call. = FALSE)
  if (length(x) < min_len) {
    stop(sprintf("'%s' needs at least %d values, got %d.", name, min_len, length(x)), call. = FALSE)
  }
  invisible(TRUE)
}

# Stop if two vectors differ in length.
check_same_length <- function(x, y, nx = "x", ny = "y") {
  if (length(x) != length(y)) {
    stop(sprintf("'%s' and '%s' must have the same length (%d vs %d).",
                 nx, ny, length(x), length(y)), call. = FALSE)
  }
  invisible(TRUE)
}

# Stop if dates are given with the wrong length.
check_dates <- function(dates, n) {
  if (!is.null(dates) && length(dates) != n) {
    stop(sprintf("'dates' must have one entry per return (%d), got %d.", n, length(dates)), call. = FALSE)
  }
  invisible(TRUE)
}

# ---- returns ----------------------------------------------------------------

# r_t = P_t / P_{t-1} - 1. The first month has no return and is dropped.
simple_returns <- function(p) {
  check_num(p, "p", min_len = 2)
  if (any(p <= 0)) stop("'p' must be positive prices.", call. = FALSE)
  p[-1] / p[-length(p)] - 1
}

# ln(P_t / P_{t-1}). Used ONLY for correlations (Mukherji Table 3).
log_returns <- function(p) {
  check_num(p, "p", min_len = 2)
  if (any(p <= 0)) stop("'p' must be positive prices.", call. = FALSE)
  log(p[-1] / p[-length(p)])
}

# Annual yield y -> monthly rate (1 + y)^(1/12) - 1. Cross-check for the SHV risk-free.
rf_from_annual_yield <- function(y) {
  check_num(y, "y")
  (1 + y)^(1 / 12) - 1
}

# USD returns -> KZT returns with the official USD/KZT rate (tenge per dollar):
# r_kzt,t = (1 + r_usd,t) * (fx_t / fx_{t-1}) - 1.
# fx has one more value than r_usd: fx_0 is the rate on the month-end before the first return.
to_kzt_returns <- function(r_usd, fx) {
  check_num(r_usd, "r_usd")
  check_num(fx, "fx", min_len = 2)
  if (length(fx) != length(r_usd) + 1) {
    stop(sprintf("'fx' must have length(r_usd) + 1 values (%d), got %d.",
                 length(r_usd) + 1, length(fx)), call. = FALSE)
  }
  if (any(fx <= 0)) stop("'fx' must be positive exchange rates.", call. = FALSE)
  (1 + r_usd) * (fx[-1] / fx[-length(fx)]) - 1
}

# ---- growth and return summaries ---------------------------------------------

# V_0 = start, V_t = V_{t-1} * (1 + r_t). Length n + 1 (includes the starting value).
growth_index <- function(r, start = 1) {
  check_num(r, "r")
  check_num(start, "start")
  c(start, start * cumprod(1 + r))
}

# Compound annual growth rate: prod(1 + r)^(12 / n) - 1.
cagr <- function(r) {
  check_num(r, "r")
  prod(1 + r)^(12 / length(r)) - 1
}

# Arithmetic annual mean: mean(r) * 12.
ann_mean <- function(r) {
  check_num(r, "r")
  mean(r) * 12
}

# ---- volatility -------------------------------------------------------------

# Sample standard deviation of monthly returns (divides by n - 1).
vol_monthly <- function(r) {
  check_num(r, "r", min_len = 2)
  sd(r)
}

# Annualised volatility: sd(r) * sqrt(12).
vol_annual <- function(r) {
  vol_monthly(r) * sqrt(12)
}

# ---- drawdown ---------------------------------------------------------------

# Maximum drawdown on the growth index INCLUDING the starting value 1.
# DD_t = V_t / max(V_0..V_t) - 1; max drawdown = min(DD_t), a negative number (0 if never below a peak).
# Index positions: 0 = the starting value, t = after return t. Dates (optional) belong to returns 1..n,
# so a peak at the starting value has peak_date NA.
max_drawdown <- function(r, dates = NULL) {
  check_num(r, "r")
  check_dates(dates, length(r))
  v    <- growth_index(r)
  peak <- cummax(v)
  dd   <- v / peak - 1

  trough_pos <- which.min(dd)                    # position in v (1 = starting value)
  peak_pos   <- which.max(v[seq_len(trough_pos)])
  after      <- seq_along(v) > trough_pos & v >= v[peak_pos]
  recov_pos  <- if (any(after)) which(after)[1] else NA_integer_

  date_at <- function(pos) {
    if (is.null(dates)) return(NA)
    if (is.na(pos) || pos == 1) return(dates[NA_integer_])   # NA of the same date class
    dates[pos - 1]
  }

  list(
    max_drawdown    = min(dd),
    peak_index      = peak_pos - 1,
    trough_index    = trough_pos - 1,
    recovery_index  = recov_pos - 1,
    peak_value      = v[peak_pos],
    trough_value    = v[trough_pos],
    peak_date       = date_at(peak_pos),
    trough_date     = date_at(trough_pos),
    recovery_date   = date_at(recov_pos),
    drawdown_series = dd[-1]                     # DD_t for t = 1..n, one per return
  )
}

# Worst single month: min(r) and its date.
worst_month <- function(r, dates = NULL) {
  check_num(r, "r")
  check_dates(dates, length(r))
  i <- which.min(r)
  list(worst_month = r[i], index = i, date = if (is.null(dates)) NA else dates[i])
}

# ---- correlation --------------------------------------------------------------

# Pearson correlation of two vectors. Feed it LOG returns (Mukherji Table 3).
correlation <- function(x, y) {
  check_num(x, "x", min_len = 2)
  check_num(y, "y", min_len = 2)
  check_same_length(x, y, "x", "y")
  cor(x, y)
}

# Correlation matrix of a returns table (one column per asset). Feed it LOG returns.
correlation_matrix <- function(R) {
  R <- as.data.frame(R)
  for (nm in names(R)) check_num(R[[nm]], nm, min_len = 2)
  cor(as.matrix(R))
}

# ---- risk-adjusted ratios (Mukherji eq. 2-4) ----------------------------------

# Sharpe = mean(r - rf) / sd(r). Mukherji divides by the SD of RETURNS, not of excess returns.
# annualise = TRUE multiplies the monthly ratio by sqrt(12).
sharpe <- function(r, rf, annualise = FALSE) {
  check_num(r, "r", min_len = 2)
  check_num(rf, "rf")
  check_same_length(r, rf, "r", "rf")
  s <- mean(r - rf) / sd(r)
  if (annualise) s * sqrt(12) else s
}

# Downside deviation below rf: sqrt(sum(min(r - rf, 0)^2) / n). Full n, zeros kept.
downside_dev <- function(r, rf) {
  check_num(r, "r")
  check_num(rf, "rf")
  check_same_length(r, rf, "r", "rf")
  sqrt(sum(pmin(r - rf, 0)^2) / length(r))
}

# Sortino = mean(r - rf) / downside_dev(r, rf).
sortino <- function(r, rf, annualise = FALSE) {
  s <- mean(r - rf) / downside_dev(r, rf)
  if (annualise) s * sqrt(12) else s
}

# Upside potential ratio = (sum(max(r - rf, 0)) / n) / downside_dev(r, rf).
upside_potential <- function(r, rf) {
  dd <- downside_dev(r, rf)
  (sum(pmax(r - rf, 0)) / length(r)) / dd
}

# ---- distribution (Mukherji eq. 1) ----------------------------------------------

# Population central moment m_k = mean((r - mean(r))^k).
central_moment <- function(r, k) {
  mean((r - mean(r))^k)
}

# Population skewness: m3 / m2^(3/2).
skewness <- function(r) {
  check_num(r, "r", min_len = 2)
  central_moment(r, 3) / central_moment(r, 2)^(3 / 2)
}

# Population excess kurtosis: m4 / m2^2 - 3.
excess_kurtosis <- function(r) {
  check_num(r, "r", min_len = 2)
  central_moment(r, 4) / central_moment(r, 2)^2 - 3
}

# Jarque-Bera: JB = n / 6 * (S^2 + EK^2 / 4); p-value from chi-square with 2 degrees of freedom.
jarque_bera <- function(r) {
  check_num(r, "r", min_len = 2)
  n  <- length(r)
  jb <- n / 6 * (skewness(r)^2 + excess_kurtosis(r)^2 / 4)
  list(statistic = jb, p_value = pchisq(jb, df = 2, lower.tail = FALSE), n = n)
}

# ---- beta -------------------------------------------------------------------

# Beta = cov(r, r_m) / var(r_m), with its OLS standard error from lm(r ~ r_m).
# The SE is computed from the lm residuals: sqrt(RSS / (n - 2)) / sqrt(sum((r_m - mean(r_m))^2)).
beta <- function(r, r_m) {
  check_num(r, "r", min_len = 3)
  check_num(r_m, "r_m", min_len = 3)
  check_same_length(r, r_m, "r", "r_m")
  b   <- cov(r, r_m) / var(r_m)
  fit <- lm(r ~ r_m)
  n   <- length(r)
  s   <- sqrt(sum(residuals(fit)^2) / (n - 2))
  se  <- s / sqrt(sum((r_m - mean(r_m))^2))
  list(beta = b, se = se)
}

# ---- portfolios -------------------------------------------------------------

# 60/40 plus a BTC sleeve, keeping the 60:40 proportion of the rest (Mukherji Table 7).
weights_60_40 <- function(w_btc) {
  check_num(w_btc, "w_btc")
  if (length(w_btc) != 1) stop("'w_btc' must be a single number.", call. = FALSE)
  if (w_btc < 0 || w_btc > 0.10 + 1e-12) {
    stop(sprintf("'w_btc' must be between 0 and 0.10, got %s.", w_btc), call. = FALSE)
  }
  c(SPY = 0.6 * (1 - w_btc), BOND = 0.4 * (1 - w_btc), BTC = w_btc)
}

# Portfolio simple returns from a returns table R (one column per asset, named as in w).
# "monthly": r_p,t = sum(w_i * r_i,t), weights reset every month.
# "none":    buy-and-hold; each sleeve grows with its own returns, never traded.
portfolio_returns <- function(R, w, rebalance = c("monthly", "none")) {
  rebalance <- match.arg(rebalance)
  R <- as.data.frame(R)
  check_num(w, "w")
  if (is.null(names(w))) stop("'w' must be a named vector.", call. = FALSE)
  if (abs(sum(w) - 1) > 1e-9) stop(sprintf("Weights must sum to 1, got %s.", sum(w)), call. = FALSE)
  missing <- setdiff(names(w), names(R))
  if (length(missing) > 0) {
    stop(sprintf("Returns table has no column for: %s.", paste(missing, collapse = ", ")), call. = FALSE)
  }
  for (nm in names(w)) check_num(R[[nm]], nm)
  M <- as.matrix(R[, names(w), drop = FALSE])

  if (rebalance == "monthly") {
    return(as.vector(M %*% w))
  }
  # Buy-and-hold: sleeve values V_i,t = w_i * prod(1 + r_i,1..t).
  sleeves <- sweep(apply(1 + M, 2, cumprod), 2, w, `*`)
  if (is.null(dim(sleeves))) sleeves <- matrix(sleeves, nrow = 1)
  total <- c(1, rowSums(sleeves))
  total[-1] / total[-length(total)] - 1
}

# Every metric for one return series (internal helper for sweep_btc).
portfolio_metrics <- function(r, rf, r_spy) {
  jb <- jarque_bera(r)
  b  <- beta(r, r_spy)
  list(
    cagr             = cagr(r),
    ann_mean         = ann_mean(r),
    vol_monthly      = vol_monthly(r),
    vol_annual       = vol_annual(r),
    max_drawdown     = max_drawdown(r)$max_drawdown,
    worst_month      = worst_month(r)$worst_month,
    sharpe           = sharpe(r, rf),
    sharpe_ann       = sharpe(r, rf, annualise = TRUE),
    sortino          = sortino(r, rf),
    sortino_ann      = sortino(r, rf, annualise = TRUE),
    upside_potential = upside_potential(r, rf),
    skewness         = skewness(r),
    excess_kurtosis  = excess_kurtosis(r),
    jarque_bera      = jb$statistic,
    jb_p_value       = jb$p_value,
    beta_spy         = b$beta,
    beta_spy_se      = b$se
  )
}

# One row per BTC weight with every metric, plus deltas versus w_btc = 0 (plain 60/40).
# R needs columns SPY, BOND, BTC (simple monthly returns); rf is the monthly risk-free return.
sweep_btc <- function(R, rf, grid = seq(0, 0.10, 0.01), rebalance = c("monthly", "none")) {
  rebalance <- match.arg(rebalance)
  R <- as.data.frame(R)
  check_num(rf, "rf")
  check_same_length(R$SPY, rf, "R$SPY", "rf")
  check_num(grid, "grid")

  base <- portfolio_metrics(portfolio_returns(R, weights_60_40(0), rebalance), rf, R$SPY)
  rows <- lapply(grid, function(w_btc) {
    m <- portfolio_metrics(portfolio_returns(R, weights_60_40(w_btc), rebalance), rf, R$SPY)
    d <- Map(`-`, m, base)
    names(d) <- paste0("d_", names(d))
    as.data.frame(c(list(w_btc = w_btc), m, d))
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

# ---- GA2: volatility-targeting rule (RULE_CARD.md R3-R5) ----------------------------
# Timing: the signal w_t uses returns up to and including month t only (no look-ahead).
# The position held in month t+1 is w_t; its return is earned in month t+1.

# Volatility forecast at the end of each month t: sd(r_{t-window+1} .. r_t) * sqrt(12).
# Sample SD (n - 1), as vol_annual. NA for the first window - 1 months (not enough history).
vol_forecast_sd <- function(r, window = 12) {
  check_num(r, "r")
  if (length(window) != 1 || !is.numeric(window) || window < 2 || window != round(window)) {
    stop("'window' must be a whole number of months, at least 2.", call. = FALSE)
  }
  n   <- length(r)
  out <- rep(NA_real_, n)
  if (n >= window) {
    for (t in window:n) out[t] <- sd(r[(t - window + 1):t]) * sqrt(12)
  }
  out
}

# EWMA volatility forecast at the end of each month t (team decisions, DECISIONS.md: lambda 0.90, mean 0).
# Start at the end of the first full window: s2 = mean(r^2) over that window.
# Then s2_t = lambda * s2_{t-1} + (1 - lambda) * r_t^2. Annual sigma_hat = sqrt(12 * s2_t).
# NA for the first window - 1 months (no value before the first full window).
vol_forecast_ewma <- function(r, lambda = 0.90, window = 12) {
  check_num(r, "r")
  if (length(lambda) != 1 || !is.numeric(lambda) || is.na(lambda) || lambda <= 0 || lambda >= 1) {
    stop("'lambda' must be one number strictly between 0 and 1.", call. = FALSE)
  }
  if (length(window) != 1 || !is.numeric(window) || window < 1 || window != round(window)) {
    stop("'window' must be a whole number of months, at least 1.", call. = FALSE)
  }
  n   <- length(r)
  out <- rep(NA_real_, n)
  if (n < window) return(out)
  s2 <- mean(r[1:window]^2)
  out[window] <- sqrt(12 * s2)
  if (n > window) {
    for (t in (window + 1):n) {
      s2     <- lambda * s2 + (1 - lambda) * r[t]^2
      out[t] <- sqrt(12 * s2)
    }
  }
  out
}

# Share of money in the risky portfolio: w = min(cap, target / sigma_hat). NA stays NA (no signal yet).
# sigma_hat = 0 gives target / 0 = Inf, so w = cap.
target_weight <- function(sigma_hat, target = 0.10, cap = 1) {
  if (!is.numeric(sigma_hat)) stop("'sigma_hat' must be numeric.", call. = FALSE)
  ok <- sigma_hat[!is.na(sigma_hat)]
  if (any(ok < 0)) stop("'sigma_hat' must not be negative.", call. = FALSE)
  if (length(target) != 1 || !is.numeric(target) || is.na(target) || target <= 0) {
    stop("'target' must be one positive number.", call. = FALSE)
  }
  if (length(cap) != 1 || !is.numeric(cap) || is.na(cap) || cap <= 0 || cap > 1) {
    stop("'cap' must be one number in (0, 1] (no leverage).", call. = FALSE)
  }
  pmin(cap, target / sigma_hat)
}

# Rule returns month by month (RULE_CARD.md R4-R5).
# w[t] is the signal at the end of month t; leading NA = no signal yet.
# Position held in month t: h_t = w[t-1]; before the first signal (and in month 1) h = w0.
# gross_t    = h_t * port_r_t + (1 - h_t) * rf_r_t       (rest of the money in SHV)
# turnover_t = |h_t - h_{t-1}|, with h_0 = w0             (charged in the month the position changes)
# net_t      = gross_t - cost * turnover_t
rule_returns <- function(port_r, rf_r, w, cost = 0, w0 = 0) {
  check_num(port_r, "port_r")
  check_num(rf_r, "rf_r")
  check_same_length(port_r, rf_r, "port_r", "rf_r")
  if (!is.numeric(w) && !all(is.na(w))) stop("'w' must be numeric.", call. = FALSE)
  check_same_length(port_r, w, "port_r", "w")
  first <- which(!is.na(w))[1]
  if (!is.na(first) && any(is.na(w[first:length(w)]))) {
    stop("'w' may have NA only before the first signal.", call. = FALSE)
  }
  if (any(w[!is.na(w)] < 0 | w[!is.na(w)] > 1)) stop("'w' must be between 0 and 1.", call. = FALSE)
  if (length(cost) != 1 || !is.numeric(cost) || is.na(cost) || cost < 0) {
    stop("'cost' must be one number >= 0.", call. = FALSE)
  }
  if (length(w0) != 1 || !is.numeric(w0) || is.na(w0) || w0 < 0 || w0 > 1) {
    stop("'w0' must be one number between 0 and 1.", call. = FALSE)
  }

  signal   <- ifelse(is.na(w), w0, w)
  position <- c(w0, signal[-length(signal)])          # h_t = w_{t-1}
  turnover <- abs(position - c(w0, position[-length(position)]))
  gross    <- position * port_r + (1 - position) * rf_r
  data.frame(position = position, gross = gross, turnover = turnover,
             cost = cost * turnover, net = gross - cost * turnover)
}

# ---- GA2: evidence (E1 Sharpe SE, E2 bootstrap, E5 break-even cost, E8 VaR) ---------

# E1. Sharpe ratio and its standard error, Lo (2002), iid returns (team hand sheet "Evidence checks"):
# SR_m = mean(r - rf) / sd(r), the GA1 sharpe() (Mukherji 2022; team decision 4 Dec 2026, DECISIONS.md);
# SR_annual = SR_m * sqrt(12); SE(SR_annual) = sqrt(12) * sqrt((1 + SR_m^2 / 2) / n).
sharpe_se_lo <- function(r, rf) {
  check_num(r, "r", min_len = 2)
  check_num(rf, "rf")
  check_same_length(r, rf, "r", "rf")
  sr_m <- sharpe(r, rf)
  n    <- length(r)
  list(sharpe_monthly = sr_m,
       sharpe_annual  = sr_m * sqrt(12),
       se_annual      = sqrt(12) * sqrt((1 + sr_m^2 / 2) / n),
       n              = n)
}

# E8. Historical Value-at-Risk: the p-th percentile of monthly returns, R quantile type 7
# (= Excel PERCENTILE.INC). Reported as a return, so a loss is a negative number.
var_hist <- function(r, p = 0.05) {
  check_num(r, "r")
  if (length(p) != 1 || !is.numeric(p) || is.na(p) || p <= 0 || p >= 1) {
    stop("'p' must be one number strictly between 0 and 1.", call. = FALSE)
  }
  unname(quantile(r, probs = p, type = 7))
}

# E2. Paired circular block bootstrap of the annual Sharpe difference (rule - bench), GA1 sharpe().
# Each replicate draws ceiling(n / block) random start months; each block takes `block` consecutive
# months, wrapping from the last month to the first; the series is cut to n months. The SAME months
# are used for rule, bench and rf. Interval = 2.5% and 97.5% percentiles of the B differences (type 7).
# The point estimate is the difference on the full, original sample. The caller's random numbers are
# left as they were (the seed is set only inside this function).
sharpe_diff_boot <- function(r_rule, r_bench, rf, block = 6, B = 2000, seed = 20261204) {
  check_num(r_rule, "r_rule", min_len = 2)
  check_num(r_bench, "r_bench")
  check_num(rf, "rf")
  check_same_length(r_rule, r_bench, "r_rule", "r_bench")
  check_same_length(r_rule, rf, "r_rule", "rf")
  n <- length(r_rule)
  if (length(block) != 1 || !is.numeric(block) || block < 1 || block != round(block) || block > n) {
    stop("'block' must be a whole number between 1 and the number of months.", call. = FALSE)
  }
  if (length(B) != 1 || !is.numeric(B) || B < 1 || B != round(B)) {
    stop("'B' must be a whole number, at least 1.", call. = FALSE)
  }

  had_seed <- exists(".Random.seed", envir = globalenv(), inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = globalenv(), inherits = FALSE)
  on.exit({
    if (had_seed) assign(".Random.seed", old_seed, envir = globalenv())
    else if (exists(".Random.seed", envir = globalenv(), inherits = FALSE)) rm(".Random.seed", envir = globalenv())
  }, add = TRUE)
  set.seed(seed)

  diff_of <- function(i) {
    sharpe(r_rule[i], rf[i], annualise = TRUE) - sharpe(r_bench[i], rf[i], annualise = TRUE)
  }
  n_blocks <- ceiling(n / block)
  boot <- vapply(seq_len(B), function(b) {
    starts <- sample.int(n, n_blocks, replace = TRUE)
    idx    <- as.vector(outer(0:(block - 1), starts, function(k, s) (s - 1 + k) %% n + 1))[seq_len(n)]
    diff_of(idx)
  }, numeric(1))

  ci <- unname(quantile(boot, probs = c(0.025, 0.975), type = 7))
  list(diff = diff_of(seq_len(n)), lower = ci[1], upper = ci[2], B = B, block = block, seed = seed)
}

# E5. Break-even cost: the cost per unit of turnover c* at which
# sharpe(gross - c * turnover) - sharpe(bench) (both annual, GA1 sharpe()) falls to zero.
# The benchmark pays no cost (it never changes position). Search: steps of `step` from 0 to c_max,
# then uniroot() inside the first step where the difference turns negative.
# NA if the rule is not better even at c = 0; Inf if it is still better at c_max.
break_even_cost <- function(gross, turnover, r_bench, rf, c_max = 0.05, step = 0.0005) {
  check_num(gross, "gross", min_len = 2)
  check_num(turnover, "turnover")
  check_num(r_bench, "r_bench")
  check_num(rf, "rf")
  check_same_length(gross, turnover, "gross", "turnover")
  check_same_length(gross, r_bench, "gross", "r_bench")
  check_same_length(gross, rf, "gross", "rf")
  if (any(turnover < 0)) stop("'turnover' must not be negative.", call. = FALSE)
  if (length(c_max) != 1 || !is.numeric(c_max) || is.na(c_max) || c_max <= 0) {
    stop("'c_max' must be one positive number.", call. = FALSE)
  }
  if (length(step) != 1 || !is.numeric(step) || is.na(step) || step <= 0 || step > c_max) {
    stop("'step' must be one positive number no larger than 'c_max'.", call. = FALSE)
  }

  bench_sr <- sharpe(r_bench, rf, annualise = TRUE)
  gap <- function(c) sharpe(gross - c * turnover, rf, annualise = TRUE) - bench_sr
  if (gap(0) <= 0) return(NA_real_)

  grid <- unique(c(seq(0, c_max, by = step), c_max))
  vals <- vapply(grid, gap, numeric(1))
  j <- which(vals <= 0)[1]
  if (is.na(j)) return(Inf)
  if (vals[j] == 0) return(grid[j])
  uniroot(gap, lower = grid[j - 1], upper = grid[j], tol = 1e-14)$root
}

# R7. Forecast accuracy: RMSE of the forecast made at the end of month t against the size of the
# next month's return, annualised: e_t = sigma_hat_t - |r_{t+1}| * sqrt(12).
# target_months = the months t+1 being judged (each needs a forecast at t = month - 1, not NA).
forecast_rmse <- function(sigma_hat, r, target_months) {
  check_num(r, "r")
  check_same_length(sigma_hat, r, "sigma_hat", "r")
  if (!is.numeric(target_months) || length(target_months) < 1 || any(target_months != round(target_months)) ||
      any(target_months < 2) || any(target_months > length(r))) {
    stop("'target_months' must be month numbers from 2 to length(r).", call. = FALSE)
  }
  f <- sigma_hat[target_months - 1]
  if (any(is.na(f))) stop("A judged month has no forecast before it (NA): choose later months.", call. = FALSE)
  e <- f - abs(r[target_months]) * sqrt(12)
  sqrt(mean(e^2))
}

# Position statistics: time in market = mean(position); turnover per year = sum(turnover) * 12 / n;
# switches = number of months whose turnover is strictly above each threshold.
position_stats <- function(position, turnover, thresholds = c(0.02, 0.05, 0.10)) {
  check_num(position, "position")
  check_num(turnover, "turnover")
  check_same_length(position, turnover, "position", "turnover")
  check_num(thresholds, "thresholds")
  sw <- vapply(thresholds, function(h) sum(turnover > h), numeric(1))
  names(sw) <- paste0("sw_", round(thresholds * 100), "pp")
  list(avg_position      = mean(position),
       turnover_per_year = sum(turnover) * 12 / length(turnover),
       switches          = sw)
}

# E7. Expected best annual Sharpe among N rules with no skill (pure noise), Bailey & Lopez de Prado (2014):
# E[max SR] = SE * ((1 - g) * qnorm(1 - 1/N) + g * qnorm(1 - 1/(N * e))), g = Euler-Mascheroni constant.
# From the paper, not the course slides (DECISIONS.md).
expected_max_sharpe <- function(N, se = 1) {
  if (length(N) != 1 || !is.numeric(N) || is.na(N) || N < 2) stop("'N' must be one number, at least 2.", call. = FALSE)
  check_num(se, "se")
  g <- 0.5772157
  se * ((1 - g) * qnorm(1 - 1 / N) + g * qnorm(1 - 1 / (N * exp(1))))
}
