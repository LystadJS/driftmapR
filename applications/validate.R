# Independent numerical checks and reference sensitivity for the frozen public
# applications. Source this file, then call run_application_controls() on the
# prepared data and fitted driftmapR objects. Only output_dir is written.

application_xy <- function(coordinates) {
  xy <- as.matrix(coordinates[, c("x", "y"), drop = FALSE])
  rownames(xy) <- as.character(coordinates$entity)
  xy
}

map_radius <- function(xy) {
  centered <- scale(xy, center = TRUE, scale = FALSE)
  sqrt(mean(rowSums(centered^2)))
}

application_write <- function(table, output_dir, name) {
  utils::write.csv(table, file.path(output_dir, name), row.names = FALSE, na = "NA")
}

application_reference_maps <- function(prepared) {
  # The climate reference diagonalizes a feature cross-product independently of
  # driftmapR's SVD. The UN reference uses base R's ordinary classical MDS.
  if (prepared$case == "climate") {
    features <- as.data.frame(prepared$features)
    first <- features$time == prepared$periods[1L]
    feature_sd <- vapply(features[first, prepared$feature_names, drop = FALSE],
                         stats::sd, numeric(1))
    stopifnot(all(is.finite(feature_sd)), all(feature_sd > 0))
  }
  lapply(seq_along(prepared$periods), function(index) {
    period <- prepared$periods[index]
    if (prepared$case == "un") {
      input <- prepared$dissimilarities[[as.character(period)]]
      stopifnot(!is.null(input))
      model <- stats::cmdscale(stats::as.dist(input), k = 2L, eig = TRUE, add = FALSE)
      xy <- model$points
      spectrum <- model$eig
    } else {
      stopifnot(prepared$case == "climate")
      rows <- features[features$time == period, , drop = FALSE]
      values <- as.matrix(rows[, prepared$feature_names, drop = FALSE])
      scaled <- scale(values, center = TRUE, scale = feature_sd)
      model <- eigen(crossprod(scaled), symmetric = TRUE)
      xy <- scaled %*% model$vectors[, 1:2, drop = FALSE]
      rownames(xy) <- as.character(rows$entity)
      spectrum <- model$values
    }
    # A tie inside the retained plane changes the basis only. A tie with the
    # first discarded direction changes the plane and its fitted distances.
    stopifnot(ncol(xy) == 2L, !is.null(rownames(xy)),
              !anyDuplicated(rownames(xy)), all(is.finite(xy)))
    threshold <- 1e-10 * max(abs(spectrum))
    third <- if (length(spectrum) >= 3L) spectrum[3L] else 0
    list(xy = xy, rank_two = spectrum[2L] > threshold,
         boundary_tie = abs(spectrum[2L] - third) <= threshold)
  })
}

application_registration <- function(source, target, omit = character()) {
  ids <- setdiff(intersect(rownames(source), rownames(target)), omit)
  if (length(ids) < 3L) stop("Fewer than three shared registration entities.")
  from <- source[ids, , drop = FALSE]
  to <- target[ids, , drop = FALSE]
  from_centered <- scale(from, scale = FALSE)
  to_centered <- scale(to, scale = FALSE)
  has_rank_two <- function(x) {
    singular <- svd(x, nu = 0L, nv = 0L)$d
    length(singular) >= 2L && singular[2L] > 1e-10 * singular[1L]
  }
  if (!has_rank_two(from_centered) || !has_rank_two(to_centered) ||
      !has_rank_two(crossprod(from_centered, to_centered))) {
    stop("Registration is rank deficient at the declared tolerance.")
  }
  fit <- vegan::procrustes(to, from, scale = FALSE, symmetric = FALSE)
  # Predict every source entity, including entrants outside the matched subset.
  aligned <- stats::predict(fit, newdata = source, truemean = TRUE)
  rownames(aligned) <- rownames(source)
  aligned
}

