# R/run_fresh.R: run the FROZEN rule on one unseen price series, in one command (DATA_CONTRACT.md).
#   Rscript R/run_fresh.R <path_to_csv> [--rf <path_to_rf_csv>] [--out <folder>]
# Writes (default folder evidence/fresh/): data_log.txt, monthly.csv, E1.csv, wealth.png.
# The rule is NOT changed: settings are read from evidence/evidence.json (written before tag freeze-ga2),
# formulas come from R/core.R. Nothing is downloaded. Historical simulation, not a forecast, not investment advice.

# Project root = the folder above this file, so the script works from any working directory.
fresh_root <- local({
  a <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(a) == 1) normalizePath(file.path(dirname(sub("^--file=", "", a)), "..")) else normalizePath(".")
})
if (!exists("vol_forecast_sd", mode = "function")) source(file.path(fresh_root, "R", "core.R"))
if (!exists("fresh_check", mode = "function")) source(file.path(fresh_root, "R", "fresh_fns.R"))

# Frozen settings (the same checks as R/evidence_test.R).
fresh_settings <- function(root = fresh_root) {
  m <- jsonlite::fromJSON(file.path(root, "evidence", "evidence.json"), simplifyVector = TRUE)$meta
  stopifnot(m$chosen_forecast == "SD", m$main_window == 12, m$target == 0.10, m$cap == 1, m$w0 == 0,
            m$realistic_cost == 0.001)
  list(rule_version = m$rule_version, window = m$main_window, target = m$target, cap = m$cap, w0 = m$w0,
       cost = m$realistic_cost, block = m$bootstrap$block, B = m$bootstrap$B, seed = m$bootstrap$seed)
}

# Month-end prices of the risk-free series: the --rf file, else the newest SHV file in data/raw.
# Its checks go into the same log, marked "(rf)". Returns NULL if no file or if the file fails its checks.
fresh_rf_series <- function(rf_path, root, log) {
  label <- if (is.null(rf_path)) "SHV (data/raw)" else paste0("rf file ", rf_path)
  if (is.null(rf_path)) {
    f <- sort(list.files(file.path(root, "data", "raw"), pattern = "^yahoo_SHV_[0-9-]+\\.csv$", full.names = TRUE))
    if (length(f) == 0) {
      log$add("CHECK", "Risk-free: no --rf file given and no SHV file in data/raw.")
      return(list(me = NULL, label = label))
    }
    rf_path <- f[length(f)]
    label <- paste0("SHV (", basename(rf_path), ")")
  }
  rl <- fresh_log()
  me <- tryCatch({
    rd <- fresh_read(rf_path, rl)
    ck <- fresh_check(rd$date_raw, rd$price_raw, rl)
    fresh_month_end(ck$data, ck$freq, rl)
  }, error = function(e) NULL)
  log$lines <- c(log$lines, sub("^\\[([A-Z]+)\\] ", "[\\1] (rf) ", rl$lines))
  if (is.null(me)) log$add("CHECK", "Risk-free: ", label, " failed its checks (see the (rf) lines); it is not used.")
  list(me = me, label = label)
}

fresh_chart <- function(tab, months, path) {
  i <- which(tab$evaluated)
  w_rule <- c(1, cumprod(1 + tab$net[i]))
  w_bh   <- c(1, cumprod(1 + tab$r[i]))
  x <- seq_along(w_rule)
  lab <- c(paste0("start ", months[i[1] - 1]), months[i])      # wealth = 1 at the end of the month before
  png(path, width = 1600, height = 1000, res = 150)
  on.exit(dev.off())
  layout(matrix(1:2, 2), heights = c(3, 1.3))
  par(mar = c(2, 4.5, 3, 1))
  plot(x, w_bh, type = "l", log = "y", lwd = 2, col = "grey45", xaxt = "n", xlab = "",
       ylab = "Growth of 1 (log scale)", ylim = range(c(w_rule, w_bh)),
       main = "Frozen rule (SD-12, target 10%, net of 0.1% cost) vs buy-and-hold, same months")
  lines(x, w_rule, lwd = 2, col = "#1f5fa8")
  abline(h = 1, lty = 3, col = "grey70")
  legend("topleft", c("Rule, net 0.1%", "Buy-and-hold"), col = c("#1f5fa8", "grey45"), lwd = 2, bty = "n")
  at <- unique(round(seq(1, length(x), length.out = 8)))
  axis(1, at = at, labels = lab[at], cex.axis = 0.8)
  par(mar = c(4, 4.5, 1, 1))
  plot(x[-1], tab$position[i], type = "s", ylim = c(0, 1), lwd = 2, col = "#1f5fa8", xaxt = "n",
       xlab = "Historical simulation, not a forecast, not investment advice.", ylab = "Position", xlim = range(x))
  axis(1, at = at, labels = lab[at], cex.axis = 0.8)
}

