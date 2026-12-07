run_media_check <- function(command, args) {
  processx::run(command, args, timeout = 15000, error_on_status = FALSE)
}

check_media_tools <- function(media, run = run_media_check) {
  check <- function(tool, args) {
    result <- tryCatch(
      run(media[[tool]], args),
      error = function(e) {
        stop("Could not run ", tool, ": ", conditionMessage(e), call. = FALSE)
      }
    )
    if (is.na(result$status) || result$status != 0L) {
      stop(tool, " failed ", paste(args, collapse = " "), ": ",
           trimws(result$stderr), call. = FALSE)
    }
    result$stdout
  }

  for (tool in c("ffmpeg", "ffprobe")) {
    output <- check(tool, "-version")
    if (!grepl(paste0("^", tool, " version[[:space:]]"), output)) {
      stop("Unexpected version output from ", tool, ".", call. = FALSE)
    }
  }
  encoders <- check("ffmpeg", "-encoders")
  for (encoder in c("libx264", "aac")) {
    pattern <- paste0("(?m)^[[:space:]]*[A-Z.]{6}[[:space:]]+", encoder, "([[:space:]]|$)")
    if (!grepl(pattern, encoders, perl = TRUE)) {
      stop("FFmpeg is missing the required ", encoder, " encoder.", call. = FALSE)
    }
  }
  invisible(media)
}

stage_shinyelectron_app <- function(root, stage, run_media = run_media_check) {
  source(file.path(root, "R", "app_helpers.R"), local = TRUE)
  media <- locate_media_tools(root)
  check_media_tools(media, run = run_media)
  media_dir <- dirname(media[[1L]])

  if (!dir.create(stage, recursive = TRUE, showWarnings = FALSE)) {
    stop("Could not create staging directory: ", stage, call. = FALSE)
  }
  entries <- file.path(root, c("app.R", "R", "www", "LICENSE", "_shinyelectron.yml"))
  if (!all(file.exists(entries)) ||
      !all(file.copy(entries, stage, recursive = TRUE, copy.mode = TRUE))) {
    stop("Could not copy Shiny app files to the staging directory.", call. = FALSE)
  }
  bin <- file.path(stage, "bin", basename(media_dir))
  license <- file.path(media_dir, "LICENSE.txt")
  media_files <- c(unname(media), if (file.exists(license)) license)
  if (!dir.create(bin, recursive = TRUE) ||
      !all(file.copy(media_files, bin, copy.mode = TRUE))) {
    stop("Could not copy the platform media tools to the staging directory.", call. = FALSE)
  }
  invisible(stage)
}

export_shinyelectron_app <- function(root = ".", dest = file.path("build", "shinyelectron")) {
  root <- normalizePath(root, mustWork = TRUE)
  if (!requireNamespace("shinyelectron", quietly = TRUE)) {
    stop("Install the shinyelectron R package before exporting.", call. = FALSE)
  }
  if (!requireNamespace("renv", quietly = TRUE)) {
    stop("Install the renv R package before exporting.", call. = FALSE)
  }
  stage <- tempfile("happy-moments-app-")
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  stage_shinyelectron_app(root, stage)
  shinyelectron::export(appdir = stage, destdir = dest)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) {
    stop("Usage: Rscript electron/export-shinyelectron.R [destination]", call. = FALSE)
  }
  destination <- if (length(args)) args[[1L]] else file.path("build", "shinyelectron")
  export_shinyelectron_app(dest = destination)
}
