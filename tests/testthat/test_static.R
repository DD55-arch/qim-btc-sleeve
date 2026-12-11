# Static copy (docs/, GitHub Pages; R/build_static.R): every number in docs/ equals its source.
#   GA1 pages: each docs/data JSON = the local API's answer for the same request (byte for byte), and the
#   headline numbers are recomputed here from data/raw with core.R.
#   Rule Lab and About: equal to the evidence files, trials.csv, forward_ledger.csv, RESULT_CARD.md, RULE_CARD.md.
#   Pages and scripts: the local www/ files, unchanged, plus the static fetch layer (no maths).
# If this fails after a change to the app or the evidence, rebuild with: Rscript R/build_static.R

root <- normalizePath(file.path("..", ".."))
docs <- file.path(root, "docs")
skip_if_not(dir.exists(docs), "docs/ not built: run Rscript R/build_static.R")

if (!exists("%||%", mode = "function")) `%||%` <- function(x, y) if (is.null(x)) y else x   # base R >= 4.4
for (loc in c("C.UTF-8", "en_US.UTF-8")) if (!l10n_info()$`UTF-8`) suppressWarnings(Sys.setlocale("LC_CTYPE", loc))

source(file.path(root, "R", "build_static.R"))          # static_get(), static_file(), static_page(); does not build
# md_section(): tests/testthat/helper_md.R
man  <- jsonlite::fromJSON(file.path(docs, "data", "manifest.json"), simplifyVector = FALSE)
read_txt <- function(f) { x <- readBin(f, "raw", file.info(f)$size); y <- rawToChar(x); Encoding(y) <- "UTF-8"; y }
docj <- function(f) jsonlite::fromJSON(file.path(docs, f), simplifyVector = FALSE)

test_that("manifest: 352 answers, all HTTP 200, every file present, no stray data file", {
  st <- unlist(man$files)
  expect_equal(length(st), 4 + 2 + 2 * 2 * 2 + 2 * 2 * 2 * 11 +   # meta, honesty, rule_lab, about; assets; sweep; results
                 5 * 2 * (2 * 11 + 3))                            # calculator: amounts x windows x (fixed/bh x weights + rule x costs)
  expect_true(all(st == 200))
  expect_true(all(file.exists(file.path(docs, names(st)))))
  on_disk <- paste0("data/", setdiff(list.files(file.path(docs, "data")), "manifest.json"))
  expect_setequal(on_disk, names(st))
  expect_equal(unlist(man$btc_weights), sprintf("%.2f", seq(0, 0.10, by = 0.01)))
})

test_that("every docs/data answer equals the local API answer for the same request (from data/raw)", {
  old <- setwd(root); on.exit(setwd(old), add = TRUE)
  suppressPackageStartupMessages({ library(DBI); library(RSQLite) })
  source(file.path(root, "R", "data.R"))
  tmp_db <- tempfile(fileext = ".sqlite"); invisible(build_db(db = tmp_db)); on.exit(unlink(tmp_db), add = TRUE)
  Sys.setenv(QIM_DB = tmp_db); on.exit(Sys.unsetenv("QIM_DB"), add = TRUE)
  router <- plumber::pr(file.path(root, "R", "api.R"))

  meta <- jsonlite::fromJSON(static_get(router, "meta")$body)
  plan <- static_plan(meta$first_month, meta$last_month)
  expect_setequal(vapply(plan, function(p) static_file(p$endpoint, p$params), ""), names(man$files))
  for (p in plan) {
    f <- static_file(p$endpoint, p$params)
    r <- static_get(router, p$endpoint, p$params)
    expect_equal(r$status, man$files[[f]], info = f)
    if (p$endpoint == "meta") {                           # built_at_utc = when the database was built: differs
      a <- jsonlite::fromJSON(r$body, simplifyVector = FALSE); b <- docj(f)
      a$built_at_utc <- NULL; b$built_at_utc <- NULL
      expect_identical(b, a, info = f)
    } else {
      expect_identical(read_txt(file.path(docs, f)), r$body, info = f)
    }
  }
})

test_that("GA1 headline numbers in docs/ recomputed from data/raw with core.R (USD, both windows, all weights)", {
  old <- setwd(root); on.exit(setwd(old), add = TRUE)
  source(file.path(root, "R", "core.R"))
  tmp_db <- tempfile(fileext = ".sqlite"); invisible(build_db(db = tmp_db)); on.exit(unlink(tmp_db), add = TRUE)
  panel <- load_panel(tmp_db)$panel
  R <- data.frame(SPY = simple_returns(panel$SPY), BOND = simple_returns(panel$BOND), BTC = simple_returns(panel$BTC))
  m <- substr(panel$date[-1], 1, 7)
  for (w in man$windows) for (rb in c("monthly", "none")) for (b in seq(0, 0.10, by = 0.01)) {
    i <- which(m >= w$start & m <= w$end)
    p  <- portfolio_returns(R[i, ], weights_60_40(b), rb)
    p0 <- portfolio_returns(R[i, ], weights_60_40(0), rb)
    f <- static_file("results", list(btc = sprintf("%.2f", b), start = w$start, end = w$end, rebalance = rb, currency = "USD"))
    h <- docj(f)$headline
    expect_equal(h$max_drawdown, max_drawdown(p)$max_drawdown, tolerance = 1e-12, info = f)
    expect_equal(h$max_drawdown_6040, max_drawdown(p0)$max_drawdown, tolerance = 1e-12, info = f)
    expect_equal(h$cagr, cagr(p), tolerance = 1e-12, info = f)
    expect_equal(h$vol_annual, vol_annual(p), tolerance = 1e-12, info = f)
  }
})

