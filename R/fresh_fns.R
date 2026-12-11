# R/fresh_fns.R: functions for the FRESH-SERIES pipeline (Final project; DATA_CONTRACT.md).
# Reads one unseen price CSV, checks it (every finding is written to the log, nothing is fixed silently),
# converts it to month-end prices and applies the FROZEN rule from R/core.R (tag freeze-ga2).
# No internet, no database. Tested in tests/testthat/test_fresh.R. R/core.R is not changed.

# ---- log -------------------------------------------------------------------------------
# A log collects lines in memory; fresh_log_write() saves them. Lines start with a tag:
# [INFO] a fact; [CHECK] a data check and its result; [ACTION] what was done about a finding; [STOP] why the run stopped.
fresh_log <- function() {
  env <- new.env()
  env$lines <- character(0)
  env$add <- function(tag, ...) env$lines <- c(env$lines, sprintf("[%s] %s", tag, paste0(...)))
  env
}
fresh_log_write <- function(log, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeLines(log$lines, path)
}
# Stop the run: the reason goes into the log first, then the R error carries the same text.
fresh_stop <- function(log, ...) {
  msg <- paste0(...)
  log$add("STOP", msg)
  stop(msg, call. = FALSE)
}
# Show at most `k` items of a list in a log line.
show_some <- function(x, k = 10) {
  x <- as.character(x)
  if (length(x) <= k) paste(x, collapse = ", ") else paste0(paste(x[1:k], collapse = ", "), ", ... (", length(x), " in total)")
}

# ---- 1. read: find the date and price columns ----------------------------------------------
# Column names are compared after lower-casing and removing everything but letters and digits.
# Price column, first match wins: adj_close / adjusted close  >  price  >  close (logged: maybe not adjusted).
fresh_read <- function(path, log) {
  if (!file.exists(path)) fresh_stop(log, "File not found: ", path)
  first <- readLines(path, n = 1, warn = FALSE)
  if (length(first) == 0) fresh_stop(log, "The file is empty: ", path)
  sep <- if (grepl(";", first) && !grepl(",", first)) ";" else ","
  raw <- read.csv(path, sep = sep, colClasses = "character", check.names = FALSE, strip.white = TRUE,
                  na.strings = character(0))
  log$add("INFO", "File: ", path, " (", nrow(raw), " rows, separator '", sep, "', columns: ",
          paste(names(raw), collapse = ", "), ")")
  key <- gsub("[^a-z0-9]", "", tolower(names(raw)))
  d_col <- which(key == "date")
  if (length(d_col) != 1) fresh_stop(log, "Need exactly one column named 'date'. Columns found: ", paste(names(raw), collapse = ", "))
  p_col <- integer(0)
  for (cand in list(c("adjclose", "adjustedclose"), "price", "close")) {
    p_col <- which(key %in% cand)
    if (length(p_col) > 0) break
  }
  if (length(p_col) != 1) {
    fresh_stop(log, "Need one price column ('adj_close', 'adjusted close' or 'price'; 'close' as a last resort). Columns found: ",
               paste(names(raw), collapse = ", "))
  }
  log$add("INFO", "Date column: '", names(raw)[d_col], "'. Price column used: '", names(raw)[p_col], "'.")
  if (key[p_col] == "close") {
    log$add("CHECK", "Price type: only a plain 'close' column was found; it may not be adjusted for dividends and splits.")
  }
  if (nrow(raw) == 0) fresh_stop(log, "The file has a header but no data rows.")
  list(date_raw = raw[[d_col]], price_raw = raw[[p_col]], price_col = names(raw)[p_col])
}

# ---- 2. check: missing, non-numeric, non-positive, unsorted, duplicates, frequency, gaps ----
# Accepted date formats: YYYY-MM-DD or YYYY/MM/DD (a time after the date is ignored).
fresh_parse_dates <- function(x) {
  ok  <- grepl("^\\s*[0-9]{4}[-/][0-9]{2}[-/][0-9]{2}", x)
  out <- rep(as.Date(NA), length(x))
  s   <- gsub("/", "-", substr(trimws(x[ok]), 1, 10))
  out[ok] <- as.Date(s, format = "%Y-%m-%d")
  out
}

