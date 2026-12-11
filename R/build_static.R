# R/build_static.R: build a STATIC copy of the whole product in docs/ for GitHub Pages (no R needed to view it).
# Run from the project folder with one command:   Rscript R/build_static.R
#
# How it works (no new formulas, nothing downloaded):
#   1. A temporary database is built from the saved files in data/raw (data/qim.sqlite is not touched).
#   2. The same plumber API as the local app (R/api.R) answers every request the pages can make; each answer
#      is saved, byte for byte, as a JSON file in docs/data/. docs/data/manifest.json lists every file and its
#      HTTP status.
#   3. The pages are the four local pages (www/: index, rule_lab, final, about; top menu nav.js; RU/EN switch
#      i18n.js, i18n.json) plus static_src/static_api.js, which answers the pages' fetch() calls from those JSON
#      files instead of the API. Every www/ script and the style sheet are copied unchanged.
# Precomputed: BTC weight 0%..10% (step 1%) x USD/KZT x monthly/buy-and-hold x two windows
# (full window and the paper window); calculator: 5 amounts x 2 windows x (fixed/buy-and-hold x 11 weights + rule x 3 costs). Other windows need the local app (Rscript run.R).
# R/core.R, parameters and evidence/ files are not changed.

# Text in the API answers (e.g. "−", "₸") needs a UTF-8 session; R on Windows and macOS is UTF-8 already.
if (!l10n_info()$`UTF-8`) {
  for (loc in c("C.UTF-8", "en_US.UTF-8", "English_United States.utf8")) if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", loc)))) break
  if (!l10n_info()$`UTF-8`) stop("R/build_static.R needs a UTF-8 locale (could not switch to one).", call. = FALSE)
}

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(jsonlite)
})

# R/api.R uses `%||%` (base R from 4.4; README: R 4.5.3). On older R, define the same function.
if (!exists("%||%", mode = "function")) assign("%||%", function(x, y) if (is.null(x)) y else x, envir = globalenv())

STATIC_ROOT <- local({
  a <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(a) == 1) normalizePath(file.path(dirname(sub("^--file=", "", a)), "..")) else normalizePath(".")
})
PAPER_WINDOW <- c(start = "2014-10", end = "2021-04")     # = PAPER_WINDOW in www/app.js

# Parameters of each endpoint, in the order used for file names (static_src/static_api.js uses the same order).
STATIC_PARAMS <- list(meta = character(0), honesty = character(0), rule_lab = character(0), about = character(0),
                      assets = c("start", "end"), sweep = c("start", "end", "rebalance", "currency"),
                      results = c("btc", "start", "end", "rebalance", "currency"),
                      calculator = c("amount", "btc", "strategy", "cost", "window"))

# Pages (file -> its page script) and the other www/ files copied unchanged.
STATIC_PAGES <- c(index.html = "app.js", rule_lab.html = "rule_lab.js", final.html = "final.js",
                  calculator.html = "calculator.js", about.html = "about.js")
# Calculator presets (the same lists as CALC_AMOUNTS, CALC_WINDOWS, CALC_COSTS in R/api.R). The frozen rule runs on
# 57/38/5 only (BTC 0.05) and is the only strategy with a cost; fixed and buy-and-hold: every BTC weight, cost 0.
CALC_PRESETS <- list(amount = c("usd1k", "usd10k", "usd100k", "kzt1m", "kzt5m"), window = c("full", "test"),
                     cost = c("0", "0.001", "0.005"))
STATIC_COPY  <- c(unname(STATIC_PAGES), "nav.js", "i18n.js", "i18n.json", "style.css")

static_file <- function(endpoint, params = list()) {
  keys <- STATIC_PARAMS[[endpoint]]
  vals <- vapply(keys, function(k) as.character(params[[k]]), "")
  paste0("data/", endpoint, if (length(vals)) paste0("_", paste(vals, collapse = "_")), ".json")
}

# One request straight into the router (no network, no server), as in tests/testthat/test_rule_lab.R.
static_get <- function(router, endpoint, params = list()) {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"; req$PATH_INFO <- paste0("/api/", endpoint)
  req$QUERY_STRING <- paste(names(params), vapply(params, utils::URLencode, "", reserved = TRUE), sep = "=", collapse = "&")
  if (length(params) == 0) req$QUERY_STRING <- ""
  req$SERVER_NAME <- "127.0.0.1"; req$SERVER_PORT <- "8000"; req$HTTP_HOST <- "127.0.0.1:8000"
  req$rook.input <- list(read = function(...) raw(0), rewind = function() invisible(NULL),
                         read_lines = function() character(0))
  res  <- router$call(req)
  body <- if (is.raw(res$body)) rawToChar(res$body) else paste(res$body, collapse = "")
  Encoding(body) <- "UTF-8"
  list(status = res$status, body = body)
}