test_that("Rule Lab data in docs/ equals the evidence files, trials.csv, forward_ledger.csv and RESULT_CARD.md", {
  j  <- docj("data/rule_lab.json")
  ev <- function(f) read.csv(file.path(root, "evidence", f), stringsAsFactors = FALSE, check.names = FALSE)
  num <- function(v) vapply(v, function(x) if (is.null(x)) NA_real_ else as.numeric(x), 0)
  chr <- function(v) vapply(v, function(x) if (is.null(x)) NA_character_ else as.character(x), "")
  same <- function(api, file, info) for (k in names(file)) {
    if (is.numeric(file[[k]]) || is.logical(file[[k]])) expect_identical(num(api[[k]]), as.numeric(file[[k]]), info = paste(info, k))
    else expect_identical(chr(api[[k]]), file[[k]], info = paste(info, k))
  }
  e1 <- rbind(ev("E1_performance.csv"), ev("test_E1_performance.csv"))
  for (s in j$samples) {
    bench <- e1[e1$sample == s$sample & e1$series == "Benchmark 57/38/5", ]
    net   <- e1[e1$sample == s$sample & grepl("net 0.1%", e1$series, fixed = TRUE), ]
    for (k in c("cagr", "vol", "sharpe", "sharpe_se", "mdd")) {
      expect_identical(as.numeric(s$benchmark[[k]]), bench[[k]], info = paste(s$sample, k))
      expect_identical(as.numeric(s$costs$c01$rule[[k]]), net[[k]], info = paste(s$sample, k))
    }
  }
  tr <- read.csv(file.path(root, "trials.csv"), stringsAsFactors = FALSE)
  expect_equal(as.numeric(j$trials$total), nrow(tr))
  w <- ev("wealth_series.csv")
  expect_identical(num(j$wealth$c01), w[["rule_net_0.001"]])
  expect_identical(num(j$wealth$benchmark), w$benchmark)
  expect_equal(j$verdict$text, md_section(file.path(root, "RESULT_CARD.md"), "Verdict"))

  same(j$final$diagnostics, ev("diagnostics.csv"), "diagnostics")
  same(j$final$rolling_corr, ev("rolling_corr.csv"), "rolling_corr")
  same(j$final$rolling_vol, ev("rolling_vol.csv"), "rolling_vol")
  same(j$final$fresh_e1, ev(file.path("fresh", "E1.csv")), "fresh E1")
  m <- read.csv(file.path(root, "evidence", "fresh", "monthly.csv"), stringsAsFactors = FALSE)
  expect_equal(num(j$final$fresh_wealth$rule_net), c(1, cumprod(1 + m$net[m$evaluated])), tolerance = 1e-14)
  expect_equal(num(j$final$fresh_wealth$buy_hold), c(1, cumprod(1 + m$r[m$evaluated])), tolerance = 1e-14)
  led <- read.csv(file.path(root, "forward_ledger.csv"), stringsAsFactors = FALSE,
                  colClasses = c(date = "character", data_through = "character", commit_hash = "character"))
  same(j$final$ledger, led, "ledger")
})

test_that("About page data comes from RULE_CARD.md and RESULT_CARD.md; links point to the repository", {
  a <- docj("data/about.json")
  expect_equal(a$verdict, md_section(file.path(root, "RESULT_CARD.md"), "Verdict"))
  expect_equal(a$question_rule, md_section(file.path(root, "RULE_CARD.md"), "R1 Question"))
  urls <- vapply(a$links, `[[`, "", "url")
  expect_true(all(startsWith(urls, "https://github.com/DD55-arch/qim-btc-sleeve/")))
  expect_true(any(grepl("RULE_CARD.md$", urls)) && any(grepl("RESULT_CARD.md$", urls)))
})

test_that("pages are the local pages: scripts, style.css and vendor/ unchanged; no maths in docs/*.js", {
  expect_setequal(names(STATIC_PAGES), c("index.html", "rule_lab.html", "final.html", "calculator.html", "about.html"))
  for (f in c("app.js", "rule_lab.js", "final.js", "calculator.js", "about.js", "nav.js", "style.css",
              file.path("vendor", list.files(file.path(root, "www", "vendor"))))) {
    expect_identical(unname(tools::md5sum(file.path(docs, f))), unname(tools::md5sum(file.path(root, "www", f))), info = f)
  }
  expect_identical(unname(tools::md5sum(file.path(docs, "static_api.js"))), unname(tools::md5sum(file.path(root, "static_src", "static_api.js"))))
  for (pg in names(STATIC_PAGES)) {
    expect_identical(read_txt(file.path(docs, pg)), paste0(static_page(file.path(root, "www", pg), STATIC_PAGES[[pg]]), "\n"), info = pg)
  }
  for (f in list.files(docs, pattern = "\\.js$", full.names = TRUE)) {
    hits <- grep("Math\\.|reduce\\(|- 1\\)", readLines(f, warn = FALSE), value = TRUE)
    expect_equal(length(hits), 0, info = paste(basename(f), ":", paste(hits, collapse = " | ")))
  }
  expect_true(file.exists(file.path(docs, ".nojekyll")))
})
