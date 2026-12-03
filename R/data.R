# R/data.R: download, save raw files, load the database (AGENTS.md section 4).
# No formulas here: returns are computed by R/core.R and only stored by this file.
# Raw files in data/raw/ are append-only: a new pull writes a new dated file; old files are never touched.

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
})

# Run from the project folder (as run.R does); core.R supplies simple_returns() for returns_monthly.
if (!exists("simple_returns", mode = "function")) source(file.path("R", "core.R"))

# Yahoo ticker -> series name used in the database and the panel.
TICKERS <- c(SPY = "SPY", BOND = "BOND", SHV = "SHV", BTC = "BTC-USD", GLD = "GLD")

RAW_COLS      <- c("date", "open", "high", "low", "close", "adj_close", "volume")
MANIFEST_COLS <- c("file", "ticker", "source", "url_or_function", "pulled_at_utc",
                   "rows", "first_date", "last_date")

# Official USD/KZT rate of the National Bank of Kazakhstan (NBK), one request per date (DD.MM.YYYY).
# Never Yahoo KZT=X: it disagrees with the official rate before Feb 2014 (AGENTS.md section 4.1).
NBK_URL    <- "https://nationalbank.kz/rss/get_rates.cfm?fdate=%s"
NBK_SOURCE <- "National Bank of Kazakhstan, official rate"

# ---- raw files --------------------------------------------------------------

raw_file_name <- function(ticker, pull_date) {
  sprintf("yahoo_%s_%s.csv", ticker, format(as.Date(pull_date), "%Y-%m-%d"))
}

# Append one row to data/raw/MANIFEST.csv (creates the file with a header the first time).
append_manifest <- function(row, raw_dir) {
  path  <- file.path(raw_dir, "MANIFEST.csv")
  first <- !file.exists(path)
  write.table(as.data.frame(row)[, MANIFEST_COLS], path, sep = ",", row.names = FALSE,
              col.names = first, append = !first, qmethod = "double")
}

read_manifest <- function(raw_dir) {
  path <- file.path(raw_dir, "MANIFEST.csv")
  if (!file.exists(path)) return(NULL)
  read.csv(path, stringsAsFactors = FALSE)
}

# Newest saved raw file for a ticker (by the pull date in the file name), or NA if none.
newest_raw_file <- function(ticker, raw_dir) {
  files <- list.files(raw_dir, pattern = sprintf("^yahoo_%s_\\d{4}-\\d{2}-\\d{2}\\.csv$",
                                                  gsub("([.^$-])", "\\\\\\1", ticker)))
  if (length(files) == 0) return(NA_character_)
  dates <- as.Date(sub(".*_(\\d{4}-\\d{2}-\\d{2})\\.csv$", "\\1", files))
  file.path(raw_dir, files[which.max(dates)])
}

