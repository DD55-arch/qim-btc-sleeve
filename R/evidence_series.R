# R/evidence_series.R: growth of $1 for the Rule Lab chart (display only), Oct 2015 - Sep 2026.
#   Rscript R/evidence_series.R   -> writes evidence/wealth_series.csv
# Runs only AFTER the test period was opened once (evidence/evidence_test.json must exist).
# It uses the frozen settings from evidence/evidence.json and changes no result: before writing, it checks that
# the CAGR of every sample equals the frozen E1 / E3 files (train, validation, test) to 1e-10.

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(jsonlite)
})
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))

if (!file.exists(file.path("evidence", "evidence_test.json"))) {
  stop("The test period has not been opened yet: this display file is made only afterwards.", call. = FALSE)
}
frozen <- fromJSON(file.path("evidence", "evidence.json"), simplifyVector = TRUE)$meta
stopifnot(frozen$chosen_forecast == "SD", frozen$main_window == 12, frozen$target == 0.10,
          frozen$cap == 1, frozen$w0 == 0, frozen$realistic_cost == 0.001)

tmp_db <- tempfile(fileext = ".sqlite")
invisible(build_db(db = tmp_db))
panel <- load_panel(tmp_db, end = "2026-09-30")$panel
unlink(tmp_db)
dates <- as.Date(panel$date)[-1]
R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND),
                BTC = simple_returns(panel$BTC), SHV = simple_returns(panel$SHV))
port <- portfolio_returns(R[, c("SPY", "BOND", "BTC")], weights_60_40(0.05), "monthly")
rf   <- R$SHV
w    <- target_weight(vol_forecast_sd(port, frozen$main_window), frozen$target, frozen$cap)
rule <- function(cost) rule_returns(port, rf, w, cost = cost, w0 = frozen$w0)

i <- which(dates >= as.Date("2015-10-01") & dates <= as.Date("2026-09-30"))
sample_of <- ifelse(dates[i] <= as.Date("2020-12-31"), "train",
                    ifelse(dates[i] <= as.Date("2022-12-31"), "validation", "test"))
out <- data.frame(
  date   = c(format(dates[i[1]] - 31, "%Y-%m"), format(dates[i], "%Y-%m")),   # first row: start value 1
  sample = c("start", sample_of),
  benchmark        = growth_index(port[i]),
  rule_gross       = growth_index(rule(0)$gross[i]),
  `rule_net_0.001` = growth_index(rule(0.001)$net[i]),
  `rule_net_0.005` = growth_index(rule(0.005)$net[i]),
  check.names = FALSE)

# Check against the frozen evidence before writing.
ev <- function(f) read.csv(file.path("evidence", f), stringsAsFactors = FALSE, check.names = FALSE)
e1 <- rbind(ev("E1_performance.csv"), ev("test_E1_performance.csv"))
e3 <- rbind(ev("E3_costs.csv"), ev("test_E3_costs.csv"))
for (s in c("train", "validation", "test")) {
  rows <- which(out$sample == s); before <- rows[1] - 1
  g  <- function(col) (out[[col]][max(rows)] / out[[col]][before])^(12 / length(rows)) - 1
  f1 <- e1[e1$sample == s, ]
  want <- c(f1$cagr[f1$series == "Benchmark 57/38/5"], f1$cagr[grepl("gross", f1$series)],
            f1$cagr[grepl("net 0.1%", f1$series, fixed = TRUE)], e3$cagr_rule[e3$sample == s & e3$cost == 0.005])
  got  <- c(g("benchmark"), g("rule_gross"), g("rule_net_0.001"), g("rule_net_0.005"))
  if (max(abs(got - want)) > 1e-10) stop(sprintf("Series does not match frozen evidence on %s.", s), call. = FALSE)
}

write.csv(out, file.path("evidence", "wealth_series.csv"), row.names = FALSE)
cat(sprintf("evidence/wealth_series.csv written: %d rows (%s to %s); matches frozen E1/E3 CAGRs.\n",
            nrow(out), out$date[1], out$date[nrow(out)]))
