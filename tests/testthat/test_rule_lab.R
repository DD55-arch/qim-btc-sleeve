# Rule Lab contract (GA2): every number the page shows comes from /api/rule_lab, and every number in
# /api/rule_lab equals the evidence files (evidence/*.csv, trials.csv, RESULT_CARD.md) exactly.
# Requests go straight into the plumber router (no network). Nothing is recomputed here except
# counting rows and cutting text, which the endpoint must match.

root <- normalizePath(file.path("..", ".."))
ev   <- function(f) read.csv(file.path(root, "evidence", f), stringsAsFactors = FALSE, check.names = FALSE)

rl_get <- function(router, path) {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"; req$PATH_INFO <- path; req$QUERY_STRING <- ""
  req$SERVER_NAME <- "127.0.0.1"; req$SERVER_PORT <- "8000"; req$HTTP_HOST <- "127.0.0.1:8000"
  req$rook.input <- list(read = function(...) raw(0), rewind = function() invisible(NULL),
                         read_lines = function() character(0))
  res  <- router$call(req)
  body <- if (is.raw(res$body)) rawToChar(res$body) else paste(res$body, collapse = "")
  list(status = res$status, json = jsonlite::fromJSON(body, simplifyVector = FALSE))
}
num <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)

test_that("/api/rule_lab: E1 rows, cost rows and Sharpe differences equal the evidence files", {
  router <- plumber::pr(file.path(root, "R", "api.R"))
  out <- rl_get(router, "/api/rule_lab")
  expect_equal(out$status, 200)
  j <- out$json

  e1 <- rbind(ev("E1_performance.csv"), ev("test_E1_performance.csv"))
  e2 <- rbind(ev("E2_sharpe_diff_bootstrap.csv"), ev("test_E2_sharpe_diff_bootstrap.csv"))
  e3 <- rbind(ev("E3_costs.csv"), ev("test_E3_costs.csv"))
  expect_equal(vapply(j$samples, `[[`, "", "sample"), c("train", "validation", "test"))

  rule_cols  <- c("cagr", "vol", "sharpe", "sharpe_se", "mdd", "avg_position", "turnover_per_year",
                  "sw_2pp", "sw_5pp", "sw_10pp")
  for (s in j$samples) {
    f1 <- e1[e1$sample == s$sample, ]
    expect_equal(c(s$window_start, s$window_end, num(s$n)), c(f1$window_start[1], f1$window_end[1], f1$n[1]))
    bench <- f1[f1$series == "Benchmark 57/38/5", ]
    for (k in rule_cols) expect_identical(num(s$benchmark[[k]]), as.numeric(bench[[k]]), info = paste(s$sample, "bench", k))

    for (cost in list(list(key = "gross", series = "gross", c = 0), list(key = "c01", series = "net 0.1%", c = 0.001))) {
      r  <- f1[grepl(cost$series, f1$series, fixed = TRUE), ]
      expect_equal(nrow(r), 1)
      for (k in rule_cols) expect_identical(num(s$costs[[cost$key]]$rule[[k]]), as.numeric(r[[k]]), info = paste(s$sample, cost$key, k))
      d <- e2[e2$sample == s$sample & e2$cost == cost$c, ]
      expect_identical(num(s$costs[[cost$key]]$diff$diff), d$diff)
      expect_identical(num(s$costs[[cost$key]]$diff$lower), d$lower_2.5)
      expect_identical(num(s$costs[[cost$key]]$diff$upper), d$upper_97.5)
    }

    # 0.5%: only E3 has these numbers; what E3 does not have must be null (shown as "–").
    r5 <- e3[e3$sample == s$sample & e3$cost == 0.005, ]
    c05 <- s$costs$c05
    expect_identical(num(c05$rule$cagr), r5$cagr_rule)
    expect_identical(num(c05$rule$sharpe), r5$sharpe_rule)
    expect_identical(num(c05$rule$mdd), r5$mdd_rule)
    expect_identical(num(c05$diff$diff), r5$sharpe_diff)
    expect_null(c05$rule$vol); expect_null(c05$rule$sharpe_se); expect_null(c05$diff$lower); expect_null(c05$diff$upper)
    # Positions do not depend on the cost: same as the 0.1% row of E1.
    r1 <- f1[grepl("net 0.1%", f1$series, fixed = TRUE), ]
    for (k in c("avg_position", "turnover_per_year", "sw_2pp", "sw_5pp", "sw_10pp")) {
      expect_identical(num(c05$rule[[k]]), as.numeric(r1[[k]]))
    }
  }
})

