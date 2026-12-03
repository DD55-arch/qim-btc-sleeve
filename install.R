# install.R: install the R packages this project needs, at fixed versions.
#   Rscript install.R        (run.R also calls this file, so "Rscript run.R" alone is enough)
#
# Versions are pinned by installing from a dated CRAN snapshot (Posit Package Manager, 16 Oct 2026):
# the snapshot serves exactly these versions, and their dependencies as they were on that day,
# as ready-made Windows/macOS binaries (no compiler needed). Packages go into the user library.

R_TESTED <- "4.5.3"
SNAPSHOT <- "https://packagemanager.posit.co/cran/2026-10-16"
FALLBACK <- "https://cloud.r-project.org"
PINNED <- c(
  quantmod = "0.4.29",   # Yahoo download
  DBI      = "1.3.0",    # database interface
  RSQLite  = "3.53.3",   # SQLite
  plumber  = "1.3.3",    # web API
  jsonlite = "2.0.0",    # JSON
  testthat = "3.3.2"     # tests
)

if (getRversion() < "4.1.0") stop("R 4.1 or newer is needed (tested with R ", R_TESTED, ").")
if (as.character(getRversion()) != R_TESTED) {
  message("Note: tested with R ", R_TESTED, "; you have R ", getRversion(), ".")
}

lib <- Sys.getenv("R_LIBS_USER")
dir.create(lib, recursive = TRUE, showWarnings = FALSE)
.libPaths(c(lib, .libPaths()))

installed_version <- function(p) {
  if (!requireNamespace(p, quietly = TRUE)) return(NA_character_)
  as.character(utils::packageVersion(p))
}

need <- names(PINNED)[vapply(names(PINNED), function(p) !identical(installed_version(p), PINNED[[p]]), logical(1))]
if (length(need) > 0) {
  message("Installing ", paste(need, PINNED[need], collapse = ", "), " from ", SNAPSHOT)
  ok <- tryCatch({
    utils::install.packages(need, lib = lib, repos = SNAPSHOT, quiet = TRUE)
    TRUE
  }, error = function(e) { message("Snapshot not reachable: ", conditionMessage(e)); FALSE })
  if (!ok) {
    message("Falling back to ", FALLBACK, " (versions may differ from the pinned ones).")
    utils::install.packages(need, lib = lib, repos = FALLBACK, quiet = TRUE)
  }
}

have <- vapply(names(PINNED), installed_version, character(1))
report <- data.frame(package = names(PINNED), pinned = unname(PINNED), installed = unname(have))
print(report, row.names = FALSE)
if (anyNA(have)) stop("Missing packages: ", paste(names(PINNED)[is.na(have)], collapse = ", "))
if (any(have != PINNED)) warning("Some installed versions differ from the pinned ones (see the table).")
