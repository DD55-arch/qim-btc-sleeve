# RU / EN language switch (www/i18n.js, www/i18n.json; copied to docs/ by R/build_static.R).
# 1. Every key exists in both languages; every key the pages use exists; every key is used.
# 2. Russian text has exactly the same numbers as the English text (keys, phrases, patterns).
# 3. Every sentence from the data or the API that the pages show has a Russian version.
# 4. Team texts stay in English; their Russian summaries match the current team text and add no numbers.
# 5. In a real browser, switching the language changes no number and no chart (tests/browser/i18n_numbers.js;
#    skipped if Node.js or Playwright is not installed).

root <- normalizePath(file.path("..", ".."))
for (loc in c("C.UTF-8", "en_US.UTF-8")) if (!l10n_info()$`UTF-8`) suppressWarnings(Sys.setlocale("LC_CTYPE", loc))
d <- jsonlite::fromJSON(file.path(root, "www", "i18n.json"), simplifyVector = FALSE)
read_utf8 <- function(f) paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")

numbers_of <- function(x) sort(regmatches(x, gregexpr("(?:−|[+-])?\\d+(?:[.,]\\d+)*", x, perl = TRUE))[[1]])

# Same rule as I18N.tr in www/i18n.js: exact phrase, else the first matching pattern ($n = matched part, itself translated).
i18n_tr <- function(s) {
  if (!nzchar(s)) return(s)
  if (!is.null(d$phrases[[s]])) return(d$phrases[[s]])
  for (p in d$patterns) {
    m <- regmatches(s, regexec(p$re, s, perl = TRUE))[[1]]
    if (length(m) == 0) next
    pos <- gregexpr("\\$\\d", p$ru)[[1]]
    if (pos[1] == -1) return(p$ru)
    out <- ""; last <- 1
    for (st in pos) {
      g <- as.integer(substr(p$ru, st + 1, st + 1))
      out <- paste0(out, substr(p$ru, last, st - 1), i18n_tr(if (g + 1 <= length(m)) m[g + 1] else ""))
      last <- st + 2
    }
    return(paste0(out, substr(p$ru, last, nchar(p$ru))))
  }
  s
}
covered <- function(s) !is.null(d$phrases[[s]]) || any(vapply(d$patterns, function(p) grepl(p$re, s, perl = TRUE), TRUE))

test_that("every key exists in both languages; phrases, patterns and team texts are complete", {
  expect_equal(unlist(d$languages), c("en", "ru"))
  expect_equal(d$default, "en")
  expect_gt(length(d$ui), 150)
  for (k in names(d$ui)) {
    expect_true(is.character(d$ui[[k]]$en) && nzchar(d$ui[[k]]$en), info = paste(k, "en"))
    expect_true(is.character(d$ui[[k]]$ru) && nzchar(d$ui[[k]]$ru), info = paste(k, "ru"))
  }
  for (k in names(d$phrases)) expect_true(nzchar(d$phrases[[k]]), info = k)
  for (p in d$patterns) {
    expect_true(nzchar(p$re) && nzchar(p$ru), info = p$name)
    expect_error(regexec(p$re, "x", perl = TRUE), NA)
  }
  for (k in names(d$team)) expect_true(nzchar(d$team[[k]]$en) && nzchar(d$team[[k]]$ru_summary), info = k)
})

test_that("every key used by the pages exists, and every key in i18n.json is used", {
  files <- c(list.files(file.path(root, "www"), pattern = "\\.(html|js)$", full.names = TRUE),
             list.files(file.path(root, "static_src"), full.names = TRUE), file.path(root, "R", "build_static.R"))
  src <- paste(vapply(files, read_utf8, ""), collapse = "\n")
  used <- unique(c(
    regmatches(src, gregexpr('data-i18n(?:-html|-title)?="\\K[^"]+', src, perl = TRUE))[[1]],
    regmatches(src, gregexpr('I18N\\.t\\("\\K[^"]+', src, perl = TRUE))[[1]],
    regmatches(src, gregexpr('setAttribute\\("data-i18n(?:-title)?", "\\K[^"]+', src, perl = TRUE))[[1]],
    regmatches(src, gregexpr('\\["?\\K(?:app|common|rl|nav|fin|calc)\\.[a-z0-9_]+(?=")', src, perl = TRUE))[[1]],   # keys in label lists
    regmatches(src, gregexpr(': "\\K(?:fin)\\.[a-z0-9_]+(?=")', src, perl = TRUE))[[1]]))                       # EXPLAIN map in final.js
  expect_true(length(used) > 100)
  missing <- setdiff(used, names(d$ui))
  expect_equal(missing, character(0))
  unused <- Filter(function(k) !grepl(paste0('"', k, '"'), src, fixed = TRUE), names(d$ui))
  expect_equal(unused, character(0))
})

test_that("English text in the HTML equals the English text in i18n.json", {
  html <- file.path(root, "www", c("index.html", "rule_lab.html", "final.html", "calculator.html", "about.html"))
  for (f in html) {
    s <- read_utf8(f)
    m <- regmatches(s, gregexpr('data-i18n="([^"]+)"[^>]*>([^<]*)<', s, perl = TRUE))[[1]]
    expect_gt(length(m), 5)
    for (x in m) {
      key <- sub('^data-i18n="([^"]+)".*$', "\\1", x)
      txt <- sub('^[^>]*>([^<]*)<$', "\\1", x)
      if (key == "common.loading" || !nzchar(trimws(txt))) next
      expect_equal(gsub("\\s+", " ", trimws(txt)), gsub("\\s+", " ", trimws(d$ui[[key]]$en)), info = paste(basename(f), key))
    }
  }
})

