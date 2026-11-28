# These adapters translate the two source schemas into the package's public
# input shapes. All source-total checks take place before estimating any map.
write_table <- function(x, path) {
  data.table::fwrite(x, path, na = "NA", eol = "\n", quote = "auto")
}

prepare_votes <- function(raw_dir, out) {
  source_columns <- c("undl_id", "ms_code", "ms_name", "ms_vote", "session",
                      "resolution", "agenda_title", "total_yes", "total_no",
                      "total_abstentions", "total_non_voting", "total_ms")
  all_votes <- data.table::fread(file.path(raw_dir, application_sources$file[1]),
                                 select = source_columns, encoding = "UTF-8",
                                 colClasses = c(ms_code = "character", session = "character"))
  periods <- 70:79
  # Source sessions such as emergency special sessions remain outside this selection.
  votes <- all_votes[session %in% as.character(periods)]
  write_table(all_votes[, .(source_member_rows = .N), by = session][order(session)],
              file.path(out, "source_sessions.csv"))
  rm(all_votes)
  votes[, session := as.integer(session)]
  stopifnot(setequal(unique(votes$session), periods),
            !anyNA(votes[, .(undl_id, ms_code, ms_vote, resolution)]),
            all(nzchar(votes$ms_code)), !anyDuplicated(votes[, .(undl_id, ms_code)]),
            all(votes$ms_vote %in% c("Y", "N", "A", "X")))

  # undl_id identifies the voting record. The session total is the denominator
  # for eligibility; X is recorded non-voting. A state absent from a voting
  # record contributes no cast vote and is never converted into an abstention.
  metadata <- unique(votes[, .(session, undl_id, resolution, agenda_title, total_yes,
                               total_no, total_abstentions, total_non_voting, total_ms)])
  stopifnot(!anyDuplicated(metadata$undl_id))
  tallies <- votes[, .(yes = sum(ms_vote == "Y"), no = sum(ms_vote == "N"),
                       abstentions = sum(ms_vote == "A"), nonvoting = sum(ms_vote == "X"),
                       listed = .N), by = .(session, undl_id)]
  reconciled <- merge(metadata, tallies, by = c("session", "undl_id"), sort = TRUE)
  reconciled[, matches := yes == total_yes & no == total_no & abstentions == total_abstentions &
               nonvoting == total_non_voting & listed == total_ms]
  write_table(reconciled, file.path(out, "resolution_reconciliation.csv"))
  if (anyNA(reconciled$matches) || !all(reconciled$matches)) {
    stop("UN vote totals disagree. See resolution_reconciliation.csv.")
  }
  stopifnot(!anyDuplicated(reconciled[, .(session, resolution)]),
            all(startsWith(reconciled$resolution, paste0("A/RES/", reconciled$session, "/"))))
  agendas <- metadata[, .(resolutions = .N), by = .(session, agenda_title)]
  agendas[, within_session_share := resolutions / sum(resolutions), by = session]
  write_table(agendas[order(session, agenda_title)], file.path(out, "agenda_composition.csv"))
  # Compare exact source agenda-title categories, retaining composite labels intact.
  agenda_changes <- lapply(periods[-1L], function(period) {
    earlier <- agendas[session == period - 1L, .(agenda_title, earlier = within_session_share)]
    later <- agendas[session == period, .(agenda_title, later = within_session_share)]
    both <- merge(earlier, later, by = "agenda_title", all = TRUE)
    shared <- sum(!is.na(both$earlier) & !is.na(both$later))
    both[is.na(earlier), earlier := 0]
    both[is.na(later), later := 0]
    data.frame(time_from = period - 1L, time_to = period, distinct_earlier = nrow(earlier),
               distinct_later = nrow(later), common_agendas = shared,
               total_variation_in_agenda_shares = sum(abs(both$later - both$earlier)) / 2)
  })
  write_table(data.table::rbindlist(agenda_changes), file.path(out, "agenda_changes.csv"))

  counts <- metadata[, .(resolutions = .N), by = session]
  member_ids <- sort(unique(votes$ms_code))
  eligibility <- merge(data.table::CJ(session = periods, ms_code = member_ids),
                       votes[, .(listed = .N, cast = sum(ms_vote != "X"),
                                 nonvoting = sum(ms_vote == "X")), by = .(session, ms_code)],
                       by = c("session", "ms_code"), all.x = TRUE)
  eligibility[is.na(listed), c("listed", "cast", "nonvoting") := 0L]
  eligibility <- merge(eligibility, counts, by = "session")
  eligibility[, not_listed := resolutions - listed]
  eligibility[, retained := 5L * cast >= 4L * resolutions]
  eligibility[, decision := ifelse(retained, "included", ifelse(listed == 0L,
                                    "no membership row in session", "below 80% participation"))]
  write_table(eligibility[order(session, ms_code)], file.path(out, "eligibility.csv"))
  write_table(unique(votes[, .(session, ms_code, ms_name)])[order(session, ms_code, ms_name)],
              file.path(out, "entity_labels.csv"))

  # A product of category-indicator matrices gives exact integer counts of
  # joint participation and agreement. This permits changing resolution sets.
  distances <- setNames(vector("list", length(periods)), as.character(periods))
  overlap <- vector("list", length(periods))
  for (i in seq_along(periods)) {
    period <- periods[i]
    entities <- sort(eligibility[session == period & retained == TRUE, ms_code])
    session_votes <- votes[session == period & ms_code %in% entities]
    resolution_ids <- sort(unique(metadata[session == period, undl_id]))
    coded <- matrix(NA_character_, nrow = length(entities), ncol = length(resolution_ids),
                    dimnames = list(entities, as.character(resolution_ids)))
    coded[cbind(match(session_votes$ms_code, entities),
                match(session_votes$undl_id, resolution_ids))] <- session_votes$ms_vote
    valid <- !is.na(coded) & coded != "X"
    joint <- tcrossprod(valid * 1)
    agree <- Reduce(`+`, lapply(c("Y", "N", "A"), function(code) {
      tcrossprod((!is.na(coded) & coded == code) * 1)
    }))
    lower <- lower.tri(joint)
    stopifnot(length(entities) >= 3L, all(joint[lower] >= 30L), all(agree <= joint))
    distances[[i]] <- sqrt((joint - agree) / joint)
    overlap[[i]] <- data.frame(session = period, resolutions = length(resolution_ids),
                               retained_states = length(entities), pairs = sum(lower),
                               min_joint = min(joint[lower]), max_joint = max(joint[lower]))
  }
  write_table(data.table::rbindlist(overlap), file.path(out, "pair_overlap.csv"))
  list(case = "un", periods = periods, dissimilarities = distances)
}

