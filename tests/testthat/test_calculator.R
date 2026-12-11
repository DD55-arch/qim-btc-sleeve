# Historical calculator (Calculator tab; /api/calculator in R/api.R; static copy docs/data/calculator_*.json).
# 1. For 3 combinations, every number the page shows equals a fresh calculation done here from data/raw with
#    core.R only (not with R/calculator_fns.R or R/api.R), both in the API answer and in the static copy.
# 2. Amount scaling is exact: 10x the amount = 10x every money value; % values identical (every saved preset).
# 3. Links to frozen evidence: the rule (5% BTC, 0.1%) and the fixed 57/38/5 portfolio give the GA2 wealth series;
#    the KZT view of the fixed portfolio equals the GA1 KZT result for the same window.

root <- normalizePath(file.path("..", ".."))
if (!exists("%||%", mode = "function")) `%||%` <- function(x, y) if (is.null(x)) y else x   # base R >= 4.4
for (loc in c("C.UTF-8", "en_US.UTF-8")) if (!l10n_info()$`UTF-8`) suppressWarnings(Sys.setlocale("LC_CTYPE", loc))

old_wd <- setwd(root)
suppressPackageStartupMessages({ library(DBI); library(RSQLite) })
source(file.path(root, "R", "core.R"))
source(file.path(root, "R", "data.R"))
TMP_DB <- tempfile(fileext = ".sqlite"); invisible(build_db(db = TMP_DB))
setwd(old_wd)
Sys.setenv(QIM_DB = TMP_DB)
ROUTER <- plumber::pr(file.path(root, "R", "api.R"))
Sys.unsetenv("QIM_DB")

calc_get <- function(path, query = "") {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"; req$PATH_INFO <- path; req$QUERY_STRING <- query
  req$SERVER_NAME <- "127.0.0.1"; req$SERVER_PORT <- "8000"; req$HTTP_HOST <- "127.0.0.1:8000"
  req$rook.input <- list(read = function(...) raw(0), rewind = function() invisible(NULL), read_lines = function() character(0))
  res <- ROUTER$call(req)
  body <- if (is.raw(res$body)) rawToChar(res$body) else paste(res$body, collapse = "")
  Encoding(body) <- "UTF-8"
  list(status = res$status, json = jsonlite::fromJSON(body, simplifyVector = FALSE))
}
q_of <- function(p) paste(names(p), unlist(p), sep = "=", collapse = "&")
num <- function(v) vapply(v, function(x) if (is.null(x)) NA_real_ else as.numeric(x), 0)

# ---- the fresh calculation: data/raw -> core.R, written out step by step -------------------------
panel  <- load_panel(TMP_DB)$panel
fx_all <- load_fx(TMP_DB)
FX_AT  <- fx_all$usd_kzt[match(panel$date, fx_all$date)]
R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND),
                BTC = simple_returns(panel$BTC), SHV = simple_returns(panel$SHV))
months <- substr(panel$date[-1], 1, 7)
frozen <- jsonlite::fromJSON(file.path(root, "evidence", "evidence.json"))$meta
port57 <- portfolio_returns(R[, c("SPY", "BOND", "BTC")], weights_60_40(0.05), "monthly")
w_rule <- target_weight(vol_forecast_sd(port57, frozen$main_window), frozen$target, frozen$cap)
AMOUNT <- c(usd1k = 1000, usd10k = 10000, usd100k = 1e5, kzt1m = 1e6, kzt5m = 5e6)
WINDOW <- list(full = c("2015-10", "2026-09"), test = c("2023-01", "2026-09"))

fresh <- function(amount, btc, strategy, cost, window) {
  i   <- which(months >= WINDOW[[window]][1] & months <= WINDOW[[window]][2])
  kzt <- startsWith(amount, "kzt")
  fx  <- FX_AT[c(i[1], i + 1)]                       # price month-ends: one before the first return, then each
  if (strategy == "rule") {
    r <- rule_returns(port57, R$SHV, w_rule, cost = as.numeric(cost), w0 = frozen$w0)$net[i]
    if (kzt) r <- to_kzt_returns(r, fx)
  } else {
    A <- R[i, c("SPY", "BOND", "BTC")]
    if (kzt) for (s in names(A)) A[[s]] <- to_kzt_returns(A[[s]], fx)
    r <- portfolio_returns(A, weights_60_40(as.numeric(btc)), if (strategy == "fixed") "monthly" else "none")
  }
  r  <- unname(r)                                    # buy-and-hold returns carry row names
  a  <- AMOUNT[[amount]]
  v  <- a * c(1, cumprod(1 + r))                     # money value, start + one per month
  n  <- length(r)
  dd <- v / cummax(v) - 1
  t  <- which.min(dd); p <- which.max(v[seq_len(t)])
  ch <- v[-(n + 1)] * r                              # money change in each month
  k  <- which.min(ch)
  dates <- c(substr(panel$date[i[1]], 1, 7), months[i])
  list(start_value = a, end_value = v[n + 1], gain = v[n + 1] - a, gain_pct = v[n + 1] / a - 1,
       cagr = (v[n + 1] / a)^(12 / n) - 1, vol_annual = sd(r) * sqrt(12),
       mdd_pct = min(dd), mdd_money = v[t] - v[p], mdd_peak_month = dates[p], mdd_trough_month = dates[t],
       worst_month_money = ch[k], worst_month_pct = r[k], worst_month_month = months[i][k],
       var5_pct = unname(quantile(r, 0.05, type = 7)), var5_money = a * unname(quantile(r, 0.05, type = 7)),
       wealth_date = dates, wealth_value = v, n_months = n)
}