# Frequency from the median number of calendar days between observations.
fresh_frequency <- function(dates) {
  if (length(dates) < 3) return(list(freq = "unknown", median_gap = NA_real_))
  g <- median(as.numeric(diff(dates)))
  freq <- if (g <= 4) "daily" else if (g <= 10) "weekly" else if (g >= 20 && g <= 40) "monthly" else "unknown"
  list(freq = freq, median_gap = g)
}

# Returns a data frame (date, price), sorted, one row per date, with only valid prices, plus the frequency.
# Missing / non-numeric prices: row dropped and logged. Non-positive price: stop. Unsorted: sorted and logged.
# Duplicate dates with the same price: one copy kept, logged. Duplicate dates with different prices: stop
# (we cannot know which price is right). Bad dates: stop.
fresh_check <- function(date_raw, price_raw, log) {
  n <- length(date_raw)
  row_id <- seq_len(n) + 1                                 # file line number (line 1 = header)
  dates <- fresh_parse_dates(date_raw)

  bad_d <- which(is.na(dates))
  if (length(bad_d) > 0) {
    log$add("CHECK", "Dates: FOUND ", length(bad_d), " date(s) that are missing or not YYYY-MM-DD: line(s) ",
            show_some(row_id[bad_d]), " (values: ", show_some(sQuote(date_raw[bad_d], FALSE)), ").")
    fresh_stop(log, "Dates must be YYYY-MM-DD (or YYYY/MM/DD). Fix the file; we do not guess dates.")
  }
  log$add("CHECK", "Dates: all ", n, " dates read (", format(min(dates)), " to ", format(max(dates)), ").")

  p_txt  <- trimws(price_raw)
  is_mis <- p_txt == "" | toupper(p_txt) %in% c("NA", "NAN", "NULL", "N/A", "-", ".")
  price  <- suppressWarnings(as.numeric(p_txt))
  is_nn  <- !is_mis & is.na(price)
  if (any(is_mis)) {
    log$add("CHECK", "Missing values: FOUND ", sum(is_mis), " row(s) with no price, date(s) ",
            show_some(format(dates[is_mis])), ".")
    log$add("ACTION", "Rows with no price are dropped (no value is filled in). Month-end = last valid price in the month.")
  } else {
    log$add("CHECK", "Missing values: none.")
  }
  if (any(is_nn)) {
    log$add("CHECK", "Non-numeric prices: FOUND ", sum(is_nn), " row(s), date(s) ", show_some(format(dates[is_nn])),
            " (values: ", show_some(sQuote(p_txt[is_nn], FALSE)), ").")
    log$add("ACTION", "Non-numeric rows are dropped (no value is filled in).")
  } else {
    log$add("CHECK", "Non-numeric prices: none.")
  }

  is_np <- !is.na(price) & price <= 0
  if (any(is_np)) {
    log$add("CHECK", "Non-positive prices: FOUND ", sum(is_np), " row(s), date(s) ", show_some(format(dates[is_np])), ".")
    fresh_stop(log, "Prices must be positive. A zero or negative price cannot give a return. Fix the file.")
  }
  log$add("CHECK", "Non-positive prices: none.")

  if (is.unsorted(dates)) {
    n_back <- sum(diff(as.numeric(dates)) < 0)
    log$add("CHECK", "Unsorted dates: FOUND ", n_back, " place(s) where a date is earlier than the row before it.")
    log$add("ACTION", "Rows are sorted by date (prices are not changed).")
  } else {
    log$add("CHECK", "Unsorted dates: none (already in date order).")
  }

  dup_dates <- unique(dates[duplicated(dates)])
  keep <- !(is_mis | is_nn)
  df <- data.frame(date = dates[keep], price = price[keep])
  df <- df[order(df$date), , drop = FALSE]
  if (length(dup_dates) > 0) {
    log$add("CHECK", "Duplicate dates: FOUND ", length(dup_dates), " date(s) that appear more than once: ",
            show_some(format(sort(dup_dates))), ".")
    clash <- vapply(split(df$price, df$date), function(p) length(unique(p)) > 1, logical(1))
    if (any(clash)) {
      fresh_stop(log, "Duplicate date(s) with DIFFERENT prices: ", show_some(names(clash)[clash]),
                 ". We cannot know which price is right. Fix the file.")
    }
    log$add("ACTION", "Each duplicate has the same price in every copy; one copy is kept.")
    df <- df[!duplicated(df$date), , drop = FALSE]
  } else {
    log$add("CHECK", "Duplicate dates: none.")
  }
  rownames(df) <- NULL
  if (nrow(df) < 3) fresh_stop(log, "Fewer than 3 valid prices after the checks.")

  fq <- fresh_frequency(df$date)
  log$add("CHECK", "Frequency: ", fq$freq, " (median gap ", fq$median_gap, " calendar days, ", nrow(df), " valid prices).")
  if (fq$freq == "unknown") {
    fresh_stop(log, "Frequency not recognised (median gap ", fq$median_gap,
               " days). Accepted: daily, weekly or monthly prices.")
  }
  limit <- c(daily = 5, weekly = 10, monthly = 35)[[fq$freq]]
  gaps <- which(as.numeric(diff(df$date)) > limit)
  if (length(gaps) > 0) {
    log$add("CHECK", "Gaps: FOUND ", length(gaps), " gap(s) longer than ", limit, " days for ", fq$freq, " data: ",
            show_some(paste0(format(df$date[gaps]), " -> ", format(df$date[gaps + 1]))), ".")
    log$add("ACTION", "Gaps are not filled. A gap inside a month is harmless; a whole missing month stops the run below.")
  } else {
    log$add("CHECK", "Gaps: none longer than ", limit, " days for ", fq$freq, " data.")
  }
  list(data = df, freq = fq$freq)
}

