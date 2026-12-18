# Figure helpers for the pipeline HTML report.
# Themes, scales, population tabs, and Plotly layout fixes.
# print_plot() renders Plotly or a PNG. Coverage-by-population uses native plot_ly when interactive.
# Sourced after report_data.R.

AA_COLOURS <- c(
  A = "#1b9e77", C = "#d95f02", D = "#7570b3", E = "#e7298a",
  F = "#66a61e", G = "#e6ab02", H = "#a6761d",   I = "#2c7bb6",
  K = "#d7191c", L = "#abd9e9", M = "#fdae61", N = "#41ab5d",
  P = "#762a83", Q = "#1a9641", R = "#d73027", S = "#4575b4",
  T = "#313695", V = "#a6d96a", W = "#8c510a", Y = "#c51b7d",
  X = "#636363", `*` = "#252525", other = "#969696"
)

# Give a Plotly widget an explicit pixel size. Otherwise knitr sizes every
# widget in the chunk from that chunk's fig.width / fig.height.
size_widget <- function(widget, width_in, height_in) {
  if (!inherits(widget, "htmlwidget")) {
    return(widget)
  }
  px_w <- as.integer(round(as.numeric(width_in) * 96))
  px_h <- as.integer(round(as.numeric(height_in) * 96))
  lay <- widget$x$layout
  if (!is.null(lay$width)) {
    px_w <- as.integer(round(lay$width))
  }
  if (!is.null(lay$height)) {
    px_h <- as.integer(round(lay$height))
  }
  widget$width <- px_w
  widget$height <- px_h
  if (is.null(widget$x$layout)) {
    widget$x$layout <- list()
  }
  widget$x$layout$width <- px_w
  widget$x$layout$height <- px_h
  widget
}

# One figure when there are 10 or fewer populations. A figure that draws one
# panel per population is split into numbered tabs of 10 above that.
# Returns a widget, image, or htmltools tag list for the chunk to print.
render_population_tabs <- function(populations, id, make_plot, interactive = TRUE, file = NULL, width = 9, height = 5, ...) {
  pages <- population_pages(populations)
  dots <- list(...)
  page_number <- function(spec, pops) {
    value <- if (is.function(spec)) spec(pops) else spec
    as.numeric(value)[1]
  }
  page_file_for <- function(i) {
    if (is.null(file) || length(pages) == 1) {
      return(file)
    }
    sub("\\.png$", sprintf("_%02d.png", i), file)
  }
  draw_page <- function(i, pops) {
    page_width <- page_number(width, pops)
    page_height <- page_number(height, pops)
    page_file <- page_file_for(i)
    args <- c(
      list(
        make_plot(pops),
        interactive = interactive,
        file = page_file,
        width = page_width,
        height = page_height
      ),
      dots
    )
    drawn <- do.call(print_plot, args)
    if (inherits(drawn, "htmlwidget")) {
      return(size_widget(drawn, page_width, page_height))
    }
    if (length(pages) > 1 && !is.null(page_file) && file.exists(page_file)) {
      return(htmltools::tags$img(
        src = knitr::image_uri(page_file),
        alt = "",
        style = sprintf("max-width:100%%;width:%sin;", page_width)
      ))
    }
    drawn
  }

  if (length(pages) == 1) {
    return(draw_page(1L, pages[[1]]))
  }

  htmltools::tags$div(
    class = "report-tabs",
    htmltools::tags$ul(
      class = "nav nav-tabs",
      lapply(seq_along(pages), function(i) {
        htmltools::tags$li(
          class = if (i == 1L) "active" else NULL,
          htmltools::tags$a(
            href = sprintf("#%s-%d", id, i),
            `data-toggle` = "tab",
            as.character(i)
          )
        )
      })
    ),
    htmltools::tags$div(
      class = "tab-content",
      lapply(seq_along(pages), function(i) {
        htmltools::tags$div(
          id = sprintf("%s-%d", id, i),
          class = if (i == 1L) "tab-pane fade in active" else "tab-pane fade",
          draw_page(i, pages[[i]])
        )
      })
    )
  )
}

empty_plot <- function(message) {
  ggplot() +
    annotate("text", x = 0, y = 0, label = message, size = 4) +
    theme_void()
}

theme_report <- function(rotate_x = TRUE) {
  theme_bw(base_size = 12) +
    theme(
      axis.text.x = element_text(
        angle = if (isTRUE(rotate_x)) 45 else 0,
        hjust = if (isTRUE(rotate_x)) 1 else 0.5,
        vjust = 1
      ),
      axis.title.x = element_text(margin = margin(t = 6)),
      axis.title.y = element_text(margin = margin(r = 10)),
      legend.position = "bottom",
      strip.background = element_rect(fill = "grey95"),
      plot.margin = margin(8, 12, 12, 8)
    )
}

