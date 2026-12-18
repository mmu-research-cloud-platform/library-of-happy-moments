library(testthat)
source(testthat::test_path("..", "..", "electron", "export-shinyelectron.R"), local = TRUE)

media_check_runner <- function(command, args) {
  tool <- sub("\\.exe$", "", basename(command))
  output <- if (args == "-version") {
    paste(tool, "version test")
  } else {
    " V..... libx264 test\n A..... aac test\n"
  }
  list(status = 0L, stdout = output, stderr = "")
}

test_that("desktop staging includes the app and only the current platform media tools", {
  root <- tempfile("desktop-source-")
  stage <- tempfile("desktop-stage-")
  on.exit(unlink(c(root, stage), recursive = TRUE), add = TRUE)
  dir.create(root)
  source(testthat::test_path("..", "..", "R", "app_helpers.R"), local = TRUE)
  media_dir <- binary_directory(root, Sys.info()[["sysname"]], Sys.info()[["machine"]])
  dir.create(media_dir, recursive = TRUE)
  suffix <- if (.Platform$OS.type == "windows") ".exe" else ""
  for (name in paste0(c("ffmpeg", "ffprobe"), suffix)) {
    writeLines("test", file.path(media_dir, name))
  }
  writeLines("private", file.path(media_dir, "private.txt"))
  dir.create(file.path(root, "R"))
  dir.create(file.path(root, "www"))
  file.copy(testthat::test_path("..", "..", "R", "app_helpers.R"), file.path(root, "R"))
  for (name in c("app.R", "LICENSE", "_shinyelectron.yml", "private.txt")) {
    writeLines(name, file.path(root, name))
  }

  stage_shinyelectron_app(root, stage, run_media = media_check_runner)
  expect_true(file.exists(file.path(stage, "app.R")))
  expect_true(all(file.exists(file.path(stage, "bin", basename(media_dir),
                                        paste0(c("ffmpeg", "ffprobe"), suffix)))))
  expect_false(file.exists(file.path(stage, "private.txt")))
  expect_false(file.exists(file.path(stage, "bin", basename(media_dir), "private.txt")))
  unlink(file.path(media_dir, paste0("ffprobe", suffix)))
  expect_error(stage_shinyelectron_app(root, tempfile()), "FFmpeg and FFprobe")
})

test_that("desktop export rejects unusable tools and missing encoders", {
  media <- c(ffmpeg = "ffmpeg", ffprobe = "ffprobe")
  expect_invisible(check_media_tools(media, media_check_runner))
  broken_probe <- function(command, args) {
    if (command == "ffprobe") return(list(status = 1L, stdout = "", stderr = "broken"))
    media_check_runner(command, args)
  }
  expect_error(check_media_tools(media, broken_probe), "ffprobe failed.*broken")
  missing_encoder <- function(command, args) {
    if (args == "-encoders") return(list(status = 0L, stdout = " V..... libx264 test\n", stderr = ""))
    media_check_runner(command, args)
  }
  expect_error(check_media_tools(media, missing_encoder), "missing the required aac")
  wrong_binary <- function(command, args) {
    list(status = 0L, stdout = "not FFmpeg", stderr = "")
  }
  expect_error(check_media_tools(media, wrong_binary), "Unexpected version output")
})