# ---- 3. month-end prices ---------------------------------------------------------------------
# Month-end price = last valid price in each calendar month. The last month is dropped if it looks unfinished:
# daily data whose last date + 3 days is still in the same month, or weekly data whose last date + 7 days is.
# A calendar month with no price inside the window stops the run (a return would span two months).
fresh_month_end <- function(df, freq, log) {
  ym  <- format(df$date, "%Y-%m")
  last_in_month <- !duplicated(ym, fromLast = TRUE)
  me  <- data.frame(month = ym[last_in_month], date = df$date[last_in_month], price = df$price[last_in_month])
  last_d <- me$date[nrow(me)]
  look <- c(daily = 3, weekly = 7, monthly = 0)[[freq]]
  if (look > 0 && format(last_d + look, "%Y-%m") == me$month[nrow(me)]) {
    log$add("CHECK", "Last month: ", me$month[nrow(me)], " looks unfinished (last ", freq, " price on ", format(last_d), ").")
    log$add("ACTION", "Month ", me$month[nrow(me)], " is dropped.")
    me <- me[-nrow(me), , drop = FALSE]
  } else {
    log$add("CHECK", "Last month: ", me$month[nrow(me)], " taken as complete (last price on ", format(last_d), ").")
  }
  if (nrow(me) >= 2) {
    all_m <- format(seq(as.Date(paste0(me$month[1], "-01")), as.Date(paste0(me$month[nrow(me)], "-01")), by = "month"), "%Y-%m")
    miss <- setdiff(all_m, me$month)
    if (length(miss) > 0) {
      log$add("CHECK", "Missing months: FOUND ", length(miss), " calendar month(s) with no price: ", show_some(miss), ".")
      fresh_stop(log, "A whole month has no price, so a monthly return cannot be computed. We do not fill it in.")
    }
    log$add("CHECK", "Missing months: none.")
  }
  if (freq == "monthly") {
    log$add("INFO", "Monthly data: each price is taken as the month-end price of its calendar month.")
  }
  rownames(me) <- NULL
  me
}