# Download each ticker from Yahoo with quantmod and save it as a new dated CSV plus a MANIFEST row.
# The download is always tried, so a missing network is noticed even on the day of an earlier pull.
# If it works and today's file already exists, that file is kept (never overwritten).
# If a download fails, the newest saved file for that ticker is used and offline = TRUE.
pull_raw <- function(tickers = TICKERS, from = "2013-01-01", raw_dir = file.path("data", "raw")) {
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
  today   <- Sys.Date()
  offline <- FALSE
  files   <- character(0)

  for (tk in unname(tickers)) {
    path <- file.path(raw_dir, raw_file_name(tk, today))
    x <- tryCatch(
      quantmod::getSymbols(tk, src = "yahoo", from = from, auto.assign = FALSE),
      error = function(e) { message(sprintf("%s: download failed (%s)", tk, conditionMessage(e))); NULL }
    )
    if (is.null(x) || NROW(x) == 0) {
      old <- newest_raw_file(tk, raw_dir)
      if (is.na(old)) stop(sprintf("%s: download failed and no saved raw file exists.", tk), call. = FALSE)
      message(sprintf("%s: offline, using saved file %s", tk, basename(old)))
      offline   <- TRUE
      files[tk] <- old
      next
    }
    if (file.exists(path)) {
      message(sprintf("%s: online; today's file already saved, keeping %s", tk, basename(path)))
      files[tk] <- path
      next
    }
    raw <- data.frame(
      date      = format(zoo::index(x), "%Y-%m-%d"),
      open      = as.numeric(quantmod::Op(x)),
      high      = as.numeric(quantmod::Hi(x)),
      low       = as.numeric(quantmod::Lo(x)),
      close     = as.numeric(quantmod::Cl(x)),
      adj_close = as.numeric(quantmod::Ad(x)),
      volume    = as.numeric(quantmod::Vo(x))
    )
    write.csv(raw, path, row.names = FALSE)
    append_manifest(list(
      file            = basename(path),
      ticker          = tk,
      source          = "Yahoo Finance",
      url_or_function = sprintf("quantmod::getSymbols('%s', src = 'yahoo', from = '%s')", tk, from),
      pulled_at_utc   = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      rows            = nrow(raw),
      first_date      = raw$date[1],
      last_date       = raw$date[nrow(raw)]
    ), raw_dir)
    message(sprintf("%s: saved %d rows to %s", tk, nrow(raw), basename(path)))
    files[tk] <- path
  }
  list(files = files, offline = offline)
}

# ---- USD/KZT from the National Bank of Kazakhstan ------------------------------

# Last trading date of each complete month, from SPY trading dates.
# A month is complete if its last calendar day is before the pull date.
complete_month_ends <- function(spy_dates, pull_date) {
  spy_dates  <- as.Date(spy_dates)
  month_key  <- format(spy_dates, "%Y-%m")
  last_day   <- tapply(spy_dates, month_key, max)
  month_ends <- as.Date(as.vector(last_day), origin = "1970-01-01")   # as.vector drops tapply's dim
  cal_end    <- as.Date(paste0(names(last_day), "-01")) + 31
  cal_end    <- as.Date(format(cal_end, "%Y-%m-01")) - 1
  sort(month_ends[cal_end < as.Date(pull_date)])
}

# Pull date of a raw file: MANIFEST pulled_at_utc if listed, else the date at the end of the file name.
raw_pulled_at <- function(path, manifest) {
  pulled <- manifest$pulled_at_utc[match(basename(path), manifest$file)]
  if (length(pulled) == 0 || is.na(pulled)) pulled <- sub(".*_(\\d{4}-\\d{2}-\\d{2})\\.csv$", "\\1", path)
  pulled
}

# Month-end dates (from the newest SPY file) on or after the first BTC date: the dates the panel can use.
month_ends_from_raw <- function(raw_dir = file.path("data", "raw")) {
  spy  <- newest_raw_file(TICKERS[["SPY"]], raw_dir)
  btc  <- newest_raw_file(TICKERS[["BTC"]], raw_dir)
  pull <- substr(raw_pulled_at(spy, read_manifest(raw_dir)), 1, 10)
  me   <- complete_month_ends(read.csv(spy, stringsAsFactors = FALSE)$date, pull)
  me[me >= as.Date(read.csv(btc, stringsAsFactors = FALSE)$date[1])]
}

# Newest saved USD/KZT file (by the date at the end of the file name), or NA if none.
# Hand-entered official NBK rates (nbk_USDKZT_manual_*.csv: date, usd_kzt, source_url, note), one file per date
# the NBK feed does not return. They only fill dates missing from the main file and are listed in meta.
read_manual_fx <- function(raw_dir) {
  files <- list.files(raw_dir, pattern = "^nbk_USDKZT_manual_.*\\.csv$", full.names = TRUE)
  if (length(files) == 0) return(NULL)
  do.call(rbind, lapply(files, function(f) {
    m <- read.csv(f, stringsAsFactors = FALSE)
    data.frame(date = m$date, usd_kzt = m$usd_kzt, source_url = m$source_url, file = basename(f))
  }))
}