freq_y_scale <- function(stacked = FALSE) {
  scale_y_continuous(
    breaks = seq(0, 1, 0.25),
    labels = function(x) format(x, nsmall = 2, trim = TRUE),
    limits = c(0, 1),
    # A locus can sum to 1 plus a floating-point epsilon. Default censoring
    # then drops the stacked segment that crosses 1, so squish it to the limit.
    oob = scales::oob_squish,
    expand = if (isTRUE(stacked)) c(0, 0) else c(0, 0.02)
  )
}

aa_fill_scale <- function(aas) {
  aas <- unique(as.character(aas))
  values <- AA_COLOURS[aas]
  missing <- is.na(values)
  if (any(missing)) {
    extra <- grDevices::hcl(
      h = seq(15, 375, length.out = sum(missing) + 1L)[seq_len(sum(missing))],
      c = 80,
      l = 55
    )
    names(extra) <- aas[missing]
    values[missing] <- extra
  }
  names(values) <- aas
  scale_fill_manual(values = values, drop = FALSE)
}

shared_x_across_groups <- function(df, group_col, x_col) {
  if (nrow(df) == 0 || !all(c(group_col, x_col) %in% names(df))) {
    return(TRUE)
  }
  sets <- split(as.character(df[[x_col]]), df[[group_col]])
  sets <- lapply(sets, function(x) sort(unique(x)))
  length(unique(sets)) <= 1
}

# A bottom legend at a fixed paper offset sits on diagonal category labels
# when the figure is short. Drop it below those labels and grow the margin
# so the legend is still on the page.
drop_legend_below_ticks <- function(gp, lay, fig_width, fig_height) {
  leg <- lay$legend
  if (is.null(leg) || is.null(gp$x$data)) {
    return(lay)
  }
  y <- suppressWarnings(as.numeric(leg$y)[1])
  if (length(y) != 1 || is.na(y) || y > 0) {
    return(lay)
  }
  plot_h <- as.numeric(fig_height) * 96
  plot_w <- as.numeric(fig_width) * 96
  if (!is.finite(plot_h) || plot_h < 50 || !is.finite(plot_w) || plot_w < 50) {
    return(lay)
  }
  labels <- character()
  legend_names <- character()
  for (nm in names(lay)) {
    if (!grepl("^xaxis", nm) || !is.list(lay[[nm]])) {
      next
    }
    labels <- c(labels, as.character(lay[[nm]]$ticktext), as.character(lay[[nm]]$categoryarray))
  }
  for (tr in gp$x$data) {
    if (is.character(tr$x) || is.factor(tr$x)) {
      labels <- c(labels, as.character(tr$x))
    }
    if (!is.null(tr$name)) {
      legend_names <- c(legend_names, as.character(tr$name))
    }
  }
  labels <- unique(labels[!is.na(labels) & nzchar(labels)])
  if (length(labels) == 0) {
    return(lay)
  }
  label_px <- max(nchar(labels)) * 12 * 0.48 + 36
  if ((-y * plot_h) >= label_px + 8) {
    return(lay)
  }
  legend_names <- unique(legend_names[!is.na(legend_names) & nzchar(legend_names)])
  item_px <- if (length(legend_names)) 36 + max(nchar(legend_names)) * 6.5 else 80
  legend_rows <- max(1L, ceiling(length(legend_names) * item_px / plot_w))
  legend_px <- legend_rows * 22 + 26
  leg$y <- -(label_px + 10) / plot_h
  leg$yanchor <- "top"
  lay$legend <- leg
  lay$margin$b <- max(as.numeric(lay$margin$b), label_px + legend_px + 16, na.rm = TRUE)
  lay
}

