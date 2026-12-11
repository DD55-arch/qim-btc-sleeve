# Builds the rehearsal file data/rehearsal/GLD_daily_public_style.csv from the saved raw GLD file
# (data/raw is only read, never changed). Same layout as a CSV downloaded from Yahoo Finance:
# Date,Open,High,Low,Close,Adj Close,Volume (daily). Run from the project folder:
#   Rscript data/rehearsal/make_gld_csv.R
src <- file.path("data", "raw", "yahoo_GLD_2026-10-22.csv")
x <- read.csv(src, stringsAsFactors = FALSE)
out <- data.frame(Date = x$date, Open = x$open, High = x$high, Low = x$low, Close = x$close,
                  `Adj Close` = x$adj_close, Volume = x$volume, check.names = FALSE)
write.csv(out, file.path("data", "rehearsal", "GLD_daily_public_style.csv"), row.names = FALSE, quote = FALSE)
cat("Wrote data/rehearsal/GLD_daily_public_style.csv from", src, "(", nrow(out), "rows )\n")