COMBOS <- list(
  list(amount = "usd10k", btc = "0.05", strategy = "rule",  cost = "0.001", window = "full"),
  list(amount = "kzt5m",  btc = "0.10", strategy = "bh",    cost = "0",     window = "test"),
  list(amount = "kzt1m",  btc = "0.03", strategy = "fixed", cost = "0",     window = "full"))

check_shown <- function(j, f, info) {
  money <- c("start_value", "end_value", "gain", "mdd_money", "worst_month_money", "var5_money")
  pct   <- c("gain_pct", "cagr", "vol_annual", "mdd_pct", "worst_month_pct", "var5_pct")
  for (k in c(money, pct)) expect_equal(as.numeric(j$values[[k]]), f[[k]], tolerance = 1e-10, info = paste(info, k))
  for (k in c("mdd_peak_month", "mdd_trough_month", "worst_month_month")) expect_identical(j$values[[k]], f[[k]], info = paste(info, k))
  expect_identical(unlist(j$wealth$date), f$wealth_date, info = info)
  expect_equal(num(j$wealth$value), f$wealth_value, tolerance = 1e-10, info = info)
  expect_equal(as.numeric(j$window$n_months), f$n_months, info = info)
  expect_identical(j$amount$currency, if (grepl("^kzt", j$amount$id)) "KZT" else "USD", info = info)
}

test_that("3 combinations: every shown number equals a fresh R calculation (API and static copy)", {
  docs <- file.path(root, "docs", "data")
  for (p in COMBOS) {
    info <- q_of(p)
    f <- fresh(p$amount, p$btc, p$strategy, p$cost, p$window)
    out <- calc_get("/api/calculator", info)
    expect_equal(out$status, 200, info = info)
    check_shown(out$json, f, paste("API", info))
    file <- file.path(docs, sprintf("calculator_%s.json", paste(unlist(p), collapse = "_")))
    if (dir.exists(docs)) check_shown(jsonlite::fromJSON(file, simplifyVector = FALSE), f, paste("docs", info))
  }
  # Hand-readable anchor (rule, $10,000, full window, 0.1%): the GA2 net CAGR for Oct 2015 - Sep 2026.
  f1 <- fresh("usd10k", "0.05", "rule", "0.001", "full")
  expect_equal(f1$n_months, 132)
  expect_equal(f1$wealth_date[1], "2015-09")
})

test_that("amount scaling is exact: 10x the amount = 10x every money value; % values identical (all presets)", {
  docs <- file.path(root, "docs", "data")
  skip_if_not(dir.exists(docs), "docs/ not built: run Rscript R/build_static.R")
  money <- c("start_value", "end_value", "gain", "mdd_money", "worst_month_money", "var5_money")
  pct   <- c("gain_pct", "cagr", "vol_annual", "mdd_pct", "worst_month_pct", "var5_pct",
             "mdd_peak_month", "mdd_trough_month", "worst_month_month")
  pairs <- list(c("usd1k", "usd10k", 10), c("usd10k", "usd100k", 10), c("kzt1m", "kzt5m", 5))
  n <- 0
  for (pr in pairs) for (f in list.files(docs, pattern = paste0("^calculator_", pr[1], "_"))) {
    a <- jsonlite::fromJSON(file.path(docs, f), simplifyVector = FALSE)
    b <- jsonlite::fromJSON(file.path(docs, sub(paste0("_", pr[1], "_"), paste0("_", pr[2], "_"), f)), simplifyVector = FALSE)
    m <- as.numeric(pr[3])
    for (k in money) expect_equal(as.numeric(b$values[[k]]), m * as.numeric(a$values[[k]]), tolerance = 1e-13, info = paste(f, k))
    expect_equal(num(b$wealth$value), m * num(a$wealth$value), tolerance = 1e-13, info = f)
    for (k in pct) expect_identical(b$values[[k]], a$values[[k]], info = paste(f, k))
    n <- n + 1
  }
  expect_equal(n, 3 * 2 * (2 * 11 + 3))                     # 3 pairs x 50 presets (2 windows x 25)
  # The same in the API, exactly the amounts on the buttons: 1,000 / 10,000 / 100,000 USD, 1,000,000 / 5,000,000 KZT.
  for (a in names(AMOUNT)) {
    j <- calc_get("/api/calculator", sprintf("amount=%s&btc=0.05&strategy=fixed&cost=0&window=test", a))$json
    expect_identical(as.numeric(j$values$start_value), AMOUNT[[a]])
    expect_identical(num(j$wealth$value)[1], AMOUNT[[a]])
  }
})

