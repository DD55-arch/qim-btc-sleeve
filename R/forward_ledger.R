# R/forward_ledger.R: append one line to forward_ledger.csv with the FROZEN rule's signal for the next month.
# Run from the project folder:   Rscript R/forward_ledger.R
# Uses the newest saved raw files (no download) and the frozen functions in R/core.R (tag freeze-ga2):
#   sigma_hat = sd(last 12 monthly returns of 57/38/5) * sqrt(12);  w = min(1, 0.10 / sigma_hat).
# w is the share in 57/38/5 for the month AFTER data_through; the rest is in SHV.
# commit_hash = the commit checked out when the line was computed (a file cannot hold the hash of the
# commit that adds it). Existing lines are never changed; a second line for the same data_through is refused.

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(jsonlite)
})
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))

frozen <- fromJSON(file.path("evidence", "evidence.json"), simplifyVector = TRUE)$meta
stopifnot(frozen$chosen_forecast == "SD", frozen$main_window == 12, frozen$target == 0.10, frozen$cap == 1)

tmp_db <- tempfile(fileext = ".sqlite")
invisible(build_db(db = tmp_db))
panel <- load_panel(tmp_db)$panel
unlink(tmp_db)
R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND), BTC = simple_returns(panel$BTC))
port <- portfolio_returns(R, weights_60_40(0.05), "monthly")
sigma_hat <- vol_forecast_sd(port, frozen$main_window)
w <- target_weight(sigma_hat, frozen$target, frozen$cap)

n <- length(port)
data_through <- format(as.Date(panel$date[nrow(panel)]), "%Y-%m")
commit <- system2("git", c("rev-parse", "HEAD"), stdout = TRUE)

ledger <- "forward_ledger.csv"
if (!file.exists(ledger)) writeLines("date,data_through,signal_sigma_hat,position_w,commit_hash", ledger)
old <- read.csv(ledger, stringsAsFactors = FALSE, colClasses = "character")
if (data_through %in% old$data_through) stop("forward_ledger.csv already has a line for ", data_through, call. = FALSE)

line <- sprintf("%s,%s,%.6f,%.6f,%s", format(Sys.Date(), "%Y-%m-%d"), data_through, sigma_hat[n], w[n], commit)
cat(line, "\n", file = ledger, append = TRUE, sep = "")
cat("Appended:", line, "\n")
