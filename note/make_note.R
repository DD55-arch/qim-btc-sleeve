# note/make_note.R: numbers and the sweep chart for NOTE.pdf, taken from the app's own API
# (same code path as the screen), so every number in the note can be traced to the app.
#   Rscript note/make_note.R      (from the project folder, after run.R has built data/qim.sqlite)
# Writes note/note_numbers.json and note/chart_sweep.png.

.libPaths(c(Sys.getenv("R_LIBS_USER"), .libPaths()))
Sys.setenv(QIM_ROOT = normalizePath("."))
router <- plumber::pr(file.path("R", "api.R"))

# GET request straight into the router (no network), as in tests/testthat/test_api.R.
api_get <- function(path, query = "") {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"; req$PATH_INFO <- path; req$QUERY_STRING <- query
  req$SERVER_NAME <- "127.0.0.1"; req$SERVER_PORT <- "8000"; req$HTTP_HOST <- "127.0.0.1:8000"
  req$rook.input <- list(read = function(...) raw(0), rewind = function() invisible(NULL),
                         read_lines = function() character(0))
  res  <- router$call(req)
  body <- if (is.raw(res$body)) rawToChar(res$body) else paste(res$body, collapse = "")
  out  <- jsonlite::fromJSON(body, simplifyVector = TRUE)
  if (res$status != 200) stop(path, "?", query, ": ", out$error)
  out
}

WINDOWS <- list(full = list(start = "", end = "", label = "full period"),
                paper = list(start = "2014-10", end = "2021-04", label = "paper window (Mukherji 2022, clipped to Yahoo BTC data)"))
KEEP <- c("cagr", "ann_mean", "vol_annual", "max_drawdown", "worst_month", "sharpe_ann", "sortino_ann",
          "upside_potential", "beta_spy", "skewness", "excess_kurtosis")

headline_rows <- list()
for (wn in names(WINDOWS)) for (cur in c("USD", "KZT")) for (btc in c(0, 0.05, 0.10)) {
  w <- WINDOWS[[wn]]
  r <- api_get("/api/results", sprintf("btc=%s&start=%s&end=%s&rebalance=monthly&currency=%s", btc, w$start, w$end, cur))
  m <- r$portfolios$metrics
  headline_rows[[length(headline_rows) + 1]] <- list(
    window = wn, window_label = r$window$label, n_months = r$window$n_months, currency = cur,
    btc = btc, rebalance = "monthly",
    sentence = r$headline$sentence, detail = r$headline$detail,
    max_drawdown = r$headline$max_drawdown, d_max_drawdown_vs_6040 = r$headline$d_max_drawdown,
    cagr = r$headline$cagr, d_cagr_vs_6040 = r$headline$d_cagr,
    vol_annual = r$headline$vol_annual, d_vol_annual_vs_6040 = r$headline$d_vol_annual,
    portfolio = as.list(m[1, intersect(KEEP, names(m))]),
    spy_100 = as.list(m[3, intersect(KEEP, names(m))])
  )
}

sweeps <- list()
for (wn in names(WINDOWS)) for (cur in c("USD", "KZT")) {
  w <- WINDOWS[[wn]]
  s <- api_get("/api/sweep", sprintf("start=%s&end=%s&rebalance=monthly&currency=%s", w$start, w$end, cur))
  sweeps[[paste(wn, cur, sep = "_")]] <- list(window = wn, window_label = s$window$label, currency = cur,
                                               rebalance = "monthly", table = s$sweep)
}

meta <- api_get("/api/meta")
out <- list(
  generated_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  source = "Bitcoin Sleeve Lab API (/api/results, /api/sweep), same code as the screen",
  units = "fractions (0.01 = 1%); d_ = difference versus plain 60/40 with 0% BTC; Sharpe/Sortino/upside potential are USD only (null in KZT)",
  data = list(pulled_at = meta$pulled_at, raw_files = meta$raw_files, offline = meta$offline,
              first_month = meta$first_month, last_month = meta$last_month),
  disclaimer = "Historical simulation, not a forecast, not investment advice.",
  headlines = headline_rows,
  sweep = sweeps
)
jsonlite::write_json(out, file.path("note", "note_numbers.json"), auto_unbox = TRUE, digits = NA,
                     pretty = TRUE, na = "null", null = "null")

# Sweep chart: annualised return, volatility and max drawdown against the BTC weight, full period, USD and KZT.
png(file.path("note", "chart_sweep.png"), width = 1600, height = 700, res = 150)
op <- par(mfrow = c(1, 2), mar = c(4.5, 4.5, 3, 1), oma = c(1.5, 0, 0, 0))
for (cur in c("USD", "KZT")) {
  t <- sweeps[[paste("full", cur, sep = "_")]]$table
  x <- 100 * t$w_btc
  y <- 100 * cbind(t$cagr, t$vol_annual, t$max_drawdown)
  matplot(x, y, type = "b", pch = 19, lty = 1, lwd = 2, col = c("#1f7a4d", "#2f5d8a", "#b42318"),
          ylim = range(c(0, y)), xaxt = "n", xlab = "Bitcoin weight in 60/40 + BTC (%)", ylab = "%",
          main = sprintf("0-10%% Bitcoin, %s, %s", sweeps[[paste("full", cur, sep = "_")]]$window_label, cur))
  axis(1, at = 0:10)
  abline(h = 0, col = "grey70")
  legend("left", c("Annualised return (CAGR)", "Annualised volatility", "Maximum drawdown"),
         col = c("#1f7a4d", "#2f5d8a", "#b42318"), lwd = 2, pch = 19, bg = "white", box.col = "grey80", cex = 0.8)
}
mtext("Monthly rebalancing. Historical simulation, not a forecast, not investment advice.", side = 1, line = 0.3, outer = TRUE, cex = 0.7)
par(op)
dev.off()
message("Wrote note/note_numbers.json and note/chart_sweep.png")
