# R/api.R: plumber API (AGENTS.md section 5.1).
# Reads the database built by data.R and calls the pure functions in core.R.
# No formulas live here: every number comes from a core.R function; this file only selects
# the window, packs results into JSON and formats the headline sentence.

# plumber parses this file with the working directory set to R/, so the project root is "..".
QIM_ROOT <- Sys.getenv("QIM_ROOT", unset = normalizePath(".."))
source(file.path(QIM_ROOT, "R", "core.R"))
source(file.path(QIM_ROOT, "R", "calculator_fns.R"))
local({ old <- setwd(QIM_ROOT); on.exit(setwd(old)); source(file.path("R", "data.R")) })

# QIM_DB (optional): another database built from the same data/raw files (used by R/build_static.R).
DB      <- Sys.getenv("QIM_DB", unset = file.path(QIM_ROOT, "data", "qim.sqlite"))
SERIES  <- c("SPY", "BOND", "SHV", "BTC", "GLD")
ASSETS  <- c("SPY", "BOND", "BTC", "GLD")        # Mukherji Table 1/2 assets (SHV is the risk-free)
MIN_MONTHS <- 24
DISCLAIMER <- "Historical simulation, not a forecast, not investment advice."

# ---- data loaded once at start-up -------------------------------------------

PANEL_ALL <- load_panel(DB)
PANEL     <- PANEL_ALL$panel
META      <- read_meta(DB)

# Monthly returns, one row per return month; row i uses prices PANEL[i] -> PANEL[i + 1].
RET    <- data.frame(date = PANEL$date[-1], stringsAsFactors = FALSE)
LOGRET <- RET
for (s in SERIES) {
  RET[[s]]    <- simple_returns(PANEL[[s]])
  LOGRET[[s]] <- log_returns(PANEL[[s]])
}
MONTHS <- substr(RET$date, 1, 7)

# Official NBK USD/KZT rate on each panel month-end (NA where the NBK has no rate for that date).
FX_AVAILABLE <- identical(META$fx_available, "true")
FX    <- if (FX_AVAILABLE) load_fx(DB) else data.frame(date = character(0), usd_kzt = numeric(0))
FX_AT <- FX$usd_kzt[match(PANEL$date, FX$date)]
FX_MISSING <- if (FX_AVAILABLE && nzchar(META$fx_dates_missing)) strsplit(META$fx_dates_missing, ",")[[1]] else character(0)

# Metrics that need the risk-free rate (SHV, in USD): shown only in the USD view.
USD_ONLY <- c("sharpe", "sharpe_ann", "sortino", "sortino_ann", "upside_potential")
FX_NOTE  <- "The NBK official rate for date D is set the day before (on D − 1)."

# ---- helpers ----------------------------------------------------------------

# A validation failure that becomes HTTP 400.
bad_request <- function(msg) {
  stop(structure(class = c("bad_request", "error", "condition"), list(message = msg, call = NULL)))
}

# Run an endpoint body; turn bad_request into HTTP 400 with {"error": "..."}.
respond <- function(res, expr) {
  tryCatch(expr, bad_request = function(e) {
    res$status <- 400
    list(error = conditionMessage(e))
  })
}

parse_btc <- function(btc) {
  w <- suppressWarnings(as.numeric(btc))
  if (length(w) != 1 || is.na(w)) bad_request(sprintf("btc must be a number between 0 and 0.10, got '%s'.", btc))
  if (w < 0 || w > 0.10 + 1e-12) bad_request(sprintf("btc must be between 0 and 0.10, got %s.", btc))
  w
}

parse_currency <- function(currency) {
  currency <- toupper(currency)
  if (!currency %in% c("USD", "KZT")) bad_request(sprintf("currency must be 'USD' or 'KZT', got '%s'.", currency))
  if (currency == "KZT" && !FX_AVAILABLE) bad_request("No USD/KZT data is available, so the KZT view is off.")
  currency
}