# The whole pipeline. Writes the log even when it stops; returns the E1 table (invisibly).
fresh_run <- function(csv, rf_path = NULL, out_dir = file.path(fresh_root, "evidence", "fresh"), root = fresh_root) {
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  log <- fresh_log()
  log_path <- file.path(out_dir, "data_log.txt")
  on.exit(fresh_log_write(log, log_path))
  s <- fresh_settings(root)
  log$add("INFO", "Fresh-series run, ", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), ". Rule ", s$rule_version,
          " (frozen): SD of last ", s$window, " monthly returns x sqrt(12), target ", s$target, ", cap ", s$cap,
          ", cost ", s$cost, " per unit of turnover, position before first signal ", s$w0, ".")

  rd <- fresh_read(csv, log)
  ck <- fresh_check(rd$date_raw, rd$price_raw, log)
  me <- fresh_month_end(ck$data, ck$freq, log)
  r  <- me$price[-1] / me$price[-nrow(me)] - 1               # = core simple_returns(me$price)
  stopifnot(isTRUE(all.equal(r, simple_returns(me$price))))
  months <- me$month[-1]
  log$add("INFO", "Month-end prices: ", nrow(me), " (", me$month[1], " to ", me$month[nrow(me)], "); monthly returns: ",
          length(r), " (", months[1], " to ", months[length(months)], ").")
  if (length(r) < 24) {
    fresh_stop(log, "Only ", length(r), " monthly returns. At least 24 are needed (12 to warm up the forecast, then at least 12 to judge).")
  }
  big <- which(abs(r) > 0.5)
  if (length(big) > 0) {
    log$add("CHECK", "Extreme returns: FOUND ", length(big), " month(s) with a return beyond +-50%: ",
            show_some(sprintf("%s %+.1f%%", months[big], 100 * r[big])), ".")
    log$add("ACTION", "Kept as they are (not removed or capped). Check them against another source.")
  } else {
    log$add("CHECK", "Extreme returns: none beyond +-50% in a month (largest ", sprintf("%+.1f%%", 100 * r[which.max(abs(r))]),
            " in ", months[which.max(abs(r))], ").")
  }

  rfs <- fresh_rf_series(rf_path, root, log)
  rf  <- fresh_rf(months, rfs$me, log, rfs$label)

  tab <- fresh_rule(r, rf, s)
  i <- which(tab$evaluated)
  log$add("INFO", "Evaluated months (rule and buy-and-hold, same months): ", months[i[1]], " to ", months[length(months)],
          " (", length(i), "); the first ", s$window, " months only warm up the forecast.")
  e1 <- fresh_e1(tab, months, s)
  write.csv(e1, file.path(out_dir, "E1.csv"), row.names = FALSE)
  write.csv(data.frame(month = months, month_end_date = format(me$date[-1]), price = me$price[-1], tab),
            file.path(out_dir, "monthly.csv"), row.names = FALSE)
  fresh_chart(tab, months, file.path(out_dir, "wealth.png"))
  log$add("INFO", "Wrote E1.csv, monthly.csv, wealth.png. Bootstrap: block ", s$block, ", B ", s$B, ", seed ", s$seed, ".")
  log$add("INFO", "Historical simulation, not a forecast, not investment advice.")
  invisible(e1)
}

# ---- command line --------------------------------------------------------------------------
if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  usage <- "Usage: Rscript R/run_fresh.R <path_to_csv> [--rf <path_to_rf_csv>] [--out <folder>]"
  opt <- function(name) {
    k <- which(args == name)
    if (length(k) == 0) return(NULL)
    if (k == length(args)) stop(usage, call. = FALSE)
    args[k + 1]
  }
  rf_path <- opt("--rf"); out <- opt("--out")
  flags <- which(args %in% c("--rf", "--out"))
  pos <- args[setdiff(seq_along(args), c(flags, flags + 1))]
  if (length(pos) != 1) stop(usage, call. = FALSE)
  out_dir <- if (is.null(out)) file.path(fresh_root, "evidence", "fresh") else out
  res <- tryCatch(fresh_run(pos, rf_path, out_dir), error = function(e) {
    message("STOPPED: ", conditionMessage(e), "\nSee ", file.path(out_dir, "data_log.txt"))
    quit(status = 1)
  })
  cat("Done. Wrote", file.path(out_dir, c("data_log.txt", "E1.csv", "monthly.csv", "wealth.png")), sep = "\n  ")
}
