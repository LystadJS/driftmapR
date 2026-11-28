# driftmapR

R package **0.1.0 release candidate** for aligning repeated two-dimensional maps, measuring relative movement, matching supplied cluster labels, and paired-measurement-unit bootstrap refits. The public applications use UN voting and NOAA state climate data. [Application protocol](applications/PROTOCOL.md) · [Mathematics reading guide](documentation/MATHEMATICS_READING_GUIDE.md)

The canonical package source is in [driftmapR/](driftmapR/). The repository and R package both use the name `driftmapR`. The [November 28 consolidation audit](validation/2026-11-28/README.md) records how the GitHub source, local checkout, and T7 Shield preservation copy were reconciled.

## Use the package

From this repository's root, in R:

```r
install.packages(c("ggplot2", "clue"))
install.packages("driftmapR", repos = NULL, type = "source")
library(driftmapR)
help(package = "driftmapR")
```

Read the [complete command guide](documentation/PACKAGE_GUIDE.md) for all 10 public functions, three S3 methods, arguments, outputs, and limitations. Run the [synthetic-data tour](documentation/package-tour.R) with `Rscript documentation/package-tour.R tour-output`.

## Verified engineering status

On November 28, 2026, **2,619 expectations in 147 test blocks** passed on Windows R 4.5.3. All nine executable help topics passed. The installed-package tour exercised all ten exports and three S3 methods, including 100 coordinate-invariance checks.

The full `R CMD check --as-cran` built the PDF manual, checked the HTML manual and rebuilt all four vignettes. Its single NOTE concerns the prototype maintainer, new submission and development version. Bootstrap summaries remain descriptive. [Package check log](validation/2026-11-28/00check.log)

## Recovery and scientific evidence

The frozen S07-R1 study completed **6,480 panels and 1,313,520 draws** and passed its independent execution audit. The next scientific task is to review the coverage and delivery results together and document which claims they support. [Completion evidence](validation/2026-10-26/final-completion/progress.md) · [Prioritized next steps](validation/2026-11-28/README.md#next-steps)

Git versions the source, recovery scripts and compact verification records. The consolidated local workspace also holds the checked installable tarball, the verified private study archive and the extracted final analysis. The T7 holds a second copy of the sealed archive. [Preservation and restore record](validation/2026-10-26/restore-rehearsal/completed.md)
