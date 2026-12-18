# Data helpers for the pipeline HTML report.
# Read summary tables, turn variant strings into locus and haplotype labels,
# and page populations for the figures.
# Locus labels are gene:aa_position. A gene column on sl_summary or ml_summary is used
# when present. Otherwise the name comes from the coverage or amino-acid call tables.
# Example: dhfr-ts:51.

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(readr)
  library(stringr)
  library(tidyr)
  library(tibble)
})

read_tsv_if_exists <- function(path) {
  if (is.null(path) || !nzchar(path) || !file.exists(path)) {
    return(tibble())
  }
  info <- file.info(path)
  if (isTRUE(info$isdir)) {
    return(tibble())
  }
  out <- read_tsv(path, show_col_types = FALSE)
  if (nrow(out) == 0) {
    return(out)
  }
  out
}

# Split a single-locus variant string gene_id:aa_position:aa into columns.
parse_sl_variant <- function(variant) {
  parts <- strsplit(as.character(variant), ":", fixed = TRUE)
  tibble(
    variant = as.character(variant),
    gene_id = vapply(parts, function(p) {
      if (length(p) < 3) {
        return(NA_character_)
      }
      paste(p[seq_len(length(p) - 2L)], collapse = ":")
    }, character(1)),
    aa_position = vapply(parts, function(p) {
      if (length(p) < 3) {
        return(NA_character_)
      }
      p[length(p) - 1L]
    }, character(1)),
    aa = vapply(parts, function(p) {
      if (length(p) < 3) {
        return(NA_character_)
      }
      p[length(p)]
    }, character(1))
  )
}

missing_chr <- function(x) {
  x <- trimws(as.character(x))
  is.na(x) | !nzchar(x) | x %in% c("NA", "NaN", ".")
}

# gene:aa_position when gene is present; otherwise gene_id:aa_position.
# Recycle to a common length first. ifelse() otherwise keeps only the first
# gene_id when gene is a length-1 missing value.
locus_label <- function(gene, gene_id, aa_position) {
  n <- max(length(gene), length(gene_id), length(aa_position), 1L)
  gene <- rep_len(as.character(gene), n)
  gene_id <- rep_len(as.character(gene_id), n)
  aa_position <- rep_len(as.character(aa_position), n)
  prefix <- ifelse(missing_chr(gene), gene_id, gene)
  ifelse(missing_chr(aa_position), prefix, paste0(prefix, ":", aa_position))
}

gene_name_for_id <- function(gene_id, gene_lookup = tibble()) {
  gene_id <- as.character(gene_id)
  if (nrow(gene_lookup) == 0 || !"gene_id" %in% names(gene_lookup)) {
    return(gene_id)
  }
  hit <- match(gene_id, as.character(gene_lookup$gene_id))
  gene <- if ("gene" %in% names(gene_lookup)) as.character(gene_lookup$gene)[hit] else NA_character_
  ifelse(is.na(hit) | missing_chr(gene), gene_id, gene)
}

# One gene name per gene_id, taken from the amino-acid calls and the coverage table.
collect_gene_lookup <- function(aa_calls = tibble(), coverage = tibble()) {
  gene_tables <- list()
  gene_rows_from <- function(df) {
    if (nrow(df) == 0 || !"gene_id" %in% names(df)) {
      return(NULL)
    }
    tibble(
      gene_id = as.character(df$gene_id),
      gene = if ("gene" %in% names(df)) as.character(df$gene) else NA_character_
    )
  }
  gene_tables <- c(gene_tables, list(gene_rows_from(aa_calls), gene_rows_from(coverage)))
  gene_tables <- Filter(Negate(is.null), gene_tables)
  if (length(gene_tables) == 0) {
    return(tibble(gene_id = character(), gene = character()))
  }
  bind_rows(gene_tables) %>%
    mutate(gene = ifelse(missing_chr(.data$gene), NA_character_, trimws(.data$gene))) %>%
    group_by(.data$gene_id) %>%
    summarise(
      gene = {
        x <- .data$gene[!is.na(.data$gene)]
        if (length(x)) x[[1]] else NA_character_
      },
      .groups = "drop"
    )
}

# One short name per gene_id from a summary gene column.
# That column lists one name per ';'-separated variant block, in the same order.
# A row is skipped when the two sides do not have the same number of blocks.
gene_lookup_from_summary <- function(variant, gene) {
  variant <- as.character(variant)
  gene <- as.character(gene)
  rows <- lapply(seq_along(variant), function(i) {
    if (missing_chr(variant[i]) || missing_chr(gene[i])) {
      return(NULL)
    }
    parts <- strsplit(variant[i], ";", fixed = TRUE)[[1]]
    names <- trimws(strsplit(gene[i], ";", fixed = TRUE)[[1]])
    if (length(parts) != length(names)) {
      return(NULL)
    }
    tibble(
      gene_id = sub(":.*$", "", parts),
      gene = names
    )
  })
  rows <- Filter(Negate(is.null), rows)
  if (length(rows) == 0) {
    return(tibble(gene_id = character(), gene = character()))
  }
  bind_rows(rows) %>%
    filter(!missing_chr(.data$gene_id), !missing_chr(.data$gene)) %>%
    group_by(.data$gene_id) %>%
    summarise(
      gene = {
        x <- unique(.data$gene)
        short <- x[!x %in% unique(.data$gene_id)]
        if (length(short)) short[[1]] else x[[1]]
      },
      .groups = "drop"
    )
}

