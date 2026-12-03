# API contract tests for R/api.R (AGENTS.md section 6, T14).
# Requests go straight into the plumber router (no network); they need data/qim.sqlite built by run.R.

root <- normalizePath(file.path("..", ".."))
db   <- file.path(root, "data", "qim.sqlite")

# Send a GET request to the router and return status + parsed JSON body.
api_get <- function(router, path, query = "") {
  req <- new.env()
  req$REQUEST_METHOD  <- "GET"
  req$PATH_INFO       <- path
  req$QUERY_STRING    <- query
  req$SERVER_NAME     <- "127.0.0.1"
  req$SERVER_PORT     <- "8000"
  req$HTTP_HOST       <- "127.0.0.1:8000"
  req$rook.input      <- list(read = function(...) raw(0), rewind = function() invisible(NULL),
                              read_lines = function() character(0))  # empty body (GET)
  res <- router$call(req)
  body <- if (is.raw(res$body)) rawToChar(res$body) else paste(res$body, collapse = "")
  list(status = res$status, json = jsonlite::fromJSON(body, simplifyVector = FALSE))
}

test_that("T14 /api/results?btc=0.11 gives HTTP 400 with an error message", {
  skip_if_not(file.exists(db), "data/qim.sqlite not built yet: run Rscript run.R first")
  router <- plumber::pr(file.path(root, "R", "api.R"))

  bad <- api_get(router, "/api/results", "btc=0.11")
  expect_equal(bad$status, 400)
  expect_true(is.character(bad$json$error) && nchar(bad$json$error) > 0)

  # Other invalid inputs from section 5.1 also give 400.
  expect_equal(api_get(router, "/api/results", "btc=abc")$status, 400)
  expect_equal(api_get(router, "/api/results", "btc=0.05&start=2020-01&end=2019-01")$status, 400)
  expect_equal(api_get(router, "/api/results", "btc=0.05&start=2020-01&end=2021-06")$status, 400)  # < 24 months
  expect_equal(api_get(router, "/api/sweep", "rebalance=weekly")$status, 400)

  # A valid request gives 200 and a headline.
  ok <- api_get(router, "/api/results", "btc=0.05")
  expect_equal(ok$status, 200)
  expect_true(nchar(ok$json$headline$sentence) > 0)
})

test_that("T15 layer check: www/*.js has no return arithmetic (Math., reduce(, - 1))", {
  js <- list.files(file.path(root, "www"), pattern = "\\.js$", full.names = TRUE)   # vendor/ not included
  expect_true(length(js) >= 1)
  for (f in js) {
    lines <- readLines(f, warn = FALSE)
    hits  <- grep("Math\\.|reduce\\(|- 1\\)", lines, value = TRUE)
    expect_equal(length(hits), 0, info = paste(basename(f), ":", paste(hits, collapse = " | ")))
  }
})

test_that("KZT view: currency is validated; Sharpe and Sortino are USD only", {
  skip_if_not(file.exists(db), "data/qim.sqlite not built yet: run Rscript run.R first")
  router <- plumber::pr(file.path(root, "R", "api.R"))

  expect_equal(api_get(router, "/api/results", "btc=0.05&currency=EUR")$status, 400)

  # Oct 2014 - Jun 2023 has an NBK rate on every month-end in the current data pull.
  kzt <- api_get(router, "/api/results", "btc=0.05&end=2023-06&currency=KZT")
  expect_equal(kzt$status, 200)
  expect_equal(kzt$json$currency, "KZT")
  expect_match(kzt$json$headline$sentence, "tenge")
  m <- kzt$json$portfolios[[1]]$metrics
  expect_null(m$sharpe)
  expect_null(m$sortino_ann)
  expect_true(is.numeric(m$max_drawdown))

  # Full window works in KZT: 2023-07-31 comes from data/raw/nbk_USDKZT_manual_2023-07-31.csv.
  expect_equal(api_get(router, "/api/results", "btc=0.05&currency=KZT")$status, 200)
})