prepare_climate <- function(raw_dir, out) {
  periods <- seq(1991L, 2016L, by = 5L)
  # NOAA statewide codes 001-048 are alphabetic CONUS states, not FIPS codes.
  state_names <- setdiff(state.name, c("Alaska", "Hawaii"))
  variable_files <- c(temperature = application_sources$file[2],
                      precipitation = application_sources$file[3])
  observed <- lapply(names(variable_files), function(variable) {
    records <- readLines(file.path(raw_dir, variable_files[[variable]]), warn = FALSE)
    code <- as.integer(substr(records, 1L, 3L))
    element <- as.integer(substr(records, 5L, 6L))
    year <- as.integer(substr(records, 7L, 10L))
    keep <- code %in% 1:48 & year %in% 1991:2020
    audit <- data.frame(variable, source_records = length(records), included_state_years = sum(keep),
                        outside_state_set = sum(!code %in% 1:48),
                        in_state_set_outside_window = sum(code %in% 1:48 & !year %in% 1991:2020))
    write_table(audit, file.path(out, paste0(variable, "_source_scope.csv")))
    stopifnot(!anyNA(keep), all(element[keep] == if (variable == "temperature") 2L else 1L),
              all(substr(records[keep], 4L, 4L) == "0"), sum(keep) == 48L * 30L)
    # The twelve seven-character value fields follow the ten-character key.
    monthly <- lapply(1:12, function(month) {
      start <- 11L + (month - 1L) * 7L
      value <- as.numeric(substr(records[keep], start, start + 6L))
      data.frame(entity = state_names[code[keep]], year = year[keep], month, variable, value)
    })
    rows <- data.table::rbindlist(monthly)
    stopifnot(nrow(rows) == 17280L, !anyDuplicated(rows[, .(entity, year, month)]),
              all(is.finite(rows$value)),
              all(if (variable == "temperature") rows$value >= -50 & rows$value <= 140
                  else rows$value >= 0 & rows$value <= 99.99))
    rows
  })
  monthly <- data.table::rbindlist(observed)
  monthly[, time := 1991L + 5L * ((year - 1991L) %/% 5L)]
  summaries <- monthly[, .(observations = .N, block_mean = mean(value)),
                       by = .(entity, time, variable, month)]
  stopifnot(all(summaries$observations == 5L))
  summaries[, feature := sprintf("%s_%02d", variable, month)]
  feature_names <- paste0(rep(names(variable_files), each = 12L), "_", sprintf("%02d", 1:12))
  wide <- data.table::dcast(summaries, entity + time ~ feature, value.var = "block_mean")
  data.table::setcolorder(wide, c("entity", "time", feature_names))
  data.table::setorder(wide, time, entity)
  stopifnot(nrow(wide) == 288L, length(feature_names) == 24L, !anyNA(wide))
  write_table(wide, file.path(out, "state_profiles.csv"))
  write_table(summaries[, .(cells = .N, raw_observations = sum(observations)),
                        by = .(variable, time)][order(variable, time)],
              file.path(out, "input_counts.csv"))
  list(case = "climate", periods = periods, features = as.data.frame(wide),
       feature_names = feature_names)
}

prepare_application <- function(case, raw_dir, output_dir) {
  if (identical(case, "un")) return(prepare_votes(raw_dir, output_dir))
  if (identical(case, "climate")) return(prepare_climate(raw_dir, output_dir))
  stop("Unknown application: ", case)
}

build_embedding <- function(prepared) {
  if (prepared$case == "un") {
    return(driftmapR::embed_snapshots(prepared$dissimilarities, method = "cmds",
                                      periods = prepared$periods, negative_eigen = "truncate"))
  }
  driftmapR::embed_snapshots(prepared$features, method = "pca", periods = prepared$periods,
                             features = prepared$feature_names, standardize = "first")
}
