# Compare the deterministic outputs of two fresh-process rebuilds. Timings
# and session descriptions remain attributable to their individual runs.
source("applications/acquire.R")

compare_application <- function(case, first, second) {
  dirs <- file.path(c(first, second), case)
  manifests <- lapply(dirs, function(path) {
    manifest <- utils::read.csv(file.path(path, "output_hashes.csv"))
    produced <- setdiff(list.files(path, pattern = "\\.csv$"), c("benchmark.csv", "output_hashes.csv"))
    stopifnot(!anyDuplicated(manifest$file), setequal(produced, manifest$file))
    for (i in seq_len(nrow(manifest))) check_source(file.path(path, manifest$file[i]), manifest$sha256[i])
    manifest[order(manifest$file), ]
  })
  if (!identical(manifests[[1]], manifests[[2]])) {
    stop("The complete analytical CSV outputs differ for ", case,
         ". Inspect before interpreting or publishing results.")
  }
  # Read both sets of benchmark receipts. Systems without a supported peak-RSS
  # counter receive an explicit incomplete memory result.
  benchmarks <- lapply(dirs, function(path) utils::read.csv(file.path(path, "benchmark.csv")))
  bench <- do.call(rbind, benchmarks)
  data.frame(application = case, matching_tables = nrow(manifests[[1]]),
             elapsed_first_s = bench$elapsed_seconds[1], elapsed_second_s = bench$elapsed_seconds[2],
             peak_first_bytes = bench$peak_resident_bytes[1], peak_second_bytes = bench$peak_resident_bytes[2],
             within_time = all(bench$within_time), within_memory = all(bench$within_memory))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (!length(args) %in% c(0L, 2L, 3L)) stop("Usage: Rscript applications/compare.R [RUN1 RUN2 [RECEIPT.csv]]")
  first <- if (length(args)) args[[1]] else "dist/applications/release1"
  second <- if (length(args)) args[[2]] else "dist/applications/release2"
  result <- do.call(rbind, lapply(c("un", "climate"), compare_application,
                                  first = first, second = second))
  print(result, row.names = FALSE)
  if (length(args) == 3L) utils::write.csv(result, args[[3]], row.names = FALSE)
  if (!all(result$within_time) || !isTRUE(all(result$within_memory))) {
    stop("A resource benchmark failed or remains unverified.")
  }
}
