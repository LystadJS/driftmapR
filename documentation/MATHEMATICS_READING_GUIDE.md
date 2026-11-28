# The mathematics behind driftmapR

**Start with the question the article must answer. If two maps of the same entities look different, what part of that difference survives a defensible change of coordinate frame?** Read modules 1–4 to explain the geometric answer. Read 5–7 to explain how the package handles cluster labels and resampling. Read 8–9 before interpreting the research simulations. Each exercise has an answer check and points to the implementation that makes the choice consequential.

## The core reading sequence

### 1. What can change when the points stay put?

**Read** Trefethen and Bau, *Numerical Linear Algebra*, lectures 1–5, especially orthogonal matrices, norms and the singular value decomposition. Sketch a triangle, reflect it in a mirror, then translate it. Its vertex coordinates change twice. Its three side lengths never change. A uniform enlargement preserves angles and multiplies lengths. This is why scaling is an explicit analysis choice in driftmapR. [Author's course and first five lectures](https://people.maths.ox.ac.uk/trefethen/text.html)

**Try it.** Use triangle vertices (0,0), (3,0), (0,4). Reflect across the vertical axis, then add five to every horizontal coordinate. Check all three pairwise distances before and after. They should still be 3, 4, and 5. Now double both coordinates. Explain why permitting a scale fit would absorb a genuine uniform expansion. **Article use:** motivate the default fixed scale with this example. [Alignment implementation](../driftmapR/R/alignment.R)

### 2. Where do PCA map coordinates come from?

**Read** Jolliffe and Cadima, “Principal component analysis: a review and recent developments,” especially the introductory derivation, covariance versus correlation PCA, and scores versus loadings. Then inspect the return values of R's SVD-based PCA. A country or state is a point in the score map. A loading gives a feature's contribution to an axis. Its sign may flip along with the corresponding score axis. Feature scaling changes which differences count most. [Jolliffe and Cadima](https://doi.org/10.1098/rsta.2015.0202) · [R's PCA manual](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/prcomp.html)

**Try it.** Fit PCA twice to the same climate profiles, measuring precipitation once in inches and once in millimetres. With first-period standardization recalculated in the corresponding units, inter-state score distances should agree up to rounding. Without standardization they can change. Explain what within-period centering does to a temperature increase identical across all states. **Article use:** justify the 24-feature construction, units and baseline scaling. [Embedding implementation](../driftmapR/R/embedding.R)

### 3. When does a table of distances have a two-dimensional map?

**Read** Gower (1966) on recovering coordinates by double-centering squared distances. Follow with Gower and Legendre (1986) on metric and Euclidean dissimilarities. The eigenvalues describe what geometry the dissimilarities support. Retaining only two positive directions discards information. Material negative eigenvalues add another difficulty: the full dissimilarities cannot all be reproduced as ordinary Euclidean distances. [Gower](https://doi.org/10.1093/biomet/53.3-4.325) · [Gower and Legendre](https://www.numericalecology.com/Reprints/Gower%26Leg_JClass86.pdf) · [R's classical MDS manual](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/cmdscale.html)

**Try it.** Start with the three triangle distances from module 1 and recover a map with classical MDS. Compare pairwise distances, since the recovered axes may point in different directions. Now imagine two country pairs whose voting disagreements were measured on different resolutions because of absences. Equal numerical dissimilarities can then summarize different agendas. **Article use:** distinguish roll-call overlap, negative eigenvalues, retained positive inertia, and reconstruction error. Each answers a different question. [Classical MDS kernel](../driftmapR/R/cmds-kernel.R)

### 4. What exactly does Procrustes alignment estimate?

**Read** Schönemann (1966), sections 1–3. Derive the orthogonal least-squares fit after centering the matched entities. Rigid registration permits rotation or reflection. Translation comes from the fitted centroids. Read Gower (1975) afterwards for the different objective of aligning several configurations to a common consensus. The package implements pairwise first-period and previous-period references. [Schönemann](https://web.stanford.edu/class/cs273/refs/procrustes.pdf) · [Gower](https://doi.org/10.1007/BF02291478) · [vegan's implementation and defaults](https://vegandevs.github.io/vegan/reference/procrustes.html)

Here is a notation crosswalk for the three-anchor, two-coordinate exercise. All three anchor identities and the coordinate order are held fixed. The population interpretation is frequentist. A population transformation, when identified, is fixed and unknown. A transformation fitted to random inputs is an estimator before observation and an observed numerical estimate afterwards.

| Symbol | Object/meaning | Dimensions | Status | Conditioning |
|---|---|---|---|---|
| Source $A$ → $\mathsf{X}$ | Centered source-map coordinates, one anchor per row | 3 by 2 | Observed matrix | Selected anchors and source map fixed |
| Source $B$ → $\mathsf{Y}$ | Centered reference-map coordinates in the same entity order | 3 by 2 | Observed matrix | Same anchors and reference map fixed |
| Source $T$ → $\mathsf{R}$ | Candidate orthogonal row-coordinate rotation or reflection | 2 by 2 | Deterministic optimization variable | Both observed coordinate matrices fixed |
| $\widehat{\mathsf{R}}$ | Selected least-squares transformation, stored in the package's rotation field | 2 by 2 | Observed estimate | Both maps, anchor identities, fixed scale |
| Source $E$ → $\widehat{\mathsf{E}}$ at the fitted solution | Source coordinates after fitted rotation minus target coordinates, using the paper's sign convention | 3 by 2 | Deterministic fitted discrepancy | Both maps and fitted transform fixed |

**Try it.** Fit the triangle from module 1 to its reflected copy using all three vertices. The fitted residuals should be zero to numerical precision. Add a fourth point, move only that point, and fit on the original three. The fourth point should retain its known movement. Include the fourth point in the fit and observe how some apparent movement passes to its neighbors. Three collinear anchors fail the package's identification check. **Article use:** distinguish residual alignment error on anchors from movement on a held-out entity. The printed radial RMSE divides squared residual length by the number of fitted entities before taking the square root. [Fitting details](../driftmapR/man/align_snapshots.Rd) · [Movement definitions](../driftmapR/man/measure_drift.Rd)

### 5. Why can similar data give different axes, and why can anchors change a conclusion?

**Read** Yu, Wang and Samworth (2015), introduction and their subspace perturbation bound. The separation between the retained plane and the next direction matters. Nearly equal first and second eigenvalues can make the axes within the plane unstable while leaving the plane well determined. Nearly equal second and third eigenvalues can make the *plane itself* unstable. Registration can undo a change of basis within a plane. It cannot recover a direction lost at truncation. [Authors' paper](https://arxiv.org/abs/1405.0680)

**Try it.** Compare diagonal covariance spectra with entries (5, 4, 1) and (5, 4, 3.999). Add the same small off-diagonal perturbation between the second and third directions. Compare the two planes using projection matrices. Next, remove an entity in the middle of a three-period trajectory. The expected number of movement records spanning that gap is zero. **Article use:** explain why the package separately reports embedding quality, overlap and registration geometry. None of these diagnostics certifies that an anchor is substantively stable. [Public diagnostic contract](../driftmapR/man/embed_snapshots.Rd)

### 6. How can clusters retain an identity after their labels change?

**Read** Kuhn (1955) for optimal one-to-one assignment and Hornik (2005) for the R clustering infrastructure. For comparison, Hubert and Arabie (1985) explain agreement between partitions after allowing for chance. A partition-agreement score compares whole partitions. A cross-period assignment proposes individual label correspondences. [Kuhn](https://doi.org/10.1002/nav.3800020109) · [Hornik](https://www.jstatsoft.org/article/view/v014i12) · [Hubert and Arabie](https://doi.org/10.1007/BF01908075)

**Try it.** Give the first old cluster overlaps of 9 and 8 with two new clusters, and the second old cluster overlaps of 8 and 0. A greedy choice of 9 loses to the two cross-matches totaling 16. Repeat with an all-tied table, then add an entity with no label. Trace the Jaccard eligibility filter, the optimal shared-member count, the tie diagnostic, and the unmatched result. **Article use:** explain why a rename, ambiguous correspondence, and an observed split candidate have different meanings. [Matching and tie policy](../driftmapR/inst/validation/cluster-correspondence.md)

### 7. What does the descriptive bootstrap actually resample?

**Read** Efron (1979), then Efron and Tibshirani's *An Introduction to the Bootstrap*, the sections on standard errors, pairs and percentiles. Künsch (1989) introduces the extra problem caused by serial dependence. Identify the measurement unit and trace one sampled unit through both periods before interpreting any variability. The package holds the observed entities and schedule fixed, resamples paired measurement units with replacement, refits the embedding and registration, and places draws in a common frame. Dependence within a declared unit differs from dependence across units. [Efron](https://doi.org/10.1214/aos/1176344552) · [Efron and Tibshirani](https://www.routledge.com/An-Introduction-to-the-Bootstrap/EfronTibshirani/p/book/9780412042317) · [Künsch](https://doi.org/10.1214/aos/1176347265)

**Try it.** Draw a measurement block twice. Compare physically repeating its feature columns with applying the corresponding multiplicity weights under identical preprocessing. Track the attempted, successful and failed refits. Summaries condition on successful draws and the declared design. R's type-7 empirical quantiles interpolate ordered draws. The Monte Carlo standard error of their *mean* measures numerical sampling variability of that mean, distinct from the spread of the draws. Read L'Ecuyer and colleagues for how independent random streams support reproducibility and Hyndman and Fan for the quantile convention. **Article use:** explain why resolutions from different UN sessions and serially dependent climate months cannot automatically serve as independent paired units. [Resampling specification](../driftmapR/inst/validation/bootstrap-specification.md) · [L'Ecuyer et al.](https://doi.org/10.1287/opre.50.6.1073.358) · [Hyndman and Fan](https://doi.org/10.1080/00031305.1996.10473566)

## Deeper reading for the private inference review

### 8. What additional theory would a confidence region need?

Read the multivariate-mean confidence ellipse lesson for positive-definite covariance, principal axes, quadratic distance and Hotelling's finite-sample normal reference. Then read Efron's jackknife account and van der Vaart's chapters on the delta method and bootstrap. A normal-theory mean is a valuable control with known assumptions. A displacement obtained after embedding, selecting a plane, aligning, and possibly failing a fit has a different sampling law. Occurrence-level jackknife deletion in a resample must account for repeated observations. Studentization also requires a usable covariance estimate for the relevant fit. [Multivariate confidence regions](https://online.stat.psu.edu/stat505/Lesson07) · [Efron's jackknife lectures](https://doi.org/10.1137/1.9781611970319) · [van der Vaart](https://www.cambridge.org/core/books/asymptotic-statistics/A3C7DAD3F7E66A1FA60E9C8FE132EE1D) · [Package research specification](../driftmapR/inst/validation/studentized-region-specification.md)

**Try it.** Sketch a cloud of displacements lying almost on a line. Explain why inversion of its covariance is sensitive to noise in the thin direction. At true zero displacement, explain why a displacement magnitude can be positive through noise alone and a direction angle is undefined at the origin. Describe the roles of covariance scale, nonlinear remainder, finite simulation budget and selective delivery. **Article use:** draw the boundary of the descriptive release. Treat private calibration questions as background for the author.

### 9. What would count as convincing validation?

Read Morris, White and Crowther (2019) on aims, data-generating mechanisms, estimands, methods, performance measures and Monte Carlo error. Read Wilson (1927) for an interval around a binomial proportion. A coverage estimate needs an explicit denominator. Missing intervals can make performance conditional on delivery look much better than the yield across all planned cases. Paired comparisons of two methods evaluated on the same datasets must preserve their pairing. [Simulation-study design](https://doi.org/10.1002/sim.8086) · [Wilson](https://doi.org/10.1080/01621459.1927.10502953)

**Try it.** Suppose a method returns regions on 80 of 100 planned datasets. Of those, 76 cover the known truth. Delivery is 80%, conditional coverage is 95%, and covered yield is 76%. If none is delivered, conditional coverage is undefined and covered yield is zero. These are invented teaching counts. For the public article, distinguish a known rigid-transformation control, independent numerical agreement, and sensitivity on real observations. Only the deliberately imposed movements have known truth. [Frozen application protocol](../applications/PROTOCOL.md)

## Turn reading into an article

1. **First pass.** Read Schönemann, Jolliffe and Cadima, Gower (1966), and the two package help pages for alignment and movement. Write a paragraph explaining what constitutes movement relative to an anchor set. Include an example where two legitimate references give different answers.
2. **Second pass.** Work both application exercises and the assignment example. Draft the methods table with one row for the input, embedding, registration reference, movement output and failure diagnostics in each application. Credit the original methods and identify the specific work the software automates.
3. **Before writing limitations.** Work the paired-unit and selective-delivery exercises, then explain to a reader why 100 successful rigid-transformation controls cannot establish 95% interval coverage. Use the simulation literature to justify what each benchmark can demonstrate.
4. **Before submission.** Have an independent reader reconstruct a figure from the public scripts, explain the reference frame, and identify one conclusion that would change under a different anchor choice. Record what they needed the documentation to explain. [R Journal author guidance](https://journal.r-project.org/submissions.html)
