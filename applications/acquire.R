# Run from the repository root. The analysis itself only reads existing files.
# Explicit versioned names and byte hashes protect against revisions to live sources.
application_sources <- data.frame(
  case = c("un", "climate", "climate", "climate"),
  file = c("2026_10_15_votes_ga.csv", "climdiv-tmpcst-v1.0.0-20261105",
           "climdiv-pcpnst-v1.0.0-20261105", "divisional-readme.txt"),
  sha256 = c(
    "8c2e1c6aaf427c685835e7fdf74833375ed711a28d1ee9e393163903e99e11a5",
    "9a5c6adaccbf2e66e6255658e065775b22c2205902b3b392a6df643b1fa7b065",
    "8564f830b67f7ebae9791d824fda5fa8f6f952ae8ff8b68d2b3829f596499af6",
    "5d3578d278a46b0cb20461e8bca5735623160e69e9d0764a7f12fa8caf38cd20")
)
application_sources$url <- c(
  "https://digitallibrary.un.org/record/4060887/files/2026_10_15_votes_ga.csv?download=1",
  paste0("https://www.ncei.noaa.gov/monitoring-content/data/us/climdiv/monthly/current/",
         application_sources$file[-1]))

check_source <- function(path, expected) {
  if (!file.exists(path) || digest::digest(file = path, algo = "sha256") != expected) {
    stop("Missing or incorrect source bytes: ", path,
         ". Restore the specified vintage before running the application.")
  }
}

acquire_one <- function(item, raw_dir) {
  target <- file.path(raw_dir, item$file)
  if (!file.exists(target)) {
    # NOAA's current/ directory rotates. The bundled gzip reproduces the
    # official bytes when the vintage disappears from the live directory.
    staged <- tempfile(tmpdir = raw_dir)
    on.exit(unlink(staged), add = TRUE)
    snapshot <- file.path("applications/sources/noaa", paste0(item$file, ".gz"))
    if (item$case == "climate" && file.exists(snapshot)) {
      connection <- gzfile(snapshot, open = "rb")
      on.exit(close(connection), add = TRUE)
      # The two complete source files are each below two megabytes.
      writeBin(readBin(connection, "raw", n = 2L * 1024L^2), staged)
    } else {
      utils::download.file(item$url, staged, mode = "wb", method = "libcurl")
    }
    check_source(staged, item$sha256)
    if (!file.rename(staged, target)) stop("Could not install source: ", target)
  }
  check_source(target, item$sha256)
  message("Verified ", item$file)
}

acquire_sources <- function(raw_dir = "dist/applications/raw") {
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
  options(timeout = max(600, getOption("timeout")))
  for (i in seq_len(nrow(application_sources))) acquire_one(application_sources[i, ], raw_dir)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  acquire_sources(if (length(args)) args[[1L]] else "dist/applications/raw")
}
