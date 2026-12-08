# nf-core/plasmodiumdrugres: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.1.0dev - [unreleased]

### `Added`

- HTML report of quality-control, sanity-check and results plots (`plasmodiumdrugres_report.html` at the top of `--outdir`). Interactive Plotly figures are the default; `--report_interactive false` writes static ggplot PNGs to `figures/`. `--skip_report` omits the report. Locus and haplotype labels use the `gene` column on `sl_summary.tsv` and `ml_summary.tsv` when that column is present, and look names up from the amino-acid calls only when it is absent.
- When `--loci_of_interest_bed` includes a `gene` column, `sl_summary.tsv` and `ml_summary.tsv` include it after `variant`. Multi-locus values list one gene name per variant-string gene block, separated by `;`, in that same order. A blank `gene` cell uses that row's `gene_id`. If the same `gene_id` has a short name on another row, that name is used. Two different short names for one `gene_id` still stop the run.

### `Changed`

- Bump `pmotools` from 1.1.0 to 1.2.1 for the PMO extraction modules
- Pin [PGEcore](https://github.com/PlasmoGenEpi/PGEcore) to 0.2.0 (`bioconda::r-pgecore=0.2.0`) in every local module environment
- Omit `gene` from `amino_acid_calls.tsv.gz` and `collapsed_amino_acid_calls.tsv.gz` unless the run passes `--translate_loci_extra_args '--extra_loci_columns gene'`. PGEcore 0.2.0 only copies extra loci-BED columns when asked; `gene_id` and `aa_position` are always kept
- Default `--fem_seed` to 1 so FreqEstimationModel runs are reproducible. PGEcore 0.2.0 draws a random seed when `--seed` is omitted
- Publish `fem/<prefix>.convergence_summary.tsv` when `--mlaf_method FEM` is run. The file records the seed used and run-level convergence diagnostics
- Concatenate per-population summaries as text, so an empty population, a leading zero in a population code or sequence, or an extra column does not change type before the tables are bound
- Strip a trailing carriage return from population names read out of the population index lookup
- Require the PGEcore 0.2.0 input columns at parameter validation: loci of interest need `aa_position` and a 3-base span (`end - start == 3`); allele tables need a header with `specimen_name`, `target_name`, `seq`, and `reads` (rows are not validated at startup); panel BEDs need `length`; loci groups are validated for `group_id`, `gene_id`, and `aa_position`

### `Fixed`

- `mhaps_freq` with `--pmo_population_fields` keeps each population index on the SLAF table, so `MERGE_TABLES` can pair it with prevalence and MLAF. Previously every SLAF file was renamed `collapsed_amino_acid_calls` unless `--population_assignment` was set, and the merge failed
- Report a loci-of-interest codon-span error on the original BED line when the file contains blank lines
- `TRANSLATE_LOCI_OF_INTEREST` takes `--translate_loci_extra_args` and `--collapse_calls_by_summing` through `ext.args` (set in `conf/tools.config`) like the other wrappers, instead of a `val` input
- Add `tag` and `when: task.ext.when == null || task.ext.when` to all local modules
- Report `dplyr`, `readr`, `tibble` and `optparse` versions for the tidyverse-based local modules, drop `N/A` fallbacks from `versions.yml` and report the bare `pmotools-python` version number
- Pin all local module conda dependencies to the versions in their lock files

## v1.0.0 - [2026-10-09]

Initial release of nf-core/plasmodiumdrugres, created with the [nf-core](https://nf-co.re/) template.

nf-core/plasmodiumdrugres estimates the prevalence and frequency of drug resistance markers from targeted amplicon sequencing (microhaplotype) data. It was developed for _Plasmodium falciparum_, but can be applied to any polyclonal organism with microhaplotype data, a matching reference and a BED file of loci of interest.

Thanks to everyone who contributed to this release: @kathrynmurie, @nickjhathaway, @a-hubbard, @jorgeamaya.

### `Added`

- Input
  - Microhaplotype calls from a [Portable Microhaplotype Object (PMO)](https://plasmogenepi.github.io/PMO_Docs/) (`--pmo`, plain or gzip-compressed) or an allele table (`--allele_table`)
  - Populations taken from PMO metadata fields (`--pmo_population_fields`) or a population assignment file (`--population_assignment`); specimens without a population are reported in `unassigned_specimens.txt` and logged as a warning
  - Choice of how specimens with several library samples in a PMO are handled (`--pmo_replicate_libraries`)
  - Reference sequences from either a targeted reference (`--targeted_reference`) or a full genome reference (`--genome_reference`)
- Translation of microhaplotypes into amino acid calls at the drug resistance codons in `--loci_of_interest_bed`, summing calls across all targets covering a locus by default (`--collapse_calls_by_summing`)
- Single-locus allele frequency estimation with IDM, a naive estimator, or from microhaplotype frequencies estimated with Dcifer
- Multi-locus allele frequency estimation for haplotypes defined in `--loci_groups`, with MLBM, FEM or a naive estimator, plus single-locus frequencies derived from the multi-locus estimates
- Naive allele prevalence estimation
- Per-population analysis, with results merged into standardised `sl_summary.tsv` and `ml_summary.tsv` tables and the full tool-specific tables kept under `raw_summaries/`
- Estimation methods provided by the [PGEcore](https://github.com/PlasmoGenEpi/PGEcore) R package (Bioconda `r-pgecore`)
- Per-module Docker, Singularity and Conda environments for `linux/amd64` and `linux/arm64`
- `test` profile on a small PMO and `test_full` profile on MAD4HatTeR surveillance data from Eswatini, Namibia, South Africa and Zambia (1,646 specimens, Dataset 1 of the PMO paper, [Zenodo 10.5281/zenodo.20550920](https://doi.org/10.5281/zenodo.20550920))

### `Dependencies`

| Dependency              | Version |
| ----------------------- | ------- |
| `r-pgecore`             | 0.1.0   |
| `r-freqestimationmodel` | 0.1.1   |