reference_checks <- function(prepared, maps, fitted, reference, tolerance) {
  period <- prepared$periods
  independent <- lapply(maps, "[[", "xy")
  identifiable <- vapply(maps, function(x) x$rank_two && !x$boundary_tie, logical(1))
  movement <- driftmapR::measure_drift(fitted)
  rows <- vector("list", length(period))
  for (i in seq_along(period)) {
    if (i > 1L) {
      to <- if (reference == "first") 1L else i - 1L
      independent[[i]] <- application_registration(maps[[i]]$xy, independent[[to]])
    }
    app <- application_xy(fitted$aligned[fitted$aligned$time == period[i], ])
    xyz <- independent[[i]]
    stopifnot(setequal(rownames(app), rownames(xyz)))
    xyz <- xyz[rownames(app), , drop = FALSE]
    distance_error <- max(abs(stats::dist(xyz) - stats::dist(app)))
    n_shared <- 0L
    movement_error <- NA_real_
    movement_unique <- NA
    if (i > 1L) {
      prior <- independent[[i - 1L]]
      common <- intersect(rownames(prior), rownames(xyz))
      actual <- movement[movement$time_from == period[i - 1L] &
                           movement$time_to == period[i], ]
      stopifnot(!anyDuplicated(actual$entity), setequal(actual$entity, common))
      n_shared <- length(common)
      expected <- sqrt(rowSums((xyz[common, , drop = FALSE] -
                                  prior[common, , drop = FALSE])^2))
      movement_error <- max(abs(expected - actual$distance[match(common, actual$entity)]))
      # Previous-reference magnitudes are invariant to the orientation of earlier
      # fits. First-reference movements also require an identifiable first plane.
      movement_unique <- all(identifiable[c(i - 1L, i)]) &&
        (reference != "first" || identifiable[1L])
    }
    rows[[i]] <- data.frame(reference = reference, time = period[i],
                            rank_two = maps[[i]]$rank_two, boundary_tie = maps[[i]]$boundary_tie,
                            pairwise_comparable = identifiable[i], adjacent_comparable = movement_unique,
                            pairwise_count = choose(nrow(app), 2L), adjacent_count = n_shared,
                            max_pairwise_error = distance_error, max_movement_error = movement_error,
                            tolerance = tolerance)
  }
  stopifnot(sum(vapply(rows, "[[", numeric(1), "adjacent_count")) == nrow(movement))
  do.call(rbind, rows)
}