# Monthly returns for the window in the chosen currency. KZT: every asset's USD return is converted
# with the NBK rate by core.R's to_kzt_returns(); a missing official rate is never filled -> 400.
window_returns <- function(win, currency) {
  R <- RET[win$idx, ]
  if (currency == "USD") return(R)
  price_rows <- c(win$idx[1], win$idx + 1)          # month-ends from the start price date to the last month
  fx <- FX_AT[price_rows]
  if (anyNA(fx)) {
    bad_request(sprintf(
      "KZT view: the National Bank of Kazakhstan has no official USD/KZT rate for %s, so this window cannot be shown in tenge. Choose a window that does not include that month-end, or switch to USD.",
      paste(PANEL$date[price_rows][is.na(fx)], collapse = ", ")))
  }
  for (s in SERIES) R[[s]] <- to_kzt_returns(R[[s]], fx)
  R
}

# KZT view: blank out the metrics that use the USD risk-free rate (also their d_ differences).
mask_usd_only <- function(x, currency) {
  if (currency == "USD") return(x)
  for (k in intersect(c(USD_ONLY, paste0("d_", USD_ONLY)), names(x))) x[[k]] <- NA
  x
}

parse_rebalance <- function(rebalance) {
  if (!rebalance %in% c("monthly", "none")) {
    bad_request(sprintf("rebalance must be 'monthly' or 'none', got '%s'.", rebalance))
  }
  rebalance
}

# start / end are return months "YYYY-MM" (a "YYYY-MM-DD" date is cut to its month), inclusive.
parse_window <- function(start, end) {
  if (is.null(start) || start == "") start <- MONTHS[1]
  if (is.null(end)   || end   == "") end   <- MONTHS[length(MONTHS)]
  for (v in c(start, end)) {
    if (!grepl("^\\d{4}-\\d{2}(-\\d{2})?$", v)) bad_request(sprintf("Dates must look like YYYY-MM, got '%s'.", v))
  }
  start <- substr(start, 1, 7)
  end   <- substr(end, 1, 7)
  if (start >= end) bad_request(sprintf("start (%s) must be before end (%s).", start, end))
  if (start < MONTHS[1] || end > MONTHS[length(MONTHS)]) {
    bad_request(sprintf("The window must lie between %s and %s.", MONTHS[1], MONTHS[length(MONTHS)]))
  }
  idx <- which(MONTHS >= start & MONTHS <= end)
  if (length(idx) < MIN_MONTHS) {
    bad_request(sprintf("The window has %d months; at least %d are needed.", length(idx), MIN_MONTHS))
  }
  list(start = start, end = end, idx = idx, n_months = length(idx),
       label = sprintf("%s – %s", month_label(start), month_label(end)),
       start_price_date = PANEL$date[idx[1]])     # month-end before the first return: growth starts at 1 here
}

month_label <- function(ym) {
  sprintf("%s %s", month.abb[as.integer(substr(ym, 6, 7))], substr(ym, 1, 4))
}

# Formatting only: a fraction as a percent string with a real minus sign.
fmt_pct <- function(x, digits = 1, sign = FALSE) {
  s <- formatC(100 * x, format = "f", digits = digits, flag = if (sign) "+" else "")
  sub("^-", "−", s)
}

rebalance_label <- function(rebalance) {
  if (rebalance == "monthly") "monthly rebalancing" else "buy-and-hold (no rebalancing)"
}

# Every metric for one return series, with drawdown dates (all numbers from core.R).
series_block <- function(name, r, rf, r_spy, dates, start_price_date, weights = NULL, currency = "USD") {
  dd <- max_drawdown(r, dates)
  wm <- worst_month(r, dates)
  list(
    name    = name,
    weights = if (is.null(weights)) NULL else as.list(weights),
    metrics = c(mask_usd_only(portfolio_metrics(r, rf, r_spy), currency),
                list(peak_date = dd$peak_date, trough_date = dd$trough_date,
                     recovery_date = dd$recovery_date, worst_month_date = wm$date)),
    growth   = data.frame(date = c(start_price_date, dates), value = growth_index(r)),
    drawdown = data.frame(date = c(start_price_date, dates), value = c(0, dd$drawdown_series))
  )
}

# Formatting only: a weight as a percent label, e.g. 0.05 -> "5".
pct_label <- function(w) format(round(100 * w, 2))

#* @apiTitle Bitcoin Sleeve Lab API
#* @apiDescription What does 0-10% Bitcoin do to a 60/40 portfolio? Historical simulation, not a forecast.

# ---- endpoints --------------------------------------------------------------