test_that("Russian text keeps exactly the numbers of the English text", {
  for (k in names(d$ui)) expect_identical(numbers_of(d$ui[[k]]$ru), numbers_of(d$ui[[k]]$en), info = k)
  for (k in names(d$phrases)) expect_identical(numbers_of(d$phrases[[k]]), numbers_of(k), info = k)
  for (p in d$patterns) {
    ru_fixed <- gsub("\\$\\d", "", p$ru)
    expect_equal(numbers_of(ru_fixed), character(0), info = p$name)       # numbers come only from $1, $2, ...
    n_groups <- lengths(regmatches(p$re, gregexpr("(?<!\\\\)\\((?!\\?)", p$re, perl = TRUE)))
    used <- as.integer(sub("\\$", "", regmatches(p$ru, gregexpr("\\$\\d", p$ru))[[1]]))
    expect_setequal(used, seq_len(n_groups))                              # every matched part is copied
  }
  for (k in names(d$team)) expect_equal(numbers_of(d$team[[k]]$ru_summary), character(0), info = k)
})

test_that("every sentence from the data or the API shown on the pages has Russian text with the same numbers", {
  docs <- file.path(root, "docs", "data")
  skip_if_not(dir.exists(docs), "docs/ not built: run Rscript R/build_static.R")
  j <- function(f) jsonlite::fromJSON(file.path(docs, f), simplifyVector = FALSE)
  shown <- character(0)
  h <- j("honesty.json")
  shown <- c(shown, h$frequency, h$risk_free, h$dates_dropped_note, h$survivorship, h$paper_caveat, h$currency,
             vapply(h$sources, `[[`, "", "source"), vapply(h$sources, `[[`, "", "adjusted"),
             unlist(h$fx[c("series", "source", "used_on", "timing_note", "dates_missing_note", "manual_note", "not_used")]))
  if (isTRUE(h$offline)) shown <- c(shown, h$offline_banner)
  for (f in list.files(docs, pattern = "^results_")) {
    r <- j(f)
    shown <- c(shown, r$headline$sentence, r$headline$detail, r$window$label, unlist(r$currency_note))
  }
  rl <- j("rule_lab.json")
  tickers <- c("SPY", "BOND", "BTC")
  shown <- c(shown, unlist(rl$cost_labels), rl$note, unlist(rl$final$diagnostics$test),
             setdiff(unlist(rl$final$diagnostics$series), tickers), unlist(rl$final$fresh_e1$series), "Portfolio 57/38/5")
  a <- j("about.json")
  shown <- c(shown, a$question_ga1, a$rule_sentence, a$verdict_source, a$local_app,
             Filter(function(x) !grepl("\\.md$", x), vapply(a$links, `[[`, "", "label")))
  shown <- unique(shown[nzchar(shown)])
  expect_gt(length(shown), 40)
  for (s in shown) {
    expect_true(covered(s), info = s)                 # an explicit entry (some stay the same: "USD", "ARCH-LM (n*R^2)")
    expect_identical(numbers_of(i18n_tr(s)), numbers_of(s), info = s)
  }
  # error messages of the local app (Rscript run.R) for a bad window
  for (s in c("The window has 12 months; at least 24 are needed.", "start (2020-01) must be before end (2019-01).",
              "The window must lie between 2014-10 and 2026-09.")) {
    expect_true(covered(s), info = s)
    expect_identical(numbers_of(i18n_tr(s)), numbers_of(s), info = s)
  }
})

test_that("team texts stay in English; the Russian summaries were written for the current text", {
  expect_equal(d$team$verdict$en, md_section(file.path(root, "RESULT_CARD.md"), "Verdict"))        # tests/testthat/helper_md.R
  expect_equal(d$team$question_rule$en, md_section(file.path(root, "RULE_CARD.md"), "R1 Question"))
  expect_equal(d$ui[["common.translation"]]$ru, "перевод / translation")
  js <- read_utf8(file.path(root, "www", "rule_lab.js"))
  expect_true(grepl('I18N.team("verdict", d.verdict.text)', js, fixed = TRUE))       # shown as written + summary
  expect_null(d$phrases[[d$team$verdict$en]])                                          # never translated as a phrase
})

test_that("docs/ has the same switch as the local app (i18n.js, i18n.json copied unchanged)", {
  skip_if_not(dir.exists(file.path(root, "docs")), "docs/ not built")
  for (f in c("i18n.js", "i18n.json")) {
    expect_identical(unname(tools::md5sum(file.path(root, "docs", f))), unname(tools::md5sum(file.path(root, "www", f))), info = f)
  }
  for (p in c("index.html", "rule_lab.html", "final.html", "calculator.html", "about.html")) {
    s <- read_utf8(file.path(root, "docs", p))
    expect_true(grepl('<script src="i18n.js"></script>', s, fixed = TRUE), info = p)
  }
})

test_that("browser: switching RU / EN changes no number and no chart; the choice is remembered (Playwright)", {
  node <- Sys.which("node")
  skip_if(!nzchar(node), "Node.js not installed")
  has_pw <- suppressWarnings(system2(node, c("-e", shQuote("require('playwright')")), stdout = FALSE, stderr = FALSE)) == 0
  skip_if_not(has_pw, "Playwright not installed")
  skip_if_not(dir.exists(file.path(root, "docs")), "docs/ not built")
  out <- suppressWarnings(system2(node, c(shQuote(file.path(root, "tests", "browser", "i18n_numbers.js")),
                                          shQuote(file.path(root, "docs"))), stdout = TRUE, stderr = TRUE))
  res <- jsonlite::fromJSON(tail(out, 1))
  expect_true(res$ok, info = paste(unlist(res$failures), collapse = " | "))
  expect_gte(res$checks, 40)
})