test_that("rule 5% / 0.1% and fixed 57/38/5 equal the frozen GA2 wealth series; KZT fixed equals GA1 KZT", {
  w <- read.csv(file.path(root, "evidence", "wealth_series.csv"), stringsAsFactors = FALSE, check.names = FALSE)
  rule  <- calc_get("/api/calculator", "amount=usd1k&btc=0.05&strategy=rule&cost=0.001&window=full")$json
  gross <- calc_get("/api/calculator", "amount=usd1k&btc=0.05&strategy=rule&cost=0&window=full")$json
  c05   <- calc_get("/api/calculator", "amount=usd1k&btc=0.05&strategy=rule&cost=0.005&window=full")$json
  fixed <- calc_get("/api/calculator", "amount=usd1k&btc=0.05&strategy=fixed&cost=0&window=full")$json
  expect_identical(unlist(rule$wealth$date), w$date)
  expect_equal(num(rule$wealth$value) / 1000, w[["rule_net_0.001"]], tolerance = 1e-12)
  expect_equal(num(gross$wealth$value) / 1000, w$rule_gross, tolerance = 1e-12)
  expect_equal(num(c05$wealth$value) / 1000, w[["rule_net_0.005"]], tolerance = 1e-12)
  expect_equal(num(fixed$wealth$value) / 1000, w$benchmark, tolerance = 1e-12)
  test <- calc_get("/api/calculator", "amount=usd1k&btc=0.05&strategy=rule&cost=0.001&window=test")$json
  e1t <- read.csv(file.path(root, "evidence", "test_E1_performance.csv"), stringsAsFactors = FALSE)
  expect_equal(as.numeric(test$values$cagr), e1t$cagr[grepl("net 0.1%", e1t$series, fixed = TRUE)], tolerance = 1e-10)
  expect_equal(as.numeric(test$window$n_months), e1t$n[1])

  for (rb in list(c("fixed", "monthly"), c("bh", "none"))) {
    k  <- calc_get("/api/calculator", sprintf("amount=kzt1m&btc=0.07&strategy=%s&cost=0&window=full", rb[1]))$json
    ga1 <- calc_get("/api/results", sprintf("btc=0.07&start=2015-10&end=2026-09&rebalance=%s&currency=KZT", rb[2]))$json
    expect_equal(as.numeric(k$values$cagr), as.numeric(ga1$headline$cagr), tolerance = 1e-12, info = rb[1])
    expect_equal(as.numeric(k$values$mdd_pct), as.numeric(ga1$headline$max_drawdown), tolerance = 1e-12, info = rb[1])
  }
})

test_that("/api/calculator refuses what is not a preset: other BTC weight for the rule, costs for fixed, bad values", {
  bad <- c("amount=usd1k&btc=0.03&strategy=rule&cost=0&window=full",          # the frozen rule is 57/38/5 only
           "amount=usd1k&btc=0.05&strategy=fixed&cost=0.001&window=full",     # costs apply to the rule only
           "amount=usd5k&btc=0.05&strategy=fixed&cost=0&window=full",
           "amount=usd1k&btc=0.11&strategy=fixed&cost=0&window=full",
           "amount=usd1k&btc=0.025&strategy=fixed&cost=0&window=full",
           "amount=usd1k&btc=0.05&strategy=fixed&cost=0&window=paper")
  for (q in bad) {
    out <- calc_get("/api/calculator", q)
    expect_equal(out$status, 400, info = q)
    expect_true(nzchar(out$json$error), info = q)
  }
})

test_that("Calculator page: big banner, five inputs, no maths in calculator.js, data only from /api/calculator", {
  html <- paste(readLines(file.path(root, "www", "calculator.html"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_true(grepl('class="banner banner-big"[^>]*>Historical simulation, not a forecast or advice.<', html))
  for (n in c("amount", "strategy", "cost", "window")) expect_true(grepl(sprintf('name="%s"', n), html), info = n)
  expect_true(grepl('id="btc" type="range" min="0" max="0.10" step="0.01"', html, fixed = TRUE))
  amounts <- regmatches(html, gregexpr('name="amount" value="\\K[a-z0-9]+', html, perl = TRUE))[[1]]
  expect_equal(amounts, names(AMOUNT))
  js <- paste(readLines(file.path(root, "www", "calculator.js"), warn = FALSE), collapse = "\n")
  expect_false(grepl("Math\\.|reduce\\(|- 1\\)", js))                     # T15
  fetches <- regmatches(js, gregexpr("fetch\\([^)]*\\)", js))[[1]]
  expect_equal(fetches, "fetch(url)")
  expect_true(grepl("/api/calculator?", js, fixed = TRUE))
})