#* Available date range, tickers, pull dates, offline flag, dates dropped
#* @get /api/meta
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res) {
  respond(res, list(
    first_month      = MONTHS[1],
    last_month       = MONTHS[length(MONTHS)],
    n_months         = length(MONTHS),
    min_months       = MIN_MONTHS,
    btc_range        = c(0, 0.10),
    tickers          = as.list(TICKERS),
    pulled_at        = as.list(META[paste0("pulled_at_", SERIES)]) |> setNames(SERIES),
    raw_files        = as.list(META[paste0("raw_file_", SERIES)]) |> setNames(SERIES),
    offline          = identical(META$offline, "true"),
    dates_dropped_n  = as.integer(META$dates_dropped_n),
    dates_dropped    = if (nzchar(META$dates_dropped)) strsplit(META$dates_dropped, ",")[[1]] else list(),
    dates_dropped_inside_window_n = as.integer(META$dates_dropped_inside_n),
    built_at_utc     = META$built_at_utc,
    kzt_available    = FX_AVAILABLE,
    fx_dates_missing = as.list(FX_MISSING),
    disclaimer       = DISCLAIMER
  ))
}

#* Headline, metric table (60/40 + w BTC, 60/40, 100% SPY), growth-of-$1 and drawdown series
#* @get /api/results
#* @param btc Bitcoin weight, 0 to 0.10
#* @param start First return month, YYYY-MM
#* @param end Last return month, YYYY-MM
#* @param rebalance monthly or none (buy-and-hold)
#* @param currency USD or KZT (KZT = USD results converted with the NBK official rate)
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res, btc = "0.05", start = "", end = "", rebalance = "monthly", currency = "USD") {
  respond(res, {
    w   <- parse_btc(btc)
    rb  <- parse_rebalance(rebalance)
    cur <- parse_currency(currency)
    win <- parse_window(start, end)
    R   <- window_returns(win, cur)
    rf  <- RET$SHV[win$idx]                         # USD risk-free; USD-only metrics are blanked in KZT

    # Metrics and deltas versus plain 60/40 come from core.R's sweep_btc (grid: 0 and w).
    sw  <- sweep_btc(R[, c("SPY", "BOND", "BTC")], rf, grid = unique(c(0, w)), rebalance = rb)
    row <- sw[nrow(sw), ]
    r_w  <- portfolio_returns(R, weights_60_40(w), rb)
    r_0  <- portfolio_returns(R, weights_60_40(0), rb)

    sentence <- sprintf(
      "With %s%% Bitcoin, the worst fall%s was %s%% instead of %s%% (%s pp), %s, %s%s.",
      pct_label(w), if (cur == "KZT") " in tenge" else "",
      fmt_pct(row$max_drawdown), fmt_pct(sw$max_drawdown[1]),
      fmt_pct(row$d_max_drawdown, sign = TRUE), win$label, rebalance_label(rb),
      if (cur == "KZT") ", KZT at the NBK official rate" else "")
    detail <- sprintf(
      "Annualised return (CAGR) %s%% vs %s%% (%s pp); annualised volatility %s%% vs %s%% (%s pp).",
      fmt_pct(row$cagr), fmt_pct(sw$cagr[1]), fmt_pct(row$d_cagr, sign = TRUE),
      fmt_pct(row$vol_annual), fmt_pct(sw$vol_annual[1]), fmt_pct(row$d_vol_annual, sign = TRUE))

    list(
      headline = list(
        sentence            = sentence,
        detail              = detail,
        btc                 = w,
        max_drawdown        = row$max_drawdown,
        max_drawdown_6040   = sw$max_drawdown[1],
        d_max_drawdown      = row$d_max_drawdown,
        cagr                = row$cagr,
        cagr_6040           = sw$cagr[1],
        d_cagr              = row$d_cagr,
        vol_annual          = row$vol_annual,
        vol_annual_6040     = sw$vol_annual[1],
        d_vol_annual        = row$d_vol_annual,
        units               = "fractions (0.01 = 1%); d_ = difference versus plain 60/40"
      ),
      window    = list(start = win$start, end = win$end, n_months = win$n_months, label = win$label,
                       start_price_date = win$start_price_date),
      rebalance = rb,
      currency  = cur,
      usd_only_metrics = USD_ONLY,
      currency_note = if (cur == "KZT") paste(
        "Returns, volatility, drawdowns and growth are in tenge: each month's USD return is converted with",
        "the NBK official USD/KZT rate on the month-end dates. Sharpe, Sortino and upside potential are shown",
        "in USD only, because the risk-free rate (SHV) is a dollar rate. Beta is against SPY in tenge.") else NA,
      portfolios = list(
        series_block(sprintf("60/40 + %s%% BTC", pct_label(w)), r_w, rf, R$SPY,
                     R$date, win$start_price_date, weights_60_40(w), cur),
        series_block("60/40", r_0, rf, R$SPY, R$date, win$start_price_date, weights_60_40(0), cur),
        series_block("100% SPY", R$SPY, rf, R$SPY, R$date, win$start_price_date, c(SPY = 1), cur)
      ),
      disclaimer = DISCLAIMER
    )
  })
}