newest_fx_file <- function(raw_dir) {
  files <- list.files(raw_dir, pattern = "^nbk_USDKZT_.*\\d{4}-\\d{2}-\\d{2}\\.csv$")
  files <- files[!grepl("_manual_", files)]          # hand-entered single rates are read separately
  if (length(files) == 0) return(NA_character_)
  dates <- as.Date(sub(".*_(\\d{4}-\\d{2}-\\d{2})\\.csv$", "\\1", files))
  file.path(raw_dir, files[which.max(dates)])
}

# One NBK request: the USD rate (tenge per 1 dollar) published for that date.
fetch_nbk_usd <- function(date, base_url = NBK_URL) {
  u   <- sprintf(base_url, format(as.Date(date), "%d.%m.%Y"))
  con <- url(u, method = "libcurl")
  on.exit(close(con))
  txt   <- paste(readLines(con, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  feed  <- sub("(?s).*<date>([0-9.]+)</date>.*", "\\1", txt, perl = TRUE)
  if (feed != format(as.Date(date), "%d.%m.%Y")) stop(sprintf("NBK feed date %s does not match %s.", feed, date))
  items <- regmatches(txt, gregexpr("(?s)<item>.*?</item>", txt, perl = TRUE))[[1]]
  usd   <- items[grepl("<title>USD</title>", items, fixed = TRUE)]
  if (length(usd) != 1) stop(sprintf("No USD rate in the NBK feed for %s.", date))
  rate  <- as.numeric(sub("(?s).*<description>([0-9.]+)</description>.*", "\\1", usd, perl = TRUE))
  quant <- as.numeric(sub("(?s).*<quant>([0-9]+)</quant>.*", "\\1", usd, perl = TRUE))
  if (is.na(rate) || is.na(quant) || quant != 1) stop(sprintf("Unexpected USD item in the NBK feed for %s.", date))
  data.frame(date = format(as.Date(date), "%Y-%m-%d"), usd_kzt = rate, quant = quant, url = u)
}

# Download the official USD/KZT rate on the given dates and save nbk_USDKZT_<pull date>.csv + a MANIFEST row.
# If today's file exists, one request checks the network and the file is kept. If the NBK site cannot be
# reached, the newest saved dated pull nbk_USDKZT_*.csv is used instead (offline = TRUE); the QIM course file
# is used only when it is the newest one. A date the NBK does not answer is left out, never filled.
pull_nbk_usdkzt <- function(dates, raw_dir = file.path("data", "raw"), base_url = NBK_URL) {
  today <- Sys.Date()
  path  <- file.path(raw_dir, sprintf("nbk_USDKZT_%s.csv", format(today, "%Y-%m-%d")))
  fallback <- function(why) {
    old <- newest_fx_file(raw_dir)
    if (is.na(old)) {
      message("USD/KZT: ", why, "; no saved file either, KZT view will be unavailable.")
      return(list(file = NA_character_, offline = TRUE))
    }
    message("USD/KZT: ", why, "; offline, using saved file ", basename(old))
    list(file = old, offline = TRUE)
  }
  dates <- sort(as.Date(dates))

  if (file.exists(path)) {
    probe <- tryCatch(fetch_nbk_usd(dates[length(dates)], base_url), error = function(e) e)
    if (inherits(probe, "error")) return(fallback(sprintf("download failed (%s)", conditionMessage(probe))))
    message("USD/KZT: online; today's file already saved, keeping ", basename(path))
    return(list(file = path, offline = FALSE))
  }

  rows  <- list()
  for (i in seq_along(dates)) {
    d <- dates[i]
    row <- tryCatch(fetch_nbk_usd(d, base_url), error = function(e) {
      tryCatch(fetch_nbk_usd(d, base_url), error = function(e2) e2)   # one retry
    })
    if (inherits(row, "error")) {
      if (length(rows) == 0) return(fallback(sprintf("download failed (%s)", conditionMessage(row))))
      message(sprintf("USD/KZT: no rate for %s (%s); date left out.", d, conditionMessage(row)))
      next
    }
    rows[[length(rows) + 1]] <- row
  }
  fx <- do.call(rbind, rows)
  write.csv(fx, path, row.names = FALSE)
  append_manifest(list(
    file            = basename(path),
    ticker          = "USDKZT",
    source          = NBK_SOURCE,
    url_or_function = sprintf("%s (one request per month-end date)", sprintf(base_url, "DD.MM.YYYY")),
    pulled_at_utc   = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    rows            = nrow(fx),
    first_date      = fx$date[1],
    last_date       = fx$date[nrow(fx)]
  ), raw_dir)
  message(sprintf("USD/KZT: saved %d of %d month-end rates to %s", nrow(fx), length(dates), basename(path)))
  list(file = path, offline = FALSE)
}

# ---- database ---------------------------------------------------------------

# Delete and rebuild the SQLite database from the newest raw file of each ticker.
build_db <- function(db = file.path("data", "qim.sqlite"), raw_dir = file.path("data", "raw"),
                     tickers = TICKERS, offline = FALSE, fx_offline = offline) {
  if (file.exists(db)) file.remove(db)
  con <- dbConnect(SQLite(), db)
  on.exit(dbDisconnect(con), add = TRUE)

  dbExecute(con, "CREATE TABLE prices_daily (ticker TEXT, date TEXT, adj_close REAL, source TEXT,
                  pulled_at TEXT, PRIMARY KEY (ticker, date))")
  dbExecute(con, "CREATE TABLE month_ends (date TEXT PRIMARY KEY)")
  dbExecute(con, "CREATE TABLE prices_monthly (ticker TEXT, date TEXT, adj_close REAL,
                  PRIMARY KEY (ticker, date))")
  dbExecute(con, "CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)")
  dbExecute(con, "CREATE TABLE returns_monthly (ticker TEXT, date TEXT, ret REAL,
                  PRIMARY KEY (ticker, date))")
  dbExecute(con, "CREATE TABLE fx_daily (date TEXT PRIMARY KEY, usd_kzt REAL, source TEXT, pulled_at TEXT)")
  dbExecute(con, "CREATE TABLE fx_monthly (date TEXT PRIMARY KEY, usd_kzt REAL)")

  manifest <- read_manifest(raw_dir)
  meta     <- list(offline = tolower(as.character(offline)))
  daily    <- list()

  # 1. prices_daily: rows with a missing adjusted close are left out (never filled) and counted.
  for (nm in names(tickers)) {
    tk   <- tickers[[nm]]
    path <- newest_raw_file(tk, raw_dir)
    if (is.na(path)) stop(sprintf("No raw file for %s in %s.", tk, raw_dir), call. = FALSE)
    raw  <- read.csv(path, stringsAsFactors = FALSE)
    pulled <- raw_pulled_at(path, manifest)
    keep <- !is.na(raw$adj_close)
    d <- data.frame(ticker = nm, date = raw$date[keep], adj_close = raw$adj_close[keep],
                    source = sprintf("Yahoo Finance %s (%s)", tk, basename(path)), pulled_at = pulled)
    dbWriteTable(con, "prices_daily", d, append = TRUE)
    daily[[nm]] <- d
    meta[[paste0("raw_file_", nm)]]       <- basename(path)
    meta[[paste0("pulled_at_", nm)]]      <- pulled
    meta[[paste0("na_rows_dropped_", nm)]] <- sum(!keep)
  }

  # 2. month_ends: last SPY trading date of each complete month.
  #    A month is complete if its last calendar day is before the SPY pull date.
  month_ends <- complete_month_ends(daily$SPY$date, substr(meta$pulled_at_SPY, 1, 10))
  dbWriteTable(con, "month_ends", data.frame(date = format(month_ends, "%Y-%m-%d")), append = TRUE)

  # 3. prices_monthly: ETFs on the exact month-end date; BTC = last close on or before that date,
  #    within the same calendar month (an older price is not carried forward).
  btc_not_same_day <- 0
  for (nm in names(tickers)) {
    d  <- daily[[nm]]
    dd <- as.Date(d$date)
    if (nm == "BTC") {
      idx <- findInterval(month_ends, dd)
      ok  <- idx > 0
      ok[ok] <- format(dd[idx[ok]], "%Y-%m") == format(month_ends[ok], "%Y-%m")
      btc_not_same_day <- sum(ok & dd[pmax(idx, 1)] != month_ends)
      m <- data.frame(ticker = nm, date = format(month_ends[ok], "%Y-%m-%d"), adj_close = d$adj_close[idx[ok]])
    } else {
      idx <- match(month_ends, dd)
      ok  <- !is.na(idx)
      m <- data.frame(ticker = nm, date = format(month_ends[ok], "%Y-%m-%d"), adj_close = d$adj_close[idx[ok]])
    }
    dbWriteTable(con, "prices_monthly", m, append = TRUE)
  }
  meta$btc_month_ends_not_same_day <- btc_not_same_day

  # 4. Join on month-end dates; record what the join drops.
  panel <- load_panel_con(con, names(tickers))
  first <- panel$panel$date[1]
  last  <- panel$panel$date[nrow(panel$panel)]
  meta$first_common_month   <- first
  meta$last_common_month    <- last
  meta$n_common_months      <- nrow(panel$panel)
  meta$n_month_ends         <- length(month_ends)
  meta$dates_dropped_n      <- length(panel$dropped)
  meta$dates_dropped        <- paste(panel$dropped, collapse = ",")
  meta$dates_dropped_inside_n <- sum(panel$dropped > first & panel$dropped < last)
  meta$built_at_utc         <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

  # 5. returns_monthly: simple returns from core.R, stored as values (no formulas in SQL).
  for (nm in names(tickers)) {
    r <- simple_returns(panel$panel[[nm]])
    dbWriteTable(con, "returns_monthly",
                 data.frame(ticker = nm, date = panel$panel$date[-1], ret = r), append = TRUE)
  }

  # 6. USD/KZT (NBK official rate): fx_monthly holds the rate on the EXACT month-end date only.
  #    A month-end without an official rate is left out and listed in meta (never filled).
  fx_path <- newest_fx_file(raw_dir)
  meta$fx_available <- tolower(as.character(!is.na(fx_path)))
  if (!is.na(fx_path)) {
    fx <- read.csv(fx_path, stringsAsFactors = FALSE)
    fx <- fx[!is.na(fx$usd_kzt), c("date", "usd_kzt")]
    fx_pulled <- raw_pulled_at(fx_path, manifest)
    dbWriteTable(con, "fx_daily", data.frame(fx, source = sprintf("%s (%s)", NBK_SOURCE, basename(fx_path)),
                                             pulled_at = fx_pulled), append = TRUE)

    # Hand-entered official rates fill only dates the main file lacks (the main file wins otherwise).
    manual <- read_manual_fx(raw_dir)
    manual <- if (is.null(manual)) NULL else manual[!is.na(manual$usd_kzt) & !manual$date %in% fx$date, ]
    if (!is.null(manual) && nrow(manual) > 0) {
      dbWriteTable(con, "fx_daily", data.frame(
        date = manual$date, usd_kzt = manual$usd_kzt,
        source = sprintf("%s, manual entry from %s (%s)", NBK_SOURCE, manual$source_url, manual$file),
        pulled_at = vapply(file.path(raw_dir, manual$file), raw_pulled_at, "", manifest = manifest)), append = TRUE)
      fx <- rbind(fx, manual[, c("date", "usd_kzt")])
      meta$fx_manual_dates   <- paste(manual$date, collapse = ",")
      meta$fx_manual_files   <- paste(manual$file, collapse = ",")
      meta$fx_manual_sources <- paste(manual$source_url, collapse = ",")
      meta$fx_manual_values  <- paste(manual$usd_kzt, collapse = ",")
    } else {
      meta$fx_manual_dates <- ""
    }
    common <- panel$panel$date
    have   <- common %in% fx$date
    dbWriteTable(con, "fx_monthly",
                 data.frame(date = common[have], usd_kzt = fx$usd_kzt[match(common[have], fx$date)]), append = TRUE)
    meta$fx_raw_file       <- basename(fx_path)
    meta$fx_pulled_at      <- fx_pulled
    meta$fx_offline        <- tolower(as.character(fx_offline))
    meta$fx_first_date     <- if (any(have)) common[have][1] else ""
    meta$fx_last_date      <- if (any(have)) common[have][sum(have)] else ""
    meta$fx_dates_missing_n <- sum(!have)
    meta$fx_dates_missing  <- paste(common[!have], collapse = ",")
  }

  dbWriteTable(con, "meta", data.frame(key = names(meta), value = vapply(meta, as.character, "")),
               append = TRUE)
  invisible(meta)
}

# ---- queries ----------------------------------------------------------------

# Wide panel of month-end adjusted prices (inner join on date) from an open connection.
load_panel_con <- function(con, series = names(TICKERS), start = NULL, end = NULL) {
  me <- dbGetQuery(con, "SELECT date FROM month_ends ORDER BY date")$date
  if (!is.null(start)) me <- me[me >= start]
  if (!is.null(end))   me <- me[me <= end]
  panel <- data.frame(date = me, stringsAsFactors = FALSE)
  for (nm in series) {
    m <- dbGetQuery(con, "SELECT date, adj_close FROM prices_monthly WHERE ticker = ?", params = list(nm))
    panel[[nm]] <- m$adj_close[match(panel$date, m$date)]
  }
  complete <- stats::complete.cases(panel)
  list(panel = panel[complete, , drop = FALSE], dropped = panel$date[!complete])
}

# load_panel(db, start, end): wide data frame date, SPY, BOND, SHV, BTC, GLD of month-end
# adjusted prices, plus the count and list of month-end dates dropped by the join.
# start / end are "YYYY-MM-DD" or "YYYY-MM" strings (compared as text, inclusive).
load_panel <- function(db = file.path("data", "qim.sqlite"), start = NULL, end = NULL) {
  con <- dbConnect(SQLite(), db)
  on.exit(dbDisconnect(con), add = TRUE)
  if (!is.null(end) && nchar(end) == 7) end <- paste0(end, "-31")
  out <- load_panel_con(con, names(TICKERS), start, end)
  rownames(out$panel) <- NULL
  list(panel = out$panel, n_dropped = length(out$dropped), dropped = out$dropped)
}

# All meta rows as a named list.
read_meta <- function(db = file.path("data", "qim.sqlite")) {
  con <- dbConnect(SQLite(), db)
  on.exit(dbDisconnect(con), add = TRUE)
  m <- dbGetQuery(con, "SELECT key, value FROM meta")
  as.list(setNames(m$value, m$key))
}

# Official USD/KZT rate on month-end dates (tenge per dollar), as stored in fx_monthly.
load_fx <- function(db = file.path("data", "qim.sqlite")) {
  con <- dbConnect(SQLite(), db)
  on.exit(dbDisconnect(con), add = TRUE)
  dbGetQuery(con, "SELECT date, usd_kzt FROM fx_monthly ORDER BY date")
}

# Pull (or fall back to saved files) and rebuild the database. Used by run.R.
refresh_data <- function(db = file.path("data", "qim.sqlite"), raw_dir = file.path("data", "raw"),
                         from = "2013-01-01") {
  pulled <- pull_raw(TICKERS, from = from, raw_dir = raw_dir)
  fx     <- tryCatch(pull_nbk_usdkzt(month_ends_from_raw(raw_dir), raw_dir),
                     error = function(e) { message("USD/KZT: ", conditionMessage(e)); list(offline = TRUE) })
  build_db(db, raw_dir, TICKERS, offline = pulled$offline, fx_offline = fx$offline)
}