# ggplotly's facet subplot gives the first and last rows a taller domain than
# the middle rows, and parks a large gap between them. A single column of
# facets (by-population and by-locus bar charts) is rewritten onto equal
# pixel heights with one strip band between panels. Grids such as the sanity
# check have more than one x axis and are left alone.
equalize_vertical_facets <- function(lay, fig_height) {
  axis_names <- function(prefix) {
    nms <- names(lay)
    nms[grepl(paste0("^", prefix, "[0-9]*$"), nms)]
  }
  y_names <- axis_names("yaxis")
  x_names <- axis_names("xaxis")
  if (length(y_names) < 2 || length(x_names) != 1) {
    return(lay)
  }
  boxes <- lapply(y_names, function(nm) {
    d <- lay[[nm]]$domain
    if (length(d) != 2 || any(!is.finite(as.numeric(d)))) {
      return(NULL)
    }
    list(name = nm, y0 = as.numeric(d)[1], y1 = as.numeric(d)[2])
  })
  if (any(vapply(boxes, is.null, logical(1)))) {
    return(lay)
  }
  boxes <- boxes[order(vapply(boxes, function(b) b$y1, numeric(1)), decreasing = TRUE)]
  for (i in seq_len(length(boxes) - 1L)) {
    if (boxes[[i]]$y0 < boxes[[i + 1L]]$y1 - 1e-6) {
      return(lay)
    }
  }
  n <- length(boxes)
  margin_t <- suppressWarnings(as.numeric(lay$margin$t)[1])
  margin_b <- suppressWarnings(as.numeric(lay$margin$b)[1])
  if (!is.finite(margin_t)) {
    margin_t <- 70
  }
  if (!is.finite(margin_b)) {
    margin_b <- 90
  }
  fig_h <- as.numeric(fig_height) * 96
  inner_h <- fig_h - margin_t - margin_b
  strip_px <- 36
  if (!is.finite(inner_h) || inner_h < n * (strip_px + 48)) {
    return(lay)
  }
  panel_px <- (inner_h - n * strip_px) / n
  updated <- lapply(seq_len(n), function(i) {
    top_px <- (i - 1) * (strip_px + panel_px) + strip_px
    y1 <- 1 - top_px / inner_h
    y0 <- y1 - panel_px / inner_h
    list(y0 = y0, y1 = y1)
  })
  tol <- 1e-4
  match_top <- function(y) {
    y <- suppressWarnings(as.numeric(y)[1])
    if (length(y) != 1 || !is.finite(y)) {
      return(NA_integer_)
    }
    tops <- vapply(boxes, function(b) b$y1, numeric(1))
    delta <- abs(tops - y)
    if (min(delta) <= tol) which.min(delta) else NA_integer_
  }
  for (i in seq_len(n)) {
    nm <- boxes[[i]]$name
    lay[[nm]]$domain <- c(updated[[i]]$y0, updated[[i]]$y1)
    lay[[nm]]$automargin <- FALSE
  }
  lay[[x_names]]$automargin <- FALSE
  if (length(lay$annotations)) {
    for (i in seq_along(lay$annotations)) {
      ann <- lay$annotations[[i]]
      if (!identical(ann$yref, "paper") || !identical(ann$yanchor, "bottom")) {
        next
      }
      hit <- match_top(ann$y)
      if (!is.na(hit)) {
        lay$annotations[[i]]$y <- updated[[hit]]$y1
      }
    }
  }
  if (length(lay$shapes)) {
    for (i in seq_along(lay$shapes)) {
      shape <- lay$shapes[[i]]
      if (!identical(shape$yref, "paper")) {
        next
      }
      if (identical(shape$ysizemode, "pixel")) {
        hit <- match_top(shape$yanchor)
        if (!is.na(hit)) {
          lay$shapes[[i]]$yanchor <- updated[[hit]]$y1
        }
      } else {
        y0 <- suppressWarnings(as.numeric(shape$y0)[1])
        y1 <- suppressWarnings(as.numeric(shape$y1)[1])
        for (j in seq_len(n)) {
          if (abs(boxes[[j]]$y0 - y0) <= tol && abs(boxes[[j]]$y1 - y1) <= tol) {
            lay$shapes[[i]]$y0 <- updated[[j]]$y0
            lay$shapes[[i]]$y1 <- updated[[j]]$y1
            break
          }
        }
      }
    }
  }
  lay
}