#* sweep_btc() table for BTC weights 0-10%
#* @get /api/sweep
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res, start = "", end = "", rebalance = "monthly", currency = "USD") {
  respond(res, {
    rb  <- parse_rebalance(rebalance)
    cur <- parse_currency(currency)
    win <- parse_window(start, end)
    R   <- window_returns(win, cur)
    list(
      window    = list(start = win$start, end = win$end, n_months = win$n_months, label = win$label),
      rebalance = rb,
      currency  = cur,
      sweep     = mask_usd_only(sweep_btc(R[, c("SPY", "BOND", "BTC")], RET$SHV[win$idx], rebalance = rb), cur),
      disclaimer = DISCLAIMER
    )
  })
}

#* Per-asset statistics (Mukherji Tables 1-2) and log-return correlation matrix (Table 3)
#* @get /api/assets
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res, start = "", end = "") {
  respond(res, {
    win <- parse_window(start, end)
    R   <- RET[win$idx, ]
    L   <- LOGRET[win$idx, ASSETS]
    stats <- lapply(ASSETS, function(a) {
      dd <- max_drawdown(R[[a]], R$date)
      c(list(asset = a, ticker = TICKERS[[a]]), portfolio_metrics(R[[a]], R$SHV, R$SPY),
        list(trough_date = dd$trough_date, peak_date = dd$peak_date))
    })
    cm <- correlation_matrix(L)
    list(
      window      = list(start = win$start, end = win$end, n_months = win$n_months, label = win$label),
      stats       = stats,
      correlation = list(assets = ASSETS, matrix = unname(cm), returns = "log (continuously compounded)"),
      risk_free   = "SHV monthly simple return",
      disclaimer  = DISCLAIMER
    )
  })
}