application_known_controls <- function(xy, tolerance, seed) {
  # Fix entity selection independently of its observed displacement.
  xy <- xy[order(rownames(xy), method = "radix"), , drop = FALSE]
  ids <- rownames(xy)
  radius <- map_radius(xy)
  to_table <- function(values, time) {
    data.frame(entity = rownames(values), time = time, x = values[, 1L], y = values[, 2L])
  }
  measure_pair <- function(values, anchors = NULL) {
    input <- rbind(to_table(xy, 1L), to_table(values, 2L))
    raw <- driftmapR::drift_data(input, periods = 1:2)
    fit <- driftmapR::align_snapshots(raw, anchors = anchors, scale = FALSE)
    driftmapR::measure_drift(fit)
  }
  set.seed(seed)
  trials <- lapply(seq_len(100L), function(i) {
    angle <- stats::runif(1L, -pi, pi)
    transform <- matrix(c(cos(angle), sin(angle), -sin(angle), cos(angle)), 2L)
    reflect <- i %% 2L == 0L
    if (reflect) transform[, 1L] <- -transform[, 1L]
    translation <- stats::runif(2L, -5, 5) * radius
    rotated <- sweep(xy %*% transform, 2L, translation, "+")
    error <- max(measure_pair(rotated)$distance)
    data.frame(trial = i, reflected = reflect, angle = angle, tx = translation[1L],
               ty = translation[2L], max_apparent_distance = error, tolerance = tolerance,
               pass = error < tolerance)
  })
  held_out <- ids[1L]
  shifted <- xy
  shifted[held_out, 1L] <- shifted[held_out, 1L] + radius
  # Transform both axes after the held-out shift. Only unshifted entities fit
  # the frame. Check direction as well as size, and every stationary entity.
  rotated <- sweep(shifted[, 2:1, drop = FALSE], 2L, c(2, -3) * radius, "+")
  displacement <- measure_pair(rotated, anchors = setdiff(ids, held_out))
  moved <- displacement[displacement$entity == held_out, ]
  vector_error <- sqrt((moved$dx - radius)^2 + moved$dy^2)
  controls <- data.frame(held_out = held_out, reference_radius = radius,
                         magnitude_error = abs(moved$distance - radius),
                         vector_error = vector_error,
                         max_stationary_error = max(displacement$distance[displacement$entity != held_out]),
                         tolerance = tolerance)
  gap_data <- rbind(to_table(xy, 1L), to_table(xy[ids != held_out, , drop = FALSE], 2L),
                    to_table(xy, 3L))
  gap_fit <- driftmapR::align_snapshots(driftmapR::drift_data(gap_data, periods = 1:3),
                                        scale = FALSE)
  gap_rows <- driftmapR::measure_drift(gap_fit)
  controls$gap_rows <- sum(gap_rows$entity == held_out | gap_rows$time_to - gap_rows$time_from != 1L)
  controls$other_rows <- nrow(gap_rows)
  controls$expected_other_rows <- 2L * (length(ids) - 1L)
  controls$pass <- with(controls, magnitude_error < tolerance && vector_error < tolerance &&
                          max_stationary_error < tolerance && gap_rows == 0L &&
                          other_rows == expected_other_rows)
  list(rigid = do.call(rbind, trials), holdout = controls)
}

sensitivity_fit_pair <- function(source, target, omitted) {
  # A two-period fit lets one non-identifiable omission be reported without
  # discarding all the other estimable transitions in the same sensitivity run.
  make_rows <- function(xy, time) {
    data.frame(entity = rownames(xy), time = time, x = xy[, 1L], y = xy[, 2L])
  }
  shared <- intersect(rownames(source), rownames(target))
  anchors <- setdiff(shared, omitted)
  pair <- rbind(make_rows(target, 1L), make_rows(source, 2L))
  raw <- driftmapR::drift_data(pair, periods = 1:2)
  tryCatch({
    if (length(anchors) < 3L) stop("Fewer than three registration entities.")
    fit <- driftmapR::align_snapshots(raw, anchors = anchors, scale = FALSE)
    list(xy = application_xy(fit$aligned[fit$aligned$time == 2L, ]),
         count = length(anchors), reason = "")
  }, error = function(e) {
    reason <- conditionMessage(e)
    if (!grepl("rank-deficient|collinear|degenerate geometry|Fewer than three", reason)) stop(e)
    list(xy = NULL, count = length(anchors), reason = reason)
  })
}

