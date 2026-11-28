# Run one case in a fresh R session, from the repository root:
# Rscript --vanilla applications/run.R un dist/applications/run1/un
# Existing outputs are protected from accidental partial replacement.
source("applications/acquire.R")
source("applications/prepare.R")
source("applications/validate.R")

peak_working_set <- function() {
  # Query the kernel's high-water mark for this process (includes preparation).
  if (.Platform$OS.type == "windows") {
    return(c(bytes = unname(ps::ps_memory_info()["peak_wset"])))
  }
  if (file.exists("/proc/self/status")) {
    line <- grep("^VmHWM:", readLines("/proc/self/status"), value = TRUE)
    return(c(bytes = as.numeric(sub("^VmHWM:\\s+(\\d+) kB.*$", "\\1", line)) * 1024))
  }
  # Other hosts can use their OS's peak-resident-set profiler. An unavailable
  # measurement is kept explicit and cannot satisfy the memory benchmark.
  c(bytes = NA_real_)
}

run_application <- function(case, out, raw_dir = "dist/applications/raw") {
  stopifnot(case %in% c("climate", "un"))
  if (dir.exists(out) && length(list.files(out, all.files = TRUE, no.. = TRUE))) {
    stop("Choose an empty result directory: ", out)
  }
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  start <- proc.time()[["elapsed"]]
  if (as.character(utils::packageVersion("driftmapR")) != "0.1.0") {
    stop("This replication requires the installed driftmapR 0.1.0 release candidate.")
  }
  # Fixed, modest parallelism avoids machine-dependent dispatch overhead in
  # ingestion. All scientific resampling here is limited to the declared controls.
  data.table::setDTthreads(2L)
  sources <- application_sources[application_sources$case == case, ]
  for (i in seq_len(nrow(sources))) {
    check_source(file.path(raw_dir, sources$file[i]), sources$sha256[i])
  }
  write_table(sources, file.path(out, "source_hashes.csv"))
  prepared <- prepare_application(case, raw_dir, out)
  warnings_seen <- character()
  embedding <- withCallingHandlers(build_embedding(prepared), warning = function(warning) {
    warnings_seen <<- c(warnings_seen, conditionMessage(warning))
    invokeRestart("muffleWarning")
  })
  write_table(data.frame(message = warnings_seen), file.path(out, "embedding_warnings.csv"))
  write_table(embedding$diagnostics$embedding, file.path(out, "embedding_diagnostics.csv"))

  primary <- driftmapR::align_snapshots(embedding, reference = "previous", scale = FALSE)
  movement <- driftmapR::measure_drift(primary)
  transitions <- lapply(seq_along(prepared$periods)[-1L], function(i) {
    previous <- prepared$periods[i - 1L]
    current <- prepared$periods[i]
    shared <- intersect(primary$coordinates$entity[primary$coordinates$time == previous],
                        primary$coordinates$entity[primary$coordinates$time == current])
    measured <- movement$entity[movement$time_from == previous & movement$time_to == current]
    stopifnot(setequal(shared, measured), !anyDuplicated(measured))
    data.frame(time_from = previous, time_to = current, shared = length(shared))
  })
  transitions <- do.call(rbind, transitions)
  stopifnot(nrow(movement) == sum(transitions$shared),
            nrow(transitions) == if (case == "un") 9L else 5L)
  if (case == "climate") stopifnot(nrow(movement) == 240L)
  write_table(transitions, file.path(out, "transitions.csv"))
  write_table(movement, file.path(out, "movement.csv"))
  write_table(primary$aligned, file.path(out, "aligned_coordinates.csv"))
  transform_summary <- primary$transformations[!vapply(primary$transformations, is.list, logical(1))]
  write_table(transform_summary, file.path(out, "registration_diagnostics.csv"))

  run_application_controls(prepared, embedding, primary, out)
  files <- list.files(out, pattern = "\\.csv$", full.names = TRUE)
  comparison <- data.frame(file = basename(files),
                           sha256 = vapply(files, digest::digest, character(1), algo = "sha256",
                                           file = TRUE, USE.NAMES = FALSE))
  write_table(comparison, file.path(out, "output_hashes.csv"))
  # Benchmark after every analytical table has been produced and checksummed.
  elapsed <- proc.time()[["elapsed"]] - start
  peak <- unname(peak_working_set())
  cpu <- if (.Platform$OS.type == "windows") {
    utils::readRegistry("HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0",
                        hive = "HLM")$ProcessorNameString
  } else Sys.info()[["machine"]]
  benchmark <- data.frame(application = case, elapsed_seconds = elapsed, peak_resident_bytes = peak,
                          method = switch(Sys.info()[["sysname"]], Windows = "Windows PeakWorkingSetSize",
                                          Linux = "Linux VmHWM", "not measured on this OS"),
                          processor = trimws(cpu), system_ram_bytes = ps::ps_system_memory()[["total"]],
                          within_time = elapsed < 600, within_memory = peak < 4 * 1024^3)
  write_table(benchmark, file.path(out, "benchmark.csv"))
  writeLines(capture.output(sessionInfo()), file.path(out, "session-info.txt"))
  print(benchmark, row.names = FALSE)
  if (elapsed >= 600 || (!is.na(peak) && !benchmark$within_memory)) {
    stop("A prospectively specified laptop resource target was exceeded.")
  }
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (!length(args) %in% 2:3) stop("Usage: Rscript applications/run.R CASE EMPTY_OUTPUT [RAW_DIR]")
  run_application(args[[1]], args[[2]], if (length(args) == 3L) args[[3]] else "dist/applications/raw")
}