#* Text and fields for the honesty panel
#* @get /api/honesty
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res) {
  offline   <- identical(META$offline, "true")
  pull_date <- substr(META$pulled_at_SPY, 1, 10)
  respond(res, list(
    sources = lapply(SERIES, function(s) list(
      series    = s,
      ticker    = TICKERS[[s]],
      source    = "Yahoo Finance via quantmod::getSymbols",
      adjusted  = if (s == "BTC") "n/a (no dividends or splits)" else "yes (adjusted close)",
      currency  = "USD",
      pulled_at = META[[paste0("pulled_at_", s)]],
      raw_file  = META[[paste0("raw_file_", s)]]
    )),
    currency  = "USD",
    frequency = "Monthly. Month-end = last SPY trading day of each complete month; BTC close on that day.",
    risk_free = "SHV (iShares Short Treasury Bond ETF) monthly return.",
    window    = list(first_month = MONTHS[1], last_month = MONTHS[length(MONTHS)], n_months = length(MONTHS)),
    dates_dropped_n = as.integer(META$dates_dropped_n),
    dates_dropped_note = sprintf(
      "%s month-end dates were dropped in the join (%s of them inside the window); months before the first common month have no Bitcoin price on Yahoo (BTC-USD starts 17 Sep 2014).",
      META$dates_dropped_n, META$dates_dropped_inside_n),
    survivorship = "SPY, BOND, SHV, GLD are surviving ETFs; BTC is the surviving leading cryptocurrency: thousands of others failed.",
    paper_caveat = "Method follows Mukherji (2022). Our window starts Oct 2014 (Yahoo BTC data), not May 2013, and uses Yahoo BTC-USD instead of CoinMarketCap, so numbers will not equal the paper's tables exactly. Weights are a fixed 0-10% grid, not optimised.",
    fx = if (FX_AVAILABLE) list(
      series    = "USD/KZT (tenge per 1 US dollar)",
      source    = sprintf("%s, %s", NBK_SOURCE, sprintf(NBK_URL, "DD.MM.YYYY")),
      raw_file  = META$fx_raw_file,
      pulled_at = META$fx_pulled_at,
      offline   = identical(META$fx_offline, "true"),
      used_on   = sprintf("Exact month-end dates only, %s to %s; a missing official rate is never filled.",
                          META$fx_first_date, META$fx_last_date),
      dates_missing = as.list(FX_MISSING),
      dates_missing_note = if (length(FX_MISSING) > 0) sprintf(
        "No NBK rate for %s: a KZT window cannot include that month-end.", paste(FX_MISSING, collapse = ", ")) else
        "No month-end dates are missing.",
      manual_note = if (nzchar(META$fx_manual_dates %||% "")) sprintf(
        "Entered by hand (the NBK RSS feed returns no rate for this date): %s = %s KZT per USD, official NBK rate as published at %s (raw file %s). The last rate the feed does return, 27.07.2023 = 444.29, differs by 0.3%%.",
        META$fx_manual_dates, META$fx_manual_values, META$fx_manual_sources, META$fx_manual_files) else NA,
      timing_note = FX_NOTE,
      not_used  = "Yahoo KZT=X is not used: it disagrees with the official NBK rate."
    ) else NA,                                        # NA -> JSON null (NULL would become {})
    offline = offline || identical(META$fx_offline, "true"),
    offline_banner = {
      parts <- c(if (offline) sprintf("Offline: using saved data pulled on %s.", pull_date),
                 if (identical(META$fx_offline, "true")) sprintf("Offline: USD/KZT from the saved file %s (pulled on %s).",
                                                                 META$fx_raw_file, substr(META$fx_pulled_at, 1, 10)))
      if (length(parts) > 0) paste(parts, collapse = " ") else NA
    },
    disclaimer = DISCLAIMER
  ))
}

# ---- GA2 Rule Lab: numbers are read from evidence/ files as they are (no calculation) -------------

EV_DIR <- file.path(QIM_ROOT, "evidence")
REPO_URL    <- "https://github.com/DD55-arch/qim-btc-sleeve"
REPO_BRANCH <- "ga2"
ev_csv <- function(f) read.csv(file.path(EV_DIR, f), stringsAsFactors = FALSE, check.names = FALSE)
RULE_COLS <- c("cagr", "vol", "sharpe", "sharpe_se", "mdd", "avg_position", "turnover_per_year",
               "sw_2pp", "sw_5pp", "sw_10pp")

# Text of a "## Heading" section of a Markdown file (up to the next "## " heading), as the team wrote it.
# One-line HTML comments (template notes) are left out. "" if the file or the heading is missing.
md_section <- function(path, heading) {
  if (!file.exists(path)) return("")
  x <- readLines(path, warn = FALSE, encoding = "UTF-8")
  s <- grep(paste0("^## ", heading), x)
  if (length(s) != 1) return("")
  nxt <- grep("^## ", x); nxt <- nxt[nxt > s]
  body <- x[(s + 1):(if (length(nxt)) nxt[1] - 1 else length(x))]
  trimws(paste(body[!grepl("^<!--.*-->$", trimws(body))], collapse = "\n"))
}

# Text under "## Verdict" in RESULT_CARD.md.
verdict_text <- function() md_section(file.path(QIM_ROOT, "RESULT_CARD.md"), "Verdict")

# Growth of $1 for the fresh-series chart (Final page): growth_index() from core.R on the evaluated months of
# evidence/fresh/monthly.csv (R/run_fresh.R): rule net of 0.1% cost ("net") and buy-and-hold ("r").
# Starts at 1 at the end of the month before the first evaluated month. The same months as evidence/fresh/E1.csv.
fresh_wealth <- function(path) {
  if (!file.exists(path)) return(NULL)
  m <- read.csv(path, stringsAsFactors = FALSE)
  i <- which(m$evaluated)
  if (length(i) == 0 || i[1] < 2 || any(diff(i) != 1)) return(NULL)
  list(date = I(m$month[c(i[1] - 1, i)]), rule_net = I(growth_index(m$net[i])), buy_hold = I(growth_index(m$r[i])))
}