style_plotly_axes <- function(gp, equal_axes = FALSE, rotate_x = TRUE, hovermode = "x", xlab = NULL, ylab = NULL, fig_width = 9, fig_height = 5) {
  lay <- gp$x$layout
  if (is.null(lay)) {
    lay <- list()
  }
  lay$hovermode <- hovermode
  default_margin <- list(b = if (isTRUE(rotate_x)) 90 else 60, t = 70, l = 90, r = 30)
  if (is.null(lay$margin)) {
    lay$margin <- default_margin
  } else {
    for (k in names(default_margin)) {
      if (is.null(lay$margin[[k]])) {
        lay$margin[[k]] <- default_margin[[k]]
      }
    }
  }
  x_standoff <- if (isTRUE(rotate_x)) 24 else 12
  for (nm in names(lay)) {
    if (grepl("^(xaxis|yaxis)", nm) && is.list(lay[[nm]]) && isTRUE(identical(lay[[nm]]$visible, FALSE))) {
      next
    }
    if (grepl("^xaxis", nm)) {
      if (!identical(lay[[nm]]$constrain, "domain")) {
        lay[[nm]]$automargin <- TRUE
      }
      lay[[nm]]$tickangle <- if (isTRUE(rotate_x) && !isTRUE(equal_axes)) -45 else 0
      title <- lay[[nm]]$title
      if (is.null(title)) {
        title <- list()
      } else if (is.character(title)) {
        title <- list(text = title)
      }
      if (identical(nm, "xaxis")) {
        if ((is.null(title$text) || !nzchar(title$text)) && !is.null(xlab) && nzchar(xlab)) {
          title$text <- xlab
        }
      } else if (!is.null(xlab) && identical(title$text, xlab)) {
        title$text <- ""
      }
      title$standoff <- x_standoff
      lay[[nm]]$title <- title
      if (isTRUE(equal_axes)) {
        lay[[nm]]$range <- c(-0.02, 1.02)
        lay[[nm]]$constrain <- "domain"
        lay[[nm]]$zeroline <- FALSE
      }
    }
    if (grepl("^yaxis", nm)) {
      if (!identical(lay[[nm]]$constrain, "domain")) {
        lay[[nm]]$automargin <- TRUE
      }
      title <- lay[[nm]]$title
      if (is.null(title)) {
        title <- list()
      } else if (is.character(title)) {
        title <- list(text = title)
      }
      if (identical(nm, "yaxis")) {
        if ((is.null(title$text) || !nzchar(title$text)) && !is.null(ylab) && nzchar(ylab)) {
          title$text <- ylab
        }
      } else if (!is.null(ylab) && identical(title$text, ylab)) {
        title$text <- ""
      }
      title$standoff <- 12
      lay[[nm]]$title <- title
      if (isTRUE(equal_axes)) {
        x_id <- sub("^yaxis", "x", nm)
        lay[[nm]]$range <- c(-0.02, 1.02)
        lay[[nm]]$constrain <- "domain"
        lay[[nm]]$scaleanchor <- x_id
        lay[[nm]]$scaleratio <- 1
        lay[[nm]]$zeroline <- FALSE
      }
    }
  }
  # ggplotly also stores the axis title as an annotation. Drop that copy so
  # the title stays on the axis. Do not move other annotations: on a tall
  # faceted figure the last panel's title sits near y = 0 and a paper-fraction
  # shift drops it far below the panel.
  plain_ann <- function(txt) {
    txt <- gsub("<[^>]+>", "", as.character(txt)[1])
    trimws(txt)
  }
  if (length(lay$annotations)) {
    for (i in seq_along(lay$annotations)) {
      txt <- plain_ann(lay$annotations[[i]]$text)
      if (nzchar(txt) && (identical(txt, xlab) || identical(txt, ylab))) {
        lay$annotations[[i]]$text <- ""
      }
    }
  }
  if (isTRUE(rotate_x)) {
    lay <- drop_legend_below_ticks(gp, lay, fig_width, fig_height)
  }
  lay <- equalize_vertical_facets(lay, fig_height)
  gp$x$layout <- lay
  gp
}

print_plot <- function(p, interactive = TRUE, file = NULL, width = 9, height = 5, equal_axes = FALSE, rotate_x = TRUE, hovermode = "x") {
  if (is.null(p)) {
    return(invisible(NULL))
  }
  if (isTRUE(interactive)) {
    xlab <- ylab <- NULL
    if (inherits(p, "ggplot")) {
      xlab <- p$labels$x
      ylab <- p$labels$y
    }
    if (inherits(p, "plotly")) {
      gp <- p
    } else {
      gp <- plotly::plotly_build(plotly::ggplotly(p, tooltip = "text"))
    }
    return(style_plotly_axes(
      gp,
      equal_axes = equal_axes,
      rotate_x = rotate_x,
      hovermode = hovermode,
      xlab = xlab,
      ylab = ylab,
      fig_width = width,
      fig_height = height
    ))
  }
  if (!is.null(file)) {
    dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
    ggsave(file, p, width = width, height = height, dpi = 120, bg = "white")
    knitr::include_graphics(normalizePath(file, mustWork = TRUE), rel_path = FALSE)
  } else {
    p
  }
}
