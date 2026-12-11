# R/diagnostics.R: POST-FREEZE descriptive diagnostics (after GA2 feedback). Descriptive only.
# Run from the project folder with one command:   Rscript R/diagnostics.R
# Writes evidence/diagnostics.csv, evidence/rolling_corr.csv, evidence/rolling_vol.csv.
# The rule and its parameters are NOT changed and NOT re-chosen here; trials.csv is NOT touched.
# Data: the newest saved raw files (no download), Oct 2014 - Sep 2026, 144 monthly returns.
# Formulas: R/core.R (frozen, unchanged) and R/diagnostics_fns.R (tested in tests/testthat/test_diagnostics.R).

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
})
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))
source(file.path("R", "diagnostics_fns.R"))

W_BTC      <- 0.05                                   # 57 / 38 / 5, as frozen
WINDOW     <- 12                                     # frozen forecast window (SD of last 12 months)
LAST_PRICE <- "2026-09-30"
TRAIN_END  <- as.Date("2020-12-31")
LB_LAGS    <- c(6, 12)
ARCH_LAGS  <- 6
CORR_WIN   <- 24
VOL_WIN    <- 12

# ---- data: newest raw files -> temporary database -> panel (no download) ----------------------
tmp_db <- tempfile(fileext = ".sqlite")
invisible(build_db(db = tmp_db))
panel <- load_panel(tmp_db, end = LAST_PRICE)$panel
unlink(tmp_db)
dates <- as.Date(panel$date)[-1]
R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND),
                BTC = simple_returns(panel$BTC))
port <- portfolio_returns(R, weights_60_40(W_BTC), "monthly")
series <- list("Portfolio 57/38/5" = port, SPY = R$SPY, BOND = R$BOND, BTC = R$BTC)
stopifnot(length(port) == 144, format(range(dates), "%Y-%m") == c("2014-10", "2026-09"))

samples <- list(TRAIN = which(dates <= TRAIN_END), FULL = seq_along(dates))
stopifnot(length(samples$TRAIN) == 75)
win_txt <- function(i) paste(format(dates[range(i)], "%Y-%m"), collapse = " to ")

row <- function(sample, i, name, test, lag, n, stat, df, p, note = "") {
  data.frame(sample = sample, window = win_txt(i), series = name, test = test, lag = lag, n = n,
             statistic = stat, df = df, p_value = p, note = note, stringsAsFactors = FALSE)
}

out <- list()
for (s in names(samples)) {
  i <- samples[[s]]
  for (nm in names(series)) {
    r <- series[[nm]][i]
    # a) autocorrelation of returns, b) volatility clustering (squared returns)
    for (L in LB_LAGS) {
      lb <- ljung_box(r, L)
      out[[length(out) + 1]] <- row(s, i, nm, "Ljung-Box returns", L, lb$n, lb$statistic, lb$df, lb$p_value)
      lb2 <- ljung_box(r^2, L)
      out[[length(out) + 1]] <- row(s, i, nm, "Ljung-Box squared returns", L, lb2$n, lb2$statistic, lb2$df, lb2$p_value)
    }
    # c) ARCH-LM (Engle), 6 lags
    al <- arch_lm(r, ARCH_LAGS)
    out[[length(out) + 1]] <- row(s, i, nm, "ARCH-LM (n*R^2)", ARCH_LAGS, al$n, al$statistic, al$df, al$p_value,
                                  sprintf("R^2 = %.4f", al$r_squared))

    # d) forecast quality: frozen forecast SD(12) * sqrt(12) made at month t, judged on |r(t+1)| * sqrt(12).
    #    Forecasts are computed on the whole series (each uses only past months); judged months lie in the sample.
    #    Naive forecast: one constant = annualised SD of the TRAIN-sample returns of the same series.
    full_r <- series[[nm]]
    f      <- vol_forecast_sd(full_r, WINDOW)
    judged <- i[i >= WINDOW + 1]
    naive  <- vol_annual(full_r[samples$TRAIN])
    fq     <- forecast_quality(f, full_r, judged, naive)
    note_j <- sprintf("judged months %s; naive constant = train vol %.4f", win_txt(judged), naive)
    out[[length(out) + 1]] <- row(s, i, nm, "Forecast SD12: corr(sigma_hat_t, |r_t+1|*sqrt12)", NA, fq$n, fq$corr, NA, NA, note_j)
    out[[length(out) + 1]] <- row(s, i, nm, "Forecast SD12: RMSE", NA, fq$n, fq$rmse, NA, NA, note_j)
    out[[length(out) + 1]] <- row(s, i, nm, "Forecast naive constant: corr", NA, fq$n, fq$corr_naive, NA, NA,
                                  "constant forecast: correlation undefined")
    out[[length(out) + 1]] <- row(s, i, nm, "Forecast naive constant: RMSE", NA, fq$n, fq$rmse_naive, NA, NA, note_j)
  }
}
diag <- do.call(rbind, out)
write.csv(diag, file.path("evidence", "diagnostics.csv"), row.names = FALSE)

# e) rolling 24-month correlations, on LOG returns (project rule for correlations, AGENTS.md 3.1)
L <- data.frame(SPY = log_returns(panel$SPY), BOND = log_returns(panel$BOND), BTC = log_returns(panel$BTC))
rc <- data.frame(date = format(dates, "%Y-%m"),
                 SPY_BTC  = rolling_cor(L$SPY, L$BTC, CORR_WIN),
                 SPY_BOND = rolling_cor(L$SPY, L$BOND, CORR_WIN),
                 BTC_BOND = rolling_cor(L$BTC, L$BOND, CORR_WIN))
write.csv(rc, file.path("evidence", "rolling_corr.csv"), row.names = FALSE)

# f) rolling 12-month annualised vol (sample SD of the last 12 simple returns * sqrt(12) = core vol_forecast_sd)
rv <- data.frame(date = format(dates, "%Y-%m"),
                 portfolio_57_38_5 = vol_forecast_sd(port, VOL_WIN),
                 BTC = vol_forecast_sd(R$BTC, VOL_WIN))
write.csv(rv, file.path("evidence", "rolling_vol.csv"), row.names = FALSE)

cat("Wrote evidence/diagnostics.csv (", nrow(diag), "rows), evidence/rolling_corr.csv, evidence/rolling_vol.csv\n")
cat("Note: 144 monthly observations (75 in TRAIN); these tests have low power.\n")
