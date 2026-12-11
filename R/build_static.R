# R/build_static.R: build a STATIC copy of the whole product in docs/ for GitHub Pages (no R needed to view it).
# Run from the project folder with one command:   Rscript R/build_static.R
#
# How it works (no new formulas, nothing downloaded):
#   1. A temporary database is built from the saved files in data/raw (data/qim.sqlite is not touched).
#   2. The same plumber API as the local app (R/api.R) answers every request the pages can make; each answer
#      is saved, byte for byte, as a JSON file in docs/data/. docs/data/manifest.json lists every file and its
#      HTTP status.
#   3. The pages are the local pages (www/, with the RU/EN switch: i18n.js, i18n.json) plus static_src/static_api.js, which answers the pages' fetch()
#      calls from those JSON files instead of the API. app.js and rule_lab.js are copied unchanged.
# Precomputed: BTC weight 0%..10% (step 1%) x USD/KZT x monthly/buy-and-hold x two windows
# (full window and the paper window). Other windows need the local app (Rscript run.R).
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
REPO_URL  <- "https://github.com/DD55-arch/qim-btc-sleeve"
PAGES_URL <- "https://dd55-arch.github.io/qim-btc-sleeve/"
BRANCH    <- "ga2"
PAPER_WINDOW <- c(start = "2014-10", end = "2021-04")     # = PAPER_WINDOW in www/app.js

# Parameters of each endpoint, in the order used for file names (static_src/static_api.js uses the same order).
STATIC_PARAMS <- list(meta = character(0), honesty = character(0), rule_lab = character(0),
                      assets = c("start", "end"), sweep = c("start", "end", "rebalance", "currency"),
                      results = c("btc", "start", "end", "rebalance", "currency"))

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
               list(endpoint = "rule_lab", params = list()))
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
  plan
}

# Text of a "## Heading" section of a Markdown file (up to the next "## "), HTML comment lines left out.
md_section <- function(path, heading) {
  x <- readLines(path, warn = FALSE, encoding = "UTF-8")
  s <- grep(paste0("^## ", heading), x)
  if (length(s) != 1) return("")
  nxt <- grep("^## ", x); nxt <- nxt[nxt > s]
  body <- x[(s + 1):(if (length(nxt)) nxt[1] - 1 else length(x))]
  trimws(paste(body[!grepl("^<!--.*-->$", trimws(body))], collapse = "\n"))
}

# Page = the local page + static banner + the static fetch layer before the page script.
static_page <- function(src, page_script) {
  html <- paste(readLines(src, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  banner <- paste0('<div id="static-banner" class="banner banner-info static-banner">',
                   '<span data-i18n="static.copy">Static copy (GitHub Pages)</span>: ',
                   '<span id="static-detail" data-i18n="static.detail_default">precomputed results, no live data</span>. ',
                   '<a href="index.html" data-i18n="common.nav_main">Bitcoin Sleeve Lab</a> &middot; ',
                   '<a href="rule_lab.html" data-i18n="common.nav_rule_lab">Rule Lab</a> &middot; ',
                   '<a href="about.html" data-i18n="common.nav_about">About</a></div>')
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

  # About page data: text taken from the project files, not typed here.
  rl <- fromJSON(file.path(out, "data", "rule_lab.json"), simplifyVector = FALSE)
  about <- list(
    question_ga1 = "What does adding 0-10% Bitcoin do to a 60/40 stock-bond portfolio's return, volatility and worst fall?",
    question_rule = md_section(file.path(root, "RULE_CARD.md"), "R1 Question"),
    rule_sentence = paste0("At the end of each month, hold min(1, 10% / sigma_hat) of the 57% SPY / 38% BOND / 5% BTC portfolio ",
                           "for the next month and the rest in SHV (cash), where sigma_hat = standard deviation of the ",
                           "portfolio's last 12 monthly returns x sqrt(12); cost 0.1% per unit of turnover; no leverage."),
    verdict = rl$verdict$text,
    verdict_source = "RESULT_CARD.md, section Verdict",
    links = list(list(label = "RULE_CARD.md", url = sprintf("%s/blob/%s/RULE_CARD.md", REPO_URL, BRANCH)),
                 list(label = "RESULT_CARD.md", url = sprintf("%s/blob/%s/RESULT_CARD.md", REPO_URL, BRANCH)),
                 list(label = "DECISIONS.md", url = sprintf("%s/blob/%s/DECISIONS.md", REPO_URL, BRANCH)),
                 list(label = "Repository (branch ga2)", url = sprintf("%s/tree/%s", REPO_URL, BRANCH))),
    local_app = "Rscript run.R (full app with any start and end month; see README.md)",
    note = "Historical simulation, not a forecast, not investment advice.")
  writeLines(toJSON(about, auto_unbox = TRUE, pretty = TRUE), file.path(out, "data", "about.json"), useBytes = TRUE)

  windows <- list(full = list(start = meta$first_month, end = meta$last_month),
                  paper = list(start = PAPER_WINDOW[["start"]], end = PAPER_WINDOW[["end"]]))
  manifest <- list(built_at_utc = format(Sys.time(), "%Y-%m-%d %H:%M:%S", tz = "UTC"),
                   commit = tryCatch(system2("git", c("rev-parse", "HEAD"), stdout = TRUE), error = function(e) NA),
                   data_pulled_on = substr(meta$pulled_at$SPY, 1, 10),
                   windows = windows, btc_weights = sprintf("%.2f", seq(0, 0.10, by = 0.01)),
                   params = STATIC_PARAMS, files = status)
  writeLines(toJSON(manifest, auto_unbox = TRUE, pretty = TRUE), file.path(out, "data", "manifest.json"))

  # 3. pages
  writeLines(static_page(file.path(root, "www", "index.html"), "app.js"), file.path(out, "index.html"), useBytes = TRUE)
  writeLines(static_page(file.path(root, "www", "rule_lab.html"), "rule_lab.js"), file.path(out, "rule_lab.html"), useBytes = TRUE)
  for (f in c("app.js", "rule_lab.js", "i18n.js", "i18n.json", "style.css")) file.copy(file.path(root, "www", f), file.path(out, f))
  dir.create(file.path(out, "vendor"))
  file.copy(list.files(file.path(root, "www", "vendor"), full.names = TRUE), file.path(out, "vendor"))
  for (f in c("static_api.js", "about.html", "about.js")) file.copy(file.path(root, "static_src", f), file.path(out, f))
  file.create(file.path(out, ".nojekyll"))                 # serve files as they are (no Jekyll)

  if (any(unlist(status) >= 500)) stop("Server error in: ", paste(names(status)[unlist(status) >= 500], collapse = ", "), call. = FALSE)
  n_ok <- sum(unlist(status) == 200)
  cat(sprintf("Static site in %s: %d JSON answers (%d with HTTP 200, %d with an error message), pages index.html, rule_lab.html, about.html.\n",
              out, length(status), n_ok, length(status) - n_ok))
  invisible(status)
}

if (sys.nframe() == 0) build_static()
