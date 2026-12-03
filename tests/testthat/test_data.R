# Tests for R/data.R (AGENTS.md sections 4 and 6): T13 on real data, month-end rule, file choice,
# offline fallback, and checks that the database matches the raw files.
# Real-data tests need data/raw/ and data/qim.sqlite (built by run.R); they are skipped otherwise.

root <- normalizePath(file.path("..", ".."))
raw  <- file.path(root, "data", "raw")
db   <- file.path(root, "data", "qim.sqlite")
source(file.path(root, "R", "core.R"))
local({ old <- setwd(root); on.exit(setwd(old)); source(file.path("R", "data.R")) })

# An empty temporary folder for file-handling tests.
temp_raw <- function() {
  d <- tempfile("raw_")
  dir.create(d)
  d
}

test_that("T13 real data: BTC-USD fell about 76.6% from the Nov 2021 peak to the Nov 2022 trough", {
  btc_file <- newest_raw_file("BTC-USD", raw)
  skip_if(is.na(btc_file), "no BTC-USD raw file")
  # Real data (not synthetic): daily adjusted closes, 1 Nov 2021 to 30 Nov 2022.
  # The assignment figure is peak-to-trough on DAILY closes; month-end prices give a smaller fall (about -70%).
  btc <- read.csv(btc_file, stringsAsFactors = FALSE)
  w   <- btc[btc$date >= "2021-11-01" & btc$date <= "2022-11-30", ]
  dd  <- max_drawdown(simple_returns(w$adj_close), w$date[-1])
  expect_equal(dd$max_drawdown, -0.766, tolerance = 0.01 / 0.766)   # +/- 1 pp
  expect_match(dd$peak_date, "^2021-11")
  expect_match(dd$trough_date, "^2022-11")
})

test_that("complete_month_ends: last SPY trading day of each complete month only", {
  # SYNTHETIC trading dates; pull on 5 Mar 2024, so March is not complete yet
  d <- c("2024-01-30", "2024-01-31", "2024-02-28", "2024-02-29", "2024-03-01")
  expect_equal(complete_month_ends(d, "2024-03-05"), as.Date(c("2024-01-31", "2024-02-29")))
  # A pull on 1 Mar 2024 already counts February as complete (its last day is before the pull date)
  expect_equal(complete_month_ends(d[1:4], "2024-03-01"), as.Date(c("2024-01-31", "2024-02-29")))
})

test_that("newest_raw_file / newest_fx_file pick the newest dated pull; the QIM file only if nothing newer", {
  # SYNTHETIC empty files: only the names matter here
  d <- temp_raw()
  for (f in c("yahoo_SPY_2026-01-01.csv", "yahoo_SPY_2026-02-01.csv", "yahoo_BTC-USD_2026-01-15.csv",
              "nbk_USDKZT_kzt_lab_2026-09-30.csv", "nbk_USDKZT_2026-10-19.csv", "nbk_USDKZT_manual_2023-07-31.csv")) {
    file.create(file.path(d, f))
  }
  expect_equal(basename(newest_raw_file("SPY", d)), "yahoo_SPY_2026-02-01.csv")
  expect_equal(basename(newest_raw_file("BTC-USD", d)), "yahoo_BTC-USD_2026-01-15.csv")
  expect_true(is.na(newest_raw_file("GLD", d)))
  expect_equal(basename(newest_fx_file(d)), "nbk_USDKZT_2026-10-19.csv")
  file.remove(file.path(d, "nbk_USDKZT_2026-10-19.csv"))
  expect_equal(basename(newest_fx_file(d)), "nbk_USDKZT_kzt_lab_2026-09-30.csv")   # manual file never chosen
})