# Final project (post-freeze, descriptive): the files as they are, column by column. NA -> null. No maths here.
# evidence/diagnostics.csv, rolling_corr.csv, rolling_vol.csv (R/diagnostics.R), forward_ledger.csv
# (R/forward_ledger.R), evidence/fresh/E1.csv (R/run_fresh.R, GLD rehearsal). A missing file gives NULL.
final_files <- function() {
  cols <- function(path) {
    if (!file.exists(path)) return(NULL)
    x <- read.csv(path, stringsAsFactors = FALSE, check.names = FALSE)
    lapply(as.list(x), I)                       # I(): keep arrays even for one row (unboxedJSON)
  }
  led_path <- file.path(QIM_ROOT, "forward_ledger.csv")
  ledger <- if (file.exists(led_path)) {
    l <- read.csv(led_path, stringsAsFactors = FALSE, colClasses = c(date = "character", data_through = "character",
                                                                     commit_hash = "character"))
    lapply(as.list(l), I)
  } else NULL
  fresh_log <- file.path(EV_DIR, "fresh", "data_log.txt")
  list(fresh_wealth = fresh_wealth(file.path(EV_DIR, "fresh", "monthly.csv")),
       diagnostics  = cols(file.path(EV_DIR, "diagnostics.csv")),
       rolling_corr = cols(file.path(EV_DIR, "rolling_corr.csv")),
       rolling_vol  = cols(file.path(EV_DIR, "rolling_vol.csv")),
       ledger       = ledger,
       fresh_e1     = cols(file.path(EV_DIR, "fresh", "E1.csv")),
       fresh_file   = if (file.exists(fresh_log)) sub("^\\[INFO\\] File: ", "", grep("^\\[INFO\\] File: ", readLines(fresh_log), value = TRUE)[1]) else NULL)
}

#* Rule Lab: E1 (train / validation / test) by cost, Sharpe differences, trial counter, wealth series, verdict
#* @get /api/rule_lab
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res) {
  e1 <- rbind(ev_csv("E1_performance.csv"), ev_csv("test_E1_performance.csv"))
  e2 <- rbind(ev_csv("E2_sharpe_diff_bootstrap.csv"), ev_csv("test_E2_sharpe_diff_bootstrap.csv"))
  e3 <- rbind(ev_csv("E3_costs.csv"), ev_csv("test_E3_costs.csv"))
  tr <- read.csv(file.path(QIM_ROOT, "trials.csv"), stringsAsFactors = FALSE)
  w  <- ev_csv("wealth_series.csv")
  meta_test <- jsonlite::fromJSON(file.path(EV_DIR, "evidence_test.json"))$meta

  pick <- function(row, cols) setNames(lapply(cols, function(k) row[[k]]), cols)
  samples <- lapply(c("train", "validation", "test"), function(s) {
    f1 <- e1[e1$sample == s, ]
    gross <- f1[grepl("gross", f1$series), ]
    net   <- f1[grepl("net 0.1%", f1$series, fixed = TRUE), ]
    bench <- f1[f1$series == "Benchmark 57/38/5", ]
    d  <- function(cst) { x <- e2[e2$sample == s & e2$cost == cst, ]; list(diff = x$diff, lower = x$lower_2.5, upper = x$upper_97.5) }
    r5 <- e3[e3$sample == s & e3$cost == 0.005, ]
    c05_rule <- c(list(cagr = r5$cagr_rule, vol = NA, sharpe = r5$sharpe_rule, sharpe_se = NA, mdd = r5$mdd_rule),   # NA -> null: not in E3
                  pick(net, c("avg_position", "turnover_per_year", "sw_2pp", "sw_5pp", "sw_10pp")))
    list(sample = s, window_start = f1$window_start[1], window_end = f1$window_end[1], n = f1$n[1],
         benchmark = pick(bench, RULE_COLS),
         costs = list(gross = list(rule = pick(gross, RULE_COLS), diff = d(0)),
                      c01   = list(rule = pick(net, RULE_COLS), diff = d(0.001)),
                      c05   = list(rule = c05_rule, diff = list(diff = r5$sharpe_diff, lower = NA, upper = NA))))
  })
  verdict <- verdict_text()
  list(
    samples = samples,
    cost_labels = list(gross = "Gross (0%)", c01 = "Net 0.1% (main)", c05 = "Net 0.5%"),
    trials = list(total = nrow(tr), train = sum(tr$sample == "train"),
                  validation = sum(tr$sample == "validation"), test = sum(tr$sample == "test")),
    wealth = list(date = w$date, sample = w$sample, benchmark = w$benchmark, gross = w$rule_gross,
                  c01 = w[["rule_net_0.001"]], c05 = w[["rule_net_0.005"]]),
    verdict = list(text = verdict, written = nchar(verdict) > 0, source = "RESULT_CARD.md, section Verdict"),
    test_opened_at = meta_test$opened_at,
    final = final_files(),
    note = "Historical simulation, not a forecast, not investment advice."
  )
}

