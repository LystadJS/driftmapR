# Reproduce the two applications

These scripts rebuild the UN voting and statewide climate examples using installed **driftmapR 0.1.0**. Run them from the repository root in fresh R sessions. The voting data require about 368 MB of disk space. Allow an additional 100 MB for the two sets of results and software-dependent temporary files. The analysis starts from the published [application protocol](PROTOCOL.md).

## Sources and access

**Voting.** United Nations Dag Hammarskjöld Library, *United Nations General Assembly voting data*, October 2026 release 6, accessed November 28, 2026. The application uses recorded votes on adopted resolutions of regular sessions 70–79. The UN record specifies noncommercial use with attribution. The acquisition script downloads the library's CSV directly into the local cache. Its content is separate from the package's MIT license. [Dataset and terms](https://digitallibrary.un.org/record/4060887)

**Climate.** Vose and colleagues (2014), *NOAA Monthly U.S. Climate Divisional Database (NClimDiv)*, NOAA National Climatic Data Center. The application uses the contiguous 48 states, monthly statewide mean temperature and monthly precipitation, 1991–2020. Both source files come from the November 5, 2026 release, accessed November 28, 2026. The replication bundle attributes NOAA and includes lossless gzip copies of the dated files and codebook because the live directory rotates. The state-month averages and figures are our analysis. [Dataset and use constraints](https://doi.org/10.7289/V5M32STR) · [NOAA distribution directory](https://www.ncei.noaa.gov/monitoring-content/data/us/climdiv/monthly/current/)

Original filenames, download addresses and SHA-256 digests are in [acquire.R](acquire.R). Existing files are verified before use. If automated access to the UN record is unavailable, download its named October 2026 version in your browser, place it in `dist/applications/raw/`, and rerun the acquisition command. A different vintage requires an explicit protocol amendment.

## Rebuild and compare

Install the release candidate and the additional replication packages in a library on R's search path. The following example uses a source checkout.

```r
install.packages(c("ggplot2", "clue", "digest", "data.table", "vegan", "ps"))
install.packages("driftmapR", repos = NULL, type = "source")
```

Run these commands from a shell. Only the acquisition step needs an internet connection. Each run requires a new or empty output directory. A single application run includes data checks, primary estimates, alternative references, omitted-entity sensitivity, and the independent numerical controls. The comparator hashes every analytical CSV in each rebuild and checks both pairs of resource receipts.

```sh
Rscript --vanilla applications/acquire.R
Rscript --vanilla applications/run.R un dist/applications/release1/un
Rscript --vanilla applications/run.R climate dist/applications/release1/climate
Rscript --vanilla applications/run.R un dist/applications/release2/un
Rscript --vanilla applications/run.R climate dist/applications/release2/climate
Rscript --vanilla applications/compare.R
```

On November 28, 2026, Windows R 4.5.3 with driftmapR 0.1.0 reproduced all **19 UN tables** and **16 climate tables** byte for byte in two fresh processes per case. Including the independent and sensitivity checks, the UN runs took 39.65–44.86 seconds and the climate runs took 6.00–6.81 seconds. Windows reported a maximum process working set of 561,426,432 bytes across the four runs on an Intel Core i5-14600K with 34,063,032,320 bytes of system RAM. Absolute output hashes identify this runtime's files. Numerical text rendering and eigenspace orientation can vary across platforms. The geometry checks in each run compare results within their prespecified scale-relative tolerance. [Run comparison](evidence/repeatability.csv) · [UN table hashes](evidence/un-output-hashes.csv) · [Climate table hashes](evidence/climate-output-hashes.csv)

## Read the output

| Question | Files in each case directory |
|---|---|
| Who entered each map, and why? | UN `source_sessions.csv`, `resolution_reconciliation.csv`, `eligibility.csv`, `entity_labels.csv`, and `pair_overlap.csv`. NOAA `input_counts.csv`, `state_profiles.csv`, and the two source-scope tables. |
| Could the UN agenda have changed? | `agenda_composition.csv` and `agenda_changes.csv` count exact source agenda-title labels, including any composite labels. A renamed heading can contribute to apparent agenda turnover. |
| What did two dimensions retain? | `embedding_diagnostics.csv` gives retained inertia, negative spectrum, boundary ties, and MDS reconstruction errors. `embedding_warnings.csv` preserves emitted messages. |
| What moved relative to the fitted frame? | `aligned_coordinates.csv`, `movement.csv`, `transitions.csv`, and `registration_diagnostics.csv`. Country codes use the original UN member identifiers. Climate period labels are starting years of five-year blocks. |
| How sensitive are the estimates? | `sensitivity-movement-ranges.csv` gives the range over fitting-set omissions for each reference. `sensitivity-by-transition.csv` records each scenario's rank correlation, overlap with the primary ten largest movements, and independent numerical check where applicable. |
| Did the controls pass? | `control-rigid.csv`, `control-holdout-gap.csv`, and `reference-checks.csv`, together with the omitted-entity reference checks above. |
| What did a run cost? | `benchmark.csv` gives elapsed analysis time and the operating system's process high-water mark on Windows or Linux. It excludes acquisition and library installation. `session-info.txt` records package and R versions. |

The parsers retain the source column names until they construct the package inputs. UN `session` defines an occasion, `undl_id` identifies a voting record, `ms_code` identifies a member, and `ms_vote` records yes, no, abstention or non-voting. An absent member row and a recorded non-vote receive separate participation counts. NOAA's three-digit state sequence is separate from FIPS identifiers. Monthly mean temperatures are in degrees Fahrenheit and precipitation totals are in inches. The application averages each calendar month across the five years within its block.
