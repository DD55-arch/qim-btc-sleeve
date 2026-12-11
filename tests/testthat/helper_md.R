# Test helper (loaded by testthat before the tests): text of a "## Heading" section of a Markdown file, up to the
# next "## " heading, one-line HTML comments left out. Written here on its own, so the tests do not rely on the
# copy in R/api.R that they check.
md_section <- function(path, heading) {
  x <- readLines(path, warn = FALSE, encoding = "UTF-8")
  s <- grep(paste0("^## ", heading), x)
  if (length(s) != 1) return("")
  nxt <- grep("^## ", x); nxt <- nxt[nxt > s]
  body <- x[(s + 1):(if (length(nxt)) nxt[1] - 1 else length(x))]
  trimws(paste(body[!grepl("^<!--.*-->$", trimws(body))], collapse = "\n"))
}