#* About page: the question, the rule and the verdict, taken from the project files (no numbers computed)
#* @get /api/about
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res) {
  list(
    question_ga1 = "What does adding 0-10% Bitcoin do to a 60/40 stock-bond portfolio's return, volatility and worst fall?",
    question_rule = md_section(file.path(QIM_ROOT, "RULE_CARD.md"), "R1 Question"),
    rule_sentence = paste0("At the end of each month, hold min(1, 10% / sigma_hat) of the 57% SPY / 38% BOND / 5% BTC portfolio ",
                           "for the next month and the rest in SHV (cash), where sigma_hat = standard deviation of the ",
                           "portfolio's last 12 monthly returns x sqrt(12); cost 0.1% per unit of turnover; no leverage."),
    verdict = verdict_text(),
    verdict_source = "RESULT_CARD.md, section Verdict",
    links = list(list(label = "RULE_CARD.md", url = sprintf("%s/blob/%s/RULE_CARD.md", REPO_URL, REPO_BRANCH)),
                 list(label = "RESULT_CARD.md", url = sprintf("%s/blob/%s/RESULT_CARD.md", REPO_URL, REPO_BRANCH)),
                 list(label = "DECISIONS.md", url = sprintf("%s/blob/%s/DECISIONS.md", REPO_URL, REPO_BRANCH)),
                 list(label = "Repository (branch ga2)", url = sprintf("%s/tree/%s", REPO_URL, REPO_BRANCH))),
    local_app = "Rscript run.R (full app with any start and end month; see README.md)",
    note = "Historical simulation, not a forecast, not investment advice.")
}

# ---- Historical calculator (Calculator tab; DECISIONS.md) ------------------------------------------
# A preset amount, run through one strategy over one window: every number from core.R (and calc_summary() in
# R/calculator_fns.R). Strategies: fixed 60/40 + BTC rebalanced monthly, buy-and-hold (GA1 portfolio_returns;
# no trading costs, as in GA1), or the frozen GA2 rule (settings from evidence/evidence.json; 57/38/5 only,
# so BTC is 5%; cost 0, 0.1% or 0.5% per unit of turnover). The rule runs on the whole history (its signal needs
# the 12 months before the window), then the window's months are taken.
# KZT: the GA1 tenge conversion (core.R to_kzt_returns with the NBK rate): fixed and buy-and-hold convert every
# asset's return first, as GA1 does; the rule's signal is computed in USD and its monthly result is converted.
CALC_AMOUNTS <- list(usd1k = list(value = 1000, currency = "USD"), usd10k = list(value = 10000, currency = "USD"),
                     usd100k = list(value = 100000, currency = "USD"),
                     kzt1m = list(value = 1000000, currency = "KZT"), kzt5m = list(value = 5000000, currency = "KZT"))
# Same months for every strategy: "full" = the rule's whole evaluated period (GA2 train start to test end),
# "test" = the GA2 test period. Months of evidence/wealth_series.csv and test_E1_performance.csv.
CALC_WINDOWS <- list(full = c(start = "2015-10", end = "2026-09"), test = c(start = "2023-01", end = "2026-09"))
CALC_COSTS   <- c("0", "0.001", "0.005")
CALC_RULE_BTC <- 0.05
CALC_FROZEN <- jsonlite::fromJSON(file.path(EV_DIR, "evidence.json"), simplifyVector = TRUE)$meta
stopifnot(CALC_FROZEN$chosen_forecast == "SD")
CALC_PORT <- portfolio_returns(RET[, c("SPY", "BOND", "BTC")], weights_60_40(CALC_RULE_BTC), "monthly")
CALC_W    <- target_weight(vol_forecast_sd(CALC_PORT, CALC_FROZEN$main_window), CALC_FROZEN$target, CALC_FROZEN$cap)