application_sensitivity <- function(embedding, primary, first, reference_maps, tolerance, output_dir) {
  periods <- embedding$settings$periods
  raw_maps <- lapply(periods, function(period) {
    application_xy(embedding$coordinates[embedding$coordinates$time == period, ])
  })
  primary_values <- driftmapR::measure_drift(primary)
  transitions <- lapply(seq.int(2L, length(periods)), function(end) {
    rows <- primary_values[primary_values$time_to == periods[end], c("entity", "distance")]
    rows[order(rows$entity, method = "radix"), , drop = FALSE]
  })
  labels <- lapply(transitions, "[[", "entity")
  top_ten <- function(ids, values) {
    # Alphabetical byte order supplies the prespecified display tiebreaker.
    # Spearman correlation retains statistical ties as average ranks.
    ids[head(order(-values, ids, method = "radix"), 10L)]
  }
  first_values <- driftmapR::measure_drift(first)
  all_ranges <- list()
  all_agreements <- list()
  for (ref in c("previous", "first")) {
    baseline <- if (ref == "previous") primary_values else first_values
    # Omit only entities that fit at least one map for this reference strategy.
    fits <- if (ref == "previous") primary else first
    possible <- sort(unique(unlist(fits$transformations$matched_entities)), method = "radix")
    omissions <- c(NA_character_, possible)
    values <- lapply(labels, function(ids) {
      matrix(NA_real_, nrow = length(ids), ncol = length(omissions))
    })
    for (scenario in seq_along(omissions)) {
      omitted <- omissions[scenario]
      previous_first_fit <- list(xy = raw_maps[[1L]], reason = "")
      previous_reference <- reference_maps[[1L]]$xy
      for (end in seq.int(2L, length(periods))) {
        t <- end - 1L
        ids <- labels[[t]]
        target_index <- if (ref == "previous") t else 1L
        target <- raw_maps[[target_index]]
        fitting_ids <- intersect(rownames(target), rownames(raw_maps[[end]]))
        reason <- ""
        reference_error <- NA_real_
        independent_reason <- ""
        if (is.na(omitted)) {
          expected <- baseline[baseline$time_to == periods[end], ]
          stopifnot(setequal(ids, expected$entity))
          distances <- expected$distance[match(ids, expected$entity)]
        } else {
          fit <- sensitivity_fit_pair(raw_maps[[end]], target, omitted)
          # Previous-reference magnitudes are invariant to a common rigid
          # rotation and translation of this pair. A local two-period fit
          # therefore yields the same magnitudes as chaining from period one.
          prior <- if (ref == "previous") list(xy = target, reason = "") else previous_first_fit
          reason <- paste(unique(c(prior$reason, fit$reason)[nzchar(c(prior$reason, fit$reason))]),
                          collapse = " | ")
          if (nzchar(reason)) {
            distances <- rep(NA_real_, length(ids))
          } else {
            distances <- sqrt(rowSums((fit$xy[ids, , drop = FALSE] -
                                         prior$xy[ids, , drop = FALSE])^2))
          }
          previous_first_fit <- fit
          # Check each omission against base embeddings and a separately chained
          # vegan registration. Start a new local frame after a geometry break;
          # this preserves estimable later adjacent magnitudes.
          vegan_target <- if (ref == "first") reference_maps[[1L]]$xy else previous_reference
          if (is.null(vegan_target)) vegan_target <- reference_maps[[t]]$xy
          checked <- tryCatch(
            list(xy = application_registration(reference_maps[[end]]$xy, vegan_target, omit = omitted),
                 reason = ""),
            error = function(e) {
              msg <- conditionMessage(e)
              if (!grepl("rank deficient|Fewer than three", msg)) stop(e)
              list(xy = NULL, reason = msg)
            }
          )
          previous_xy <- if (ref == "previous") vegan_target else previous_reference
          independent_reason <- checked$reason
          if (is.null(previous_xy) && !nzchar(independent_reason)) {
            independent_reason <- "Previous first-reference fit unavailable."
          }
          if (nzchar(reason) != nzchar(independent_reason)) {
            stop("Package and independent comparator disagree on registration eligibility.")
          }
          boundary_ok <- !reference_maps[[end]]$boundary_tie && !reference_maps[[t]]$boundary_tie &&
            (ref != "first" || !reference_maps[[1L]]$boundary_tie)
          if (!nzchar(reason) && boundary_ok) {
            independent_distance <- sqrt(rowSums((checked$xy[ids, , drop = FALSE] -
                                                    previous_xy[ids, , drop = FALSE])^2))
            reference_error <- max(abs(distances - independent_distance))
            if (!is.finite(reference_error) || reference_error >= tolerance) {
              stop("Sensitivity reference comparison failed: ", ref, ", omitted ", omitted,
                   ", period ", periods[end], ", maximum error ", reference_error)
            }
          }
          previous_reference <- checked$xy
        }
        values[[t]][, scenario] <- distances
        reference_distance <- transitions[[t]]$distance
        top_count <- min(10L, length(ids))
        valid <- all(is.finite(distances)) && !nzchar(reason)
        variable_ranks <- valid && length(unique(distances)) > 1L &&
          length(unique(reference_distance)) > 1L
        overlap <- if (valid) length(intersect(top_ten(ids, distances),
                                               top_ten(ids, reference_distance))) else NA_integer_
        key <- paste(ref, scenario, end, sep = "/")
        all_agreements[[key]] <- data.frame(
          reference = ref, omitted = omitted, time_from = periods[t], time_to = periods[end],
          n_entities = length(ids), registration_count = length(setdiff(fitting_ids, omitted)),
          omitted_present_in_fit = !is.na(omitted) && omitted %in% fitting_ids,
          spearman_vs_primary = if (variable_ranks) stats::cor(distances, reference_distance,
                                                              method = "spearman") else NA_real_,
          top_ten_overlap = overlap, top_count = top_count,
          max_independent_omission_error = reference_error, tolerance = tolerance,
          independent_geometry_reason = independent_reason,
          status = if (valid) "computed" else "unavailable", reason = reason
        )
      }
    }
    for (t in seq_along(labels)) {
      samples <- values[[t]]
      # Every row has its all-entities reference run in column one. Failed
      # omission scenarios are explicit in the denominators and status table.
      low <- max.col(replace(-samples, is.na(samples), -Inf), ties.method = "first")
      high <- max.col(replace(samples, is.na(samples), -Inf), ties.method = "first")
      rows <- seq_len(nrow(samples))
      all_ranges[[paste(ref, t)]] <- data.frame(
        entity = labels[[t]], time_from = periods[t], time_to = periods[t + 1L],
        reference = ref, primary_distance = transitions[[t]]$distance, all_anchor_distance = samples[, 1L],
        min_distance = samples[cbind(rows, low)], min_omitted = omissions[low],
        max_distance = samples[cbind(rows, high)], max_omitted = omissions[high],
        scenarios_finite = rowSums(is.finite(samples)), scenarios_attempted = ncol(samples)
      )
    }
  }
  application_write(do.call(rbind, all_ranges), output_dir, "sensitivity-movement-ranges.csv")
  application_write(do.call(rbind, all_agreements), output_dir, "sensitivity-by-transition.csv")
}