test_that("/api/rule_lab: trial counter, wealth chart and verdict equal their files", {
  router <- plumber::pr(file.path(root, "R", "api.R"))
  j <- rl_get(router, "/api/rule_lab")$json

  tr <- read.csv(file.path(root, "trials.csv"), stringsAsFactors = FALSE)
  expect_equal(num(j$trials$total), nrow(tr))
  for (s in c("train", "validation", "test")) expect_equal(num(j$trials[[s]]), sum(tr$sample == s))

  w <- ev("wealth_series.csv")
  expect_equal(unlist(j$wealth$date), w$date)
  expect_equal(unlist(j$wealth$sample), w$sample)
  for (k in c("benchmark", "gross", "c01", "c05")) {
    col <- c(benchmark = "benchmark", gross = "rule_gross", c01 = "rule_net_0.001", c05 = "rule_net_0.005")[[k]]
    expect_identical(vapply(j$wealth[[k]], as.numeric, 0), w[[col]], info = k)
  }

  # Verdict = the text under "## Verdict" in RESULT_CARD.md, up to the next "## " heading, as written.
  card <- readLines(file.path(root, "RESULT_CARD.md"), warn = FALSE, encoding = "UTF-8")
  start <- grep("^## Verdict", card)
  expect_equal(length(start), 1)
  nxt <- grep("^## ", card); nxt <- nxt[nxt > start]
  body <- card[(start + 1):(if (length(nxt)) nxt[1] - 1 else length(card))]
  body <- trimws(paste(body[!grepl("^<!--.*-->$", trimws(body))], collapse = "\n"))
  expect_equal(j$verdict$text, body)
  expect_equal(isTRUE(j$verdict$written), nchar(body) > 0)
})

test_that("wealth_series.csv reproduces the frozen CAGRs of E1 and E3 on every sample", {
  w  <- ev("wealth_series.csv")
  e1 <- rbind(ev("E1_performance.csv"), ev("test_E1_performance.csv"))
  e3 <- rbind(ev("E3_costs.csv"), ev("test_E3_costs.csv"))
  for (s in c("train", "validation", "test")) {
    rows <- which(w$sample == s)
    before <- rows[1] - 1                                  # value at the end of the month before the sample
    g <- function(col) (w[[col]][max(rows)] / w[[col]][before])^(12 / length(rows)) - 1
    f1 <- e1[e1$sample == s, ]
    expect_equal(g("benchmark"), f1$cagr[f1$series == "Benchmark 57/38/5"], tolerance = 1e-10)
    expect_equal(g("rule_gross"), f1$cagr[grepl("gross", f1$series)], tolerance = 1e-10)
    expect_equal(g("rule_net_0.001"), f1$cagr[grepl("net 0.1%", f1$series, fixed = TRUE)], tolerance = 1e-10)
    expect_equal(g("rule_net_0.005"), e3$cagr_rule[e3$sample == s & e3$cost == 0.005], tolerance = 1e-10)
  }
})

# ---- Final project (post-freeze, descriptive): page numbers = files ------------------------------
test_that("/api/rule_lab final: diagnostics, rolling charts, forward ledger and fresh E1 equal their files", {
  router <- plumber::pr(file.path(root, "R", "api.R"))
  out <- rl_get(router, "/api/rule_lab")
  expect_equal(out$status, 200)
  f <- out$json$final
  as_num <- function(v) vapply(v, num, 0)
  as_chr <- function(v) vapply(v, function(x) if (is.null(x)) NA_character_ else as.character(x), "")

  same_file <- function(api, file, info) {
    expect_setequal(names(api), names(file))
    for (k in names(file)) {
      if (is.numeric(file[[k]]) || is.logical(file[[k]])) {
        expect_identical(as_num(api[[k]]), as.numeric(file[[k]]), info = paste(info, k))
      } else {
        expect_identical(as_chr(api[[k]]), file[[k]], info = paste(info, k))
      }
    }
  }
  same_file(f$diagnostics, ev("diagnostics.csv"), "diagnostics")
  same_file(f$rolling_corr, ev("rolling_corr.csv"), "rolling_corr")
  same_file(f$rolling_vol, ev("rolling_vol.csv"), "rolling_vol")
  same_file(f$fresh_e1, ev(file.path("fresh", "E1.csv")), "fresh E1")

  led <- read.csv(file.path(root, "forward_ledger.csv"), stringsAsFactors = FALSE,
                  colClasses = c(date = "character", data_through = "character", commit_hash = "character"))
  same_file(f$ledger, led, "ledger")
  expect_equal(length(f$ledger$date), nrow(led))                 # one row stays an array (not unboxed)
  expect_true(all(nchar(as_chr(f$ledger$commit_hash)) == 40))

  log1 <- grep("^\\[INFO\\] File: ", readLines(file.path(root, "evidence", "fresh", "data_log.txt")), value = TRUE)[1]
  expect_equal(f$fresh_file, sub("^\\[INFO\\] File: ", "", log1))
})