calc_returns <- function(win, btc, strategy, cost, currency) {
  if (strategy == "rule") {
    net <- rule_returns(CALC_PORT, RET$SHV, CALC_W, cost = cost, w0 = CALC_FROZEN$w0)$net[win$idx]
    if (currency == "USD") return(net)
    fx <- FX_AT[c(win$idx[1], win$idx + 1)]
    if (anyNA(fx)) bad_request("KZT view: the NBK has no official USD/KZT rate for a month-end in this window.")
    return(to_kzt_returns(net, fx))
  }
  R <- window_returns(win, currency)
  portfolio_returns(R[, c("SPY", "BOND", "BTC")], weights_60_40(btc), if (strategy == "fixed") "monthly" else "none")
}

#* Historical calculator: one preset amount, strategy, cost and window (historical simulation only)
#* @get /api/calculator
#* @serializer unboxedJSON list(digits = NA, na = "null")
function(res, amount = "usd10k", btc = "0.05", strategy = "fixed", cost = "0", window = "full") {
  respond(res, {
    if (!amount %in% names(CALC_AMOUNTS)) bad_request(sprintf("amount must be one of %s, got '%s'.", paste(names(CALC_AMOUNTS), collapse = ", "), amount))
    if (!strategy %in% c("fixed", "bh", "rule")) bad_request(sprintf("strategy must be 'fixed', 'bh' or 'rule', got '%s'.", strategy))
    if (!window %in% names(CALC_WINDOWS)) bad_request(sprintf("window must be 'full' or 'test', got '%s'.", window))
    if (!cost %in% CALC_COSTS) bad_request(sprintf("cost must be 0, 0.001 or 0.005, got '%s'.", cost))
    w_btc <- parse_btc(btc)
    if (abs(w_btc * 100 - round(w_btc * 100)) > 1e-9) bad_request(sprintf("btc must be a whole percent (0.00 to 0.10), got %s.", btc))
    if (strategy == "rule" && abs(w_btc - CALC_RULE_BTC) > 1e-9) bad_request("The frozen rule is defined on 57/38/5 only: btc must be 0.05.")
    if (strategy != "rule" && cost != "0") bad_request("Costs apply to the rule only: cost must be 0 for this strategy.")
    a   <- CALC_AMOUNTS[[amount]]
    cw  <- CALC_WINDOWS[[window]]
    win <- parse_window(cw[["start"]], cw[["end"]])
    if (win$start != cw[["start"]] || win$end != cw[["end"]] || MONTHS[win$idx[1]] != cw[["start"]]) bad_request("Window is not in the data.")
    r <- calc_returns(win, w_btc, strategy, as.numeric(cost), a$currency)
    s <- calc_summary(r, a$value, MONTHS[win$idx], substr(win$start_price_date, 1, 7))
    list(
      amount   = list(id = amount, value = a$value, currency = a$currency),
      btc      = w_btc, strategy = strategy, cost = as.numeric(cost),
      weights  = as.list(weights_60_40(w_btc)),
      window   = list(id = window, start = win$start, end = win$end, n_months = win$n_months),
      values   = s[setdiff(names(s), c("wealth_date", "wealth_value"))],
      wealth   = list(date = I(s$wealth_date), value = I(s$wealth_value)),
      note     = "Historical simulation, not a forecast or advice."
    )
  })
}

#* Front end
#* @get /
#* @serializer html
function(res) {
  index <- file.path(QIM_ROOT, "www", "index.html")
  if (!file.exists(index)) {
    return("<p>Bitcoin Sleeve Lab API is running. The front end (www/index.html) is not built yet. Try <a href='/api/results?btc=0.05'>/api/results?btc=0.05</a>.</p>")
  }
  paste(readLines(index, encoding = "UTF-8", warn = FALSE), collapse = "\n")
}

#* Static files from www/ (style.css, app.js, vendor/)
#* @plumber
function(pr) {
  plumber::pr_static(pr, "/", file.path(QIM_ROOT, "www"))
}