run_application_controls <- function(prepared, embedding, primary, output_dir) {
  stopifnot(prepared$case %in% c("un", "climate"), dir.exists(output_dir),
            identical(primary$settings$reference, "previous"), identical(primary$settings$scale, FALSE),
            is.null(primary$settings$anchors))
  first <- driftmapR::align_snapshots(embedding, reference = "first", scale = FALSE)
  coordinates <- embedding$coordinates
  original <- application_xy(coordinates[coordinates$time == prepared$periods[1L], ])
  tolerance <- map_radius(original) * 1e-8
  stopifnot(is.finite(tolerance), tolerance > 0)
  controls <- application_known_controls(original, tolerance,
                                         seed = if (prepared$case == "un") 71079L else 9120L)
  application_write(controls$rigid, output_dir, "control-rigid.csv")
  application_write(controls$holdout, output_dir, "control-holdout-gap.csv")
  reference_maps <- application_reference_maps(prepared)
  checks <- rbind(reference_checks(prepared, reference_maps, primary, "previous", tolerance),
                  reference_checks(prepared, reference_maps, first, "first", tolerance))
  application_write(checks, output_dir, "reference-checks.csv")
  stopifnot(nrow(controls$rigid) == 100L, sum(controls$rigid$reflected) == 50L,
            all(controls$rigid$pass), isTRUE(controls$holdout$pass))
  comparable_movements <- which(checks$adjacent_comparable)
  stopifnot(all(checks$max_pairwise_error[checks$pairwise_comparable] < tolerance),
            all(checks$max_movement_error[comparable_movements] < tolerance))
  application_sensitivity(embedding, primary, first, reference_maps, tolerance, output_dir)
  invisible(checks)
}