# ---- 4. risk-free returns per month ------------------------------------------------------------
# rf_prices: month-end prices of a cash-like fund (data frame month, price), or NULL.
# Months with an rf return keep it; other months get rf = 0, and this is logged.
fresh_rf <- function(months, rf_me, log, label) {
  rf <- rep(0, length(months))
  if (!is.null(rf_me) && nrow(rf_me) >= 2) {
    r_rf <- setNames(rf_me$price[-1] / rf_me$price[-nrow(rf_me)] - 1, rf_me$month[-1])
    # a month's rf return needs the calendar month just before it in the rf series (no return across a gap)
    prev_m  <- vapply(names(r_rf), function(m) format(seq(as.Date(paste0(m, "-01")), by = "-1 month", length.out = 2)[2], "%Y-%m"), "")
    r_rf    <- r_rf[prev_m == rf_me$month[-nrow(rf_me)]]
    hit <- months %in% names(r_rf)
    rf[hit] <- r_rf[months[hit]]
    miss <- months[!hit]
    log$add("INFO", "Risk-free: ", label, " monthly returns for ", sum(hit), " of ", length(months), " months.")
    if (length(miss) > 0) {
      log$add("CHECK", "Risk-free: ", length(miss), " month(s) not covered by ", label, ": ", show_some(miss), ".")
      log$add("ACTION", "rf = 0 in those months.")
    }
  } else {
    log$add("CHECK", "Risk-free: no usable risk-free series.")
    log$add("ACTION", "rf = 0 in every month. Sharpe ratios are then mean(r) / sd(r).")
  }
  rf
}

# ---- 5. frozen rule on one series ----------------------------------------------------------------
# r: monthly returns of the series (fully invested = buy-and-hold); rf: monthly cash returns.
# Frozen settings (R/core.R, evidence/evidence.json): sigma_hat = SD of the last `window` returns * sqrt(12);
# w = min(cap, target / sigma_hat); position in month t+1 = w_t; cash = rf; cost per unit of turnover.
# Evaluated months: from the first month that holds a position from a signal (month window + 1) to the end,
# the same months for the rule and buy-and-hold.
fresh_rule <- function(r, rf, s) {
  sigma_hat <- vol_forecast_sd(r, s$window)
  w   <- target_weight(sigma_hat, s$target, s$cap)
  net <- rule_returns(r, rf, w, cost = s$cost, w0 = s$w0)
  gro <- rule_returns(r, rf, w, cost = 0, w0 = s$w0)
  data.frame(r = r, rf = rf, sigma_hat = sigma_hat, signal_w = w, position = net$position,
             turnover = net$turnover, gross = gro$gross, net = net$net,
             evaluated = seq_along(r) >= s$window + 1)
}

# ---- 6. E1 table ---------------------------------------------------------------------------------
fresh_perf <- function(x, rf, months) {
  s  <- sharpe_se_lo(x, rf)
  wm <- which.min(x)
  data.frame(cagr = cagr(x), vol = vol_annual(x), sharpe = s$sharpe_annual, sharpe_se = s$se_annual,
             mdd = max_drawdown(x)$max_drawdown, worst_month = x[wm], worst_month_date = months[wm],
             var_5 = var_hist(x, 0.05))
}
fresh_e1 <- function(tab, months, s) {
  i  <- which(tab$evaluated)
  m  <- months[i]
  rf <- tab$rf[i]
  bh <- tab$r[i]
  out <- list()
  for (nm in c("Rule SD-12 net 0.1%", "Rule SD-12 gross", "Buy-and-hold")) {
    x <- switch(nm, "Rule SD-12 net 0.1%" = tab$net[i], "Rule SD-12 gross" = tab$gross[i], "Buy-and-hold" = bh)
    p <- fresh_perf(x, rf, m)
    if (nm == "Buy-and-hold") {
      d <- list(diff = NA_real_, lower = NA_real_, upper = NA_real_)
      pos <- 1; turn <- 0
    } else {
      d <- sharpe_diff_boot(x, bh, rf, block = s$block, B = s$B, seed = s$seed)
      ps <- position_stats(tab$position[i], tab$turnover[i], 0.05)
      pos <- ps$avg_position; turn <- ps$turnover_per_year
    }
    out[[nm]] <- data.frame(series = nm, n = length(i), window_start = m[1], window_end = m[length(m)], p,
                            avg_position = pos, turnover_per_year = turn,
                            sharpe_diff_vs_bh = d$diff, diff_ci_lower = d$lower, diff_ci_upper = d$upper,
                            check.names = FALSE)
  }
  out <- do.call(rbind, out)
  rownames(out) <- NULL
  out
}