# Summary names win. Amino-acid calls and coverage fill gene_ids the summary did not name.
gene_lookup_for_summary <- function(summary_df, aa_calls = tibble(), coverage = tibble()) {
  from_summary <- if (all(c("gene", "variant") %in% names(summary_df))) {
    gene_lookup_from_summary(summary_df$variant, summary_df$gene)
  } else {
    tibble(gene_id = character(), gene = character())
  }
  stacked <- bind_rows(from_summary, collect_gene_lookup(aa_calls, coverage))
  if (nrow(stacked) == 0) {
    return(tibble(gene_id = character(), gene = character()))
  }
  stacked %>%
    group_by(.data$gene_id) %>%
    summarise(
      gene = {
        x <- .data$gene[!missing_chr(.data$gene)]
        if (length(x)) x[[1]] else NA_character_
      },
      .groups = "drop"
    )
}

# Split a concatenated gene:pos:aa_gene:pos:aa string into gene:pos:aa blocks.
split_concat_haplotype_blocks <- function(variant) {
  unparsed <- as.character(variant)
  blocks <- character()
  while (nzchar(unparsed)) {
    colons <- gregexpr(":", unparsed, fixed = TRUE)[[1]]
    if (length(colons) < 2 || identical(colons, -1L)) {
      blocks <- c(blocks, unparsed)
      break
    }
    gene_pos <- substring(unparsed, 1L, colons[2] - 1L)
    rest <- substring(unparsed, colons[2] + 1L)
    pos <- 1L
    aa_chars <- character()
    while (pos <= nchar(rest)) {
      ch <- substring(rest, pos, pos)
      if (!grepl("^[A-Za-z*]$", ch)) {
        break
      }
      aa_chars <- c(aa_chars, ch)
      pos <- pos + 1L
      if (pos > nchar(rest) || substring(rest, pos, pos) != "_") {
        break
      }
      tok <- sub("[_:].*$", "", substring(rest, pos + 1L))
      if (nchar(tok) == 1L && grepl("^[A-Za-z*]$", tok)) {
        pos <- pos + 1L
      } else {
        break
      }
    }
    blocks <- c(blocks, paste0(gene_pos, ":", paste(aa_chars, collapse = "_")))
    unparsed <- sub("^_", "", substring(rest, pos))
  }
  blocks
}

# Each block is list(gene_id, aa) with amino acids concatenated (NRN, not N_R_N).
parse_haplotype_blocks <- function(variant) {
  variant <- as.character(variant)
  raw_blocks <- if (grepl(";", variant, fixed = TRUE)) {
    strsplit(variant, ";", fixed = TRUE)[[1]]
  } else {
    split_concat_haplotype_blocks(variant)
  }
  lapply(raw_blocks, function(block) {
    parts <- strsplit(block, ":", fixed = TRUE)[[1]]
    if (length(parts) < 3) {
      return(list(gene_id = NA_character_, aa = gsub("_", "", sub("^.*:", "", block))))
    }
    list(
      gene_id = paste(parts[seq_len(length(parts) - 2L)], collapse = ":"),
      aa = gsub("_", "", parts[length(parts)])
    )
  })
}

# Legend text: "dhfr: NRN; dhps: A". Falls back to gene_id when gene is missing.
haplotype_label <- function(variant, gene_lookup = tibble(), max_chars = 80) {
  vapply(as.character(variant), function(v) {
    blocks <- parse_haplotype_blocks(v)
    pieces <- character()
    current_gene <- NULL
    current_aa <- ""
    for (b in blocks) {
      if (!identical(b$gene_id, current_gene)) {
        if (!is.null(current_gene)) {
          pieces <- c(pieces, paste0(gene_name_for_id(current_gene, gene_lookup), ": ", current_aa))
        }
        current_gene <- b$gene_id
        current_aa <- b$aa
      } else {
        current_aa <- paste0(current_aa, b$aa)
      }
    }
    if (!is.null(current_gene)) {
      pieces <- c(pieces, paste0(gene_name_for_id(current_gene, gene_lookup), ": ", current_aa))
    }
    out <- paste(pieces, collapse = "; ")
    if (nchar(out) > max_chars) paste0(substr(out, 1L, max_chars), "...") else out
  }, character(1), USE.NAMES = FALSE)
}

POP_PAGE_SIZE <- 10L

population_names <- function(df) {
  if (is.null(df) || nrow(df) == 0 || !"population" %in% names(df)) {
    return(character())
  }
  unique(as.character(df$population))
}

population_pages <- function(populations, page_size = POP_PAGE_SIZE) {
  populations <- unique(as.character(populations))
  populations <- populations[!is.na(populations) & nzchar(populations)]
  if (length(populations) == 0) {
    return(list(character()))
  }
  if (length(populations) <= page_size) {
    return(list(populations))
  }
  unname(split(populations, ceiling(seq_along(populations) / page_size)))
}

filter_populations <- function(df, populations) {
  if (is.null(df) || nrow(df) == 0 || !"population" %in% names(df) || length(populations) == 0) {
    return(df)
  }
  df[as.character(df$population) %in% populations, , drop = FALSE]
}