# Every request the static pages can make.
static_plan <- function(first_month, last_month) {
  windows <- list(full = c(start = first_month, end = last_month), paper = PAPER_WINDOW)
  plan <- list(list(endpoint = "meta", params = list()), list(endpoint = "honesty", params = list()),
               list(endpoint = "rule_lab", params = list()), list(endpoint = "about", params = list()))
  for (w in windows) {
    plan[[length(plan) + 1]] <- list(endpoint = "assets", params = list(start = w[["start"]], end = w[["end"]]))
    for (rb in c("monthly", "none")) for (cur in c("USD", "KZT")) {
      base <- list(start = w[["start"]], end = w[["end"]], rebalance = rb, currency = cur)
      plan[[length(plan) + 1]] <- list(endpoint = "sweep", params = base)
      for (b in sprintf("%.2f", seq(0, 0.10, by = 0.01))) {
        plan[[length(plan) + 1]] <- list(endpoint = "results", params = c(list(btc = b), base))
      }
    }
  }
  for (a in CALC_PRESETS$amount) for (win in CALC_PRESETS$window) {
    for (st in c("fixed", "bh")) for (b in sprintf("%.2f", seq(0, 0.10, by = 0.01))) {
      plan[[length(plan) + 1]] <- list(endpoint = "calculator", params = list(amount = a, btc = b, strategy = st, cost = "0", window = win))
    }
    for (cst in CALC_PRESETS$cost) {
      plan[[length(plan) + 1]] <- list(endpoint = "calculator", params = list(amount = a, btc = "0.05", strategy = "rule", cost = cst, window = win))
    }
  }
  plan
}

# Page = the local page + static banner + the static fetch layer before the page script.
static_page <- function(src, page_script) {
  html <- paste(readLines(src, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  banner <- paste0('<div id="static-banner" class="banner banner-info static-banner">',
                   '<span data-i18n="static.copy">Static copy (GitHub Pages)</span>: ',
                   '<span id="static-detail" data-i18n="static.detail_default">precomputed results, no live data</span>.</div>')
  tag <- sprintf('<script src="%s"></script>', page_script)
  stopifnot(grepl("<body>", html, fixed = TRUE), grepl(tag, html, fixed = TRUE))
  html <- sub("<body>", paste0("<body>\n  ", banner), html, fixed = TRUE, useBytes = TRUE)
  html <- sub(tag, paste0('<script src="static_api.js"></script>\n  ', tag), html, fixed = TRUE, useBytes = TRUE)
  html
}

build_static <- function(root = STATIC_ROOT, out = file.path(root, "docs")) {
  old <- setwd(root); on.exit(setwd(old), add = TRUE)
  source(file.path("R", "core.R"))
  source(file.path("R", "data.R"))

  # 1. temporary database from data/raw (no download; data/qim.sqlite untouched)
  tmp_db <- tempfile(fileext = ".sqlite")
  invisible(build_db(db = tmp_db))
  on.exit(unlink(tmp_db), add = TRUE)
  Sys.setenv(QIM_DB = tmp_db, QIM_ROOT = root)
  on.exit(Sys.unsetenv(c("QIM_DB", "QIM_ROOT")), add = TRUE)
  router <- plumber::pr(file.path(root, "R", "api.R"))

  # 2. every answer as a JSON file
  if (dir.exists(out)) unlink(out, recursive = TRUE)
  dir.create(file.path(out, "data"), recursive = TRUE)
  meta <- fromJSON(static_get(router, "meta")$body)
  plan <- static_plan(meta$first_month, meta$last_month)
  status <- list()
  for (p in plan) {
    f <- static_file(p$endpoint, p$params)
    r <- static_get(router, p$endpoint, p$params)
    con <- file(file.path(out, f), open = "wb"); writeBin(charToRaw(enc2utf8(r$body)), con); close(con)
    status[[f]] <- r$status
  }

  windows <- list(full = list(start = meta$first_month, end = meta$last_month),
                  paper = list(start = PAPER_WINDOW[["start"]], end = PAPER_WINDOW[["end"]]))
  manifest <- list(built_at_utc = format(Sys.time(), "%Y-%m-%d %H:%M:%S", tz = "UTC"),
                   commit = tryCatch(system2("git", c("rev-parse", "HEAD"), stdout = TRUE), error = function(e) NA),
                   data_pulled_on = substr(meta$pulled_at$SPY, 1, 10),
                   windows = windows, btc_weights = sprintf("%.2f", seq(0, 0.10, by = 0.01)),
                   params = STATIC_PARAMS, files = status)
  writeLines(toJSON(manifest, auto_unbox = TRUE, pretty = TRUE), file.path(out, "data", "manifest.json"))

  # 3. pages: the four local pages (top menu: www/nav.js), each with the static fetch layer
  for (pg in names(STATIC_PAGES)) {
    writeLines(static_page(file.path(root, "www", pg), STATIC_PAGES[[pg]]), file.path(out, pg), useBytes = TRUE)
  }
  for (f in STATIC_COPY) file.copy(file.path(root, "www", f), file.path(out, f))
  dir.create(file.path(out, "vendor"))
  file.copy(list.files(file.path(root, "www", "vendor"), full.names = TRUE), file.path(out, "vendor"))
  file.copy(file.path(root, "static_src", "static_api.js"), file.path(out, "static_api.js"))
  file.create(file.path(out, ".nojekyll"))                 # serve files as they are (no Jekyll)

  if (any(unlist(status) >= 500)) stop("Server error in: ", paste(names(status)[unlist(status) >= 500], collapse = ", "), call. = FALSE)
  n_ok <- sum(unlist(status) == 200)
  cat(sprintf("Static site in %s: %d JSON answers (%d with HTTP 200, %d with an error message), pages %s.\n",
              out, length(status), n_ok, length(status) - n_ok, paste(names(STATIC_PAGES), collapse = ", ")))
  invisible(status)
}

if (sys.nframe() == 0) build_static()