test_that("Offline NBK: a failed download uses today's saved pull, the QIM file only if no pull exists", {
  # SYNTHETIC files; port 9 on this computer refuses connections, which simulates a missing network
  d <- temp_raw()
  dead <- "http://127.0.0.1:9/rates?fdate=%s"
  writeLines("date,usd_kzt\n2026-09-29,441.77", file.path(d, "nbk_USDKZT_kzt_lab_2026-09-30.csv"))
  today_file <- file.path(d, sprintf("nbk_USDKZT_%s.csv", format(Sys.Date(), "%Y-%m-%d")))
  writeLines("date,usd_kzt\n2026-09-30,439.37", today_file)

  res <- suppressWarnings(suppressMessages(pull_nbk_usdkzt(as.Date("2026-09-30"), d, base_url = dead)))
  expect_true(res$offline)
  expect_equal(basename(res$file), basename(today_file))

  file.remove(today_file)
  res <- suppressWarnings(suppressMessages(pull_nbk_usdkzt(as.Date("2026-09-30"), d, base_url = dead)))
  expect_true(res$offline)
  expect_equal(basename(res$file), "nbk_USDKZT_kzt_lab_2026-09-30.csv")
  expect_false(file.exists(file.path(d, "MANIFEST.csv")))      # nothing new was written
})

test_that("Offline Yahoo: a failed download uses the newest saved file and sets offline", {
  skip_if_not_installed("quantmod")
  # SYNTHETIC saved file; a proxy on a closed local port makes the download fail
  d <- temp_raw()
  writeLines("date,open,high,low,close,adj_close,volume\n2026-01-02,1,1,1,1,1,1", file.path(d, "yahoo_SPY_2026-01-02.csv"))
  old <- Sys.getenv(c("https_proxy", "http_proxy"), unset = NA)
  Sys.setenv(https_proxy = "http://127.0.0.1:9", http_proxy = "http://127.0.0.1:9")
  on.exit(for (k in names(old)) if (is.na(old[[k]])) Sys.unsetenv(k) else do.call(Sys.setenv, setNames(list(old[[k]]), k)))
  res <- suppressWarnings(suppressMessages(pull_raw(c(SPY = "SPY"), raw_dir = d)))
  expect_true(res$offline)
  expect_equal(basename(res$files[["SPY"]]), "yahoo_SPY_2026-01-02.csv")
  expect_equal(length(list.files(d)), 1)                        # no new raw file, no MANIFEST row
})

test_that("Database matches the raw files (real data)", {
  skip_if_not(file.exists(db), "data/qim.sqlite not built yet: run Rscript run.R first")
  p   <- load_panel(db)$panel
  con <- DBI::dbConnect(RSQLite::SQLite(), db)
  on.exit(DBI::dbDisconnect(con))
  meta <- read_meta(db)

  expect_false(anyNA(p))
  expect_true(nrow(p) >= 24)

  # Month-ends are SPY trading days; ETF and BTC month-end prices equal the raw daily adjusted close that day.
  spy <- read.csv(file.path(raw, meta$raw_file_SPY), stringsAsFactors = FALSE)
  btc <- read.csv(file.path(raw, meta$raw_file_BTC), stringsAsFactors = FALSE)
  expect_true(all(p$date %in% spy$date))
  expect_equal(p$SPY, spy$adj_close[match(p$date, spy$date)])
  expect_equal(p$BTC, btc$adj_close[match(p$date, btc$date)])

  # A stored monthly return equals the ratio of two raw prices.
  r <- DBI::dbGetQuery(con, "SELECT date, ret FROM returns_monthly WHERE ticker = 'SPY' ORDER BY date")
  expect_equal(r$ret[1], spy$adj_close[spy$date == r$date[1]] / spy$adj_close[spy$date == p$date[1]] - 1)

  # USD/KZT on every month-end of the panel; 2023-07-31 comes from the hand-entered file.
  fx <- load_fx(db)
  expect_true(all(p$date %in% fx$date))
  expect_equal(fx$usd_kzt[fx$date == "2023-07-31"], 445.68)
  expect_equal(meta$fx_manual_dates, "2023-07-31")
})

test_that("Every raw file we created is listed in MANIFEST.csv with the right row count", {
  skip_if_not(file.exists(file.path(raw, "MANIFEST.csv")), "no MANIFEST.csv")
  man   <- read.csv(file.path(raw, "MANIFEST.csv"), stringsAsFactors = FALSE)
  files <- list.files(raw, pattern = "^(yahoo_|nbk_USDKZT_\\d|nbk_USDKZT_manual_).*\\.csv$")
  expect_true(all(files %in% man$file))
  for (f in files) {
    expect_equal(nrow(read.csv(file.path(raw, f))), man$rows[man$file == f][1], info = f)
  }
})