test_that("/api/rule_lab final: GLD growth of $1 = cumulative product of monthly.csv; ends at the E1 CAGRs", {
  router <- plumber::pr(file.path(root, "R", "api.R"))
  w <- rl_get(router, "/api/rule_lab")$json$final$fresh_wealth
  m <- read.csv(file.path(root, "evidence", "fresh", "monthly.csv"), stringsAsFactors = FALSE)
  e <- ev(file.path("fresh", "E1.csv"))
  i <- which(m$evaluated)
  n <- e$n[1]
  expect_equal(length(i), n)                                          # 152 months, as in E1
  expect_equal(unlist(w$date), m$month[c(i[1] - 1, i)])               # starts the month before the first judged month
  expect_equal(c(unlist(w$date)[2], tail(unlist(w$date), 1)), c(e$window_start[1], e$window_end[1]))
  rule <- vapply(w$rule_net, as.numeric, 0); bh <- vapply(w$buy_hold, as.numeric, 0)
  expect_identical(rule[1], 1); expect_identical(bh[1], 1)
  expect_equal(rule, c(1, cumprod(1 + m$net[i])), tolerance = 1e-14)
  expect_equal(bh, c(1, cumprod(1 + m$r[i])), tolerance = 1e-14)
  expect_equal(tail(rule, 1)^(12 / n) - 1, e$cagr[e$series == "Rule SD-12 net 0.1%"], tolerance = 1e-10)
  expect_equal(tail(bh, 1)^(12 / n) - 1, e$cagr[e$series == "Buy-and-hold"], tolerance = 1e-10)
})

test_that("/api/about: question and verdict as written in RULE_CARD.md and RESULT_CARD.md", {
  router <- plumber::pr(file.path(root, "R", "api.R"))
  out <- rl_get(router, "/api/about")
  expect_equal(out$status, 200)
  section <- function(f, h) {
    x <- readLines(file.path(root, f), warn = FALSE, encoding = "UTF-8")
    s <- grep(paste0("^## ", h), x); nxt <- grep("^## ", x); nxt <- nxt[nxt > s]
    b <- x[(s + 1):(if (length(nxt)) nxt[1] - 1 else length(x))]
    trimws(paste(b[!grepl("^<!--.*-->$", trimws(b))], collapse = "\n"))
  }
  expect_equal(out$json$question_rule, section("RULE_CARD.md", "R1 Question"))
  expect_equal(out$json$verdict, section("RESULT_CARD.md", "Verdict"))
  expect_true(all(startsWith(vapply(out$json$links, `[[`, "", "url"), "https://github.com/DD55-arch/qim-btc-sleeve/")))
})

test_that("Final page has the Final sections and final.js draws them from the API only; Rule Lab no longer has them", {
  html <- paste(readLines(file.path(root, "www", "final.html"), warn = FALSE), collapse = "\n")
  for (id in c("table-diagnostics", "chart-corr", "chart-vol", "table-ledger", "table-fresh", "chart-fresh")) {
    expect_true(grepl(sprintf('id="%s"', id), html, fixed = TRUE), info = id)
  }
  expect_true(grepl('name="diag-sample" value="TRAIN"', html, fixed = TRUE))
  expect_true(grepl('name="diag-sample" value="FULL"', html, fixed = TRUE))
  js <- paste(readLines(file.path(root, "www", "final.js"), warn = FALSE), collapse = "\n")
  expect_false(grepl("fetch\\((?!\"/api/rule_lab\")", js, perl = TRUE))   # the only data source is /api/rule_lab
  expect_false(grepl("XMLHttpRequest|fetch\\([^)]*\\.csv", js))                # no file is read in the browser
  rl <- paste(readLines(file.path(root, "www", "rule_lab.html"), warn = FALSE), collapse = "\n")
  expect_false(grepl('id="table-diagnostics"', rl, fixed = TRUE))
  # Every test name in diagnostics.csv has its one-line explanation on the page.
  for (t in unique(ev("diagnostics.csv")$test)) expect_true(grepl(sprintf('"%s": "fin.x_', t), js, fixed = TRUE), info = t)
})

test_that("top menu on every page: five tabs in this order, RU/EN switch in the menu; Jarque-Bera not shown", {
  nav <- paste(readLines(file.path(root, "www", "nav.js"), warn = FALSE), collapse = "\n")
  tabs <- regmatches(nav, gregexpr('\\["([a-z_]+\\.html)", "nav\\.[a-z0-9]+", "([^"]+)"\\]', nav))[[1]]
  expect_equal(sub('^.*, "([^"]+)"\\]$', "\\1", tabs), c("Portfolio (GA1)", "Rule Lab (GA2)", "Final", "Calculator", "About"))
  expect_equal(sub('^\\["([^"]+)".*$', "\\1", tabs), c("index.html", "rule_lab.html", "final.html", "calculator.html", "about.html"))
  for (p in c("index.html", "rule_lab.html", "final.html", "calculator.html", "about.html")) {
    s <- paste(readLines(file.path(root, "www", p), warn = FALSE), collapse = "\n")
    expect_true(grepl('<script src="nav.js"></script>\\s*<script src="i18n.js"></script>', s), info = p)
  }
  expect_true(grepl('.topnav .nav-lang', paste(readLines(file.path(root, "www", "i18n.js")), collapse = "\n"), fixed = TRUE))
  # JB hidden from the pages only (team choice, 11 Dec 2026): no page reads the API fields; still computed in core.R.
  for (f in list.files(file.path(root, "www"), pattern = "\\.(html|js)$", full.names = TRUE)) {
    expect_false(grepl("jarque_bera|jb_p_value", paste(readLines(f, warn = FALSE), collapse = "\n"), ignore.case = TRUE), info = basename(f))
  }
  expect_true(exists("jarque_bera", envir = local({ e <- new.env(); sys.source(file.path(root, "R", "core.R"), envir = e); e })))
})
