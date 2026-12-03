# run.R: one command to start the Bitcoin Sleeve Lab.
#   Rscript run.R
# 1. installs the pinned R packages (install.R), 2. pulls fresh Yahoo and NBK data (or falls back to the
# saved files in data/raw/ if the network fails), 3. rebuilds data/qim.sqlite, 4. serves the app at
# http://127.0.0.1:8000. Set QIM_OPEN_BROWSER=false to stop it from opening a browser tab.

HOST <- "127.0.0.1"
PORT <- 8000L

# Work from the folder that holds this script.
args <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", args[grepl("^--file=", args)])
if (length(file_arg) == 1) setwd(dirname(normalizePath(file_arg)))
Sys.setenv(QIM_ROOT = normalizePath("."))
url <- sprintf("http://%s:%d", HOST, PORT)
open_browser <- !identical(tolower(Sys.getenv("QIM_OPEN_BROWSER", "true")), "false")

# 0. Port already taken? If our app answers there, just open it; never start a second copy.
port_busy <- tryCatch({
  con <- socketConnection(HOST, PORT, open = "r+", blocking = TRUE, timeout = 2)
  close(con)
  TRUE
}, error = function(e) FALSE, warning = function(w) FALSE)
if (port_busy) {
  ours <- tryCatch(any(grepl("first_month", readLines(url(paste0(url, "/api/meta")), warn = FALSE))),
                   error = function(e) FALSE, warning = function(w) FALSE)
  if (ours) {
    # "The app is already running - open http://127.0.0.1:8000"
    message("Приложение уже запущено — ",
            "откройте ", url, "  (app already running)")
    if (open_browser) utils::browseURL(url)
    quit(save = "no", status = 0)
  }
  message("Port ", PORT, " on ", HOST, " is used by another program. Close it and run again.")
  quit(save = "no", status = 1)
}

# 1. Pinned packages go into the user library (no admin rights needed); nothing is downloaded
#    when the right versions are already there, so this also works offline.
source("install.R")

# 2-3. Pull data (falls back to saved raw files per ticker if a download fails) and rebuild the database.
source(file.path("R", "core.R"))
source(file.path("R", "data.R"))
meta <- tryCatch(
  refresh_data(),
  error = function(e) {
    # e.g. quantmod itself failed: build from the saved raw files only.
    message("Data pull failed (", conditionMessage(e), "); building from saved files in data/raw/.")
    build_db(offline = TRUE)
  }
)
if (identical(meta$offline, "true")) {
  message(sprintf("Offline: using saved data pulled on %s.", substr(meta$pulled_at_SPY, 1, 10)))
}
message(sprintf("Database ready: %s to %s, %s common month-ends, %s dates dropped in the join.",
                meta$first_common_month, meta$last_common_month, meta$n_common_months, meta$dates_dropped_n))

# 4. Start the API and the front end.
router <- plumber::pr(file.path("R", "api.R"))
if (open_browser) {
  later::later(function() utils::browseURL(url), delay = 1)
}
message("Serving the Bitcoin Sleeve Lab at ", url, "  (Ctrl+C to stop)")
plumber::pr_run(router, host = HOST, port = PORT, docs = FALSE)
