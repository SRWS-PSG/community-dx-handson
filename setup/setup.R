if (getRversion() < "4.2") {
  stop("R 4.2 or later is required. Please update R.", call. = FALSE)
}
if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
if (!file.exists("setup/packages.csv")) {
  stop("リポジトリのフォルダを開いてから実行してください。", call. = FALSE)
}

japanese_font <- function() {
  candidates <- switch(Sys.info()[["sysname"]],
    Windows = c("Meiryo", "Yu Gothic", "MS Gothic"),
    Darwin = c("Hiragino Sans", "Hiragino Kaku Gothic ProN"),
    c("Noto Sans CJK JP", "IPAexGothic")
  )
  available <- systemfonts::system_fonts()$family
  c(candidates[candidates %in% available], "")[1]
}

install_dir <- function() {
  candidates <- .libPaths()
  writable <- candidates[file.access(candidates, 2) == 0]
  if (length(writable)) return(writable[1])

  user_lib <- strsplit(Sys.getenv("R_LIBS_USER"), .Platform$path.sep, fixed = TRUE)[[1]][1]
  dir.create(user_lib, recursive = TRUE, showWarnings = FALSE)
  .libPaths(c(user_lib, candidates))
  path.expand(user_lib)
}

test_plot <- function(font) {
  points <- sf::st_as_sf(data.frame(x = 135.768, y = 35.0116), coords = c("x", "y"), crs = 4326)
  plot <- ggplot2::ggplot(points) +
    ggplot2::geom_sf(size = 4) +
    ggplot2::geom_sf_text(label = "京都市役所付近", family = font, vjust = -1) +
    ggplot2::labs(title = "京都市の地図") +
    ggplot2::theme_void(base_family = font)
  image_path <- "out/setup_check.png"
  if (file.exists(image_path) && !file.remove(image_path)) return(FALSE)
  ragg::agg_png(image_path, width = 640, height = 480)
  tryCatch(print(plot), finally = grDevices::dev.off())
  file.exists(image_path) && file.size(image_path) > 0
}

setup <- function(args) {
  old_options <- options(timeout = max(600, getOption("timeout")))
  on.exit(options(old_options))
  dir.create("out", showWarnings = FALSE)
  available <- read.csv("setup/packages.csv", fileEncoding = "UTF-8")
  packages <- available$package[available$need == "必須" | "--all" %in% args]
  minimum <- setNames(available$min_version, available$package)
  installed_version <- function(pkg) {
    tryCatch(packageVersion(pkg, lib.loc = .libPaths()), error = function(e) NULL)
  }
  needs_install <- function(pkg) {
    version <- installed_version(pkg)
    is.null(version) || version < minimum[[pkg]]
  }
  binary <- Sys.info()[["sysname"]] %in% c("Windows", "Darwin")
  if (!"--check" %in% args) {
    pending <- Filter(needs_install, packages)
    for (i in seq_along(pending)) {
      pkg <- pending[i]
      if (!needs_install(pkg)) next
      cat(sprintf("[%d/%d] %s を入れています\n", i, length(pending), pkg))
      tryCatch({
        lib_path <- install_dir()
        repo <- "https://cloud.r-project.org"
        if (binary) {
          install.packages(pkg, lib = lib_path, repos = repo, type = "binary")
        } else {
          install.packages(pkg, lib = lib_path, repos = repo)
        }
      }, error = function(e) cat(pkg, "の導入に失敗しました。\n"))
    }
  }

  results <- character()
  failed <- character()
  record <- function(line) {
    results <<- c(results, line)
    cat(line, "\n", sep = "")
  }
  check <- function(item, ok, detail = "") {
    if (!ok) failed <<- c(failed, item)
    record(paste0(item, " ", if (ok) "OK" else "NG", detail))
  }
  record(paste("R", getRversion(), "OS", Sys.info()[["sysname"]]))
  loaded <- character()
  for (pkg in available$package) {
    version <- installed_version(pkg)
    if (pkg %in% packages && !is.null(version) && version < minimum[[pkg]]) {
      check(pkg, FALSE, sprintf("（版 %s は古い。%s 以上が必要）", version, minimum[[pkg]]))
    } else if (requireNamespace(pkg, quietly = TRUE)) {
      loaded <- c(loaded, pkg)
      check(pkg, TRUE, paste0("（版 ", version, "）"))
    } else if (!pkg %in% packages) {
      record(paste(pkg, "任意（未導入）"))
    } else {
      type_arg <- if (binary) ', type = "binary"' else ""
      check(pkg, FALSE, sprintf('（読み込めません。R を開き直して install.packages("%s"%s) を実行）', pkg, type_arg))
    }
  }

  run_check <- function(item, required, expr) {
    missing <- setdiff(required, loaded)
    if (length(missing)) {
      check(item, FALSE, paste0("（", paste(missing, collapse = "、"), "が入っていないため試せません）"))
    } else {
      tryCatch(expr, error = function(e) check(item, FALSE, "（実行できませんでした）"))
    }
  }
  run_check("距離の計算", "sf", {
    points <- data.frame(longitude = 135.768, latitude = c(35.0116, 35.0216))
    points <- sf::st_as_sf(points, coords = c("longitude", "latitude"), crs = 4326) |> sf::st_transform(6674)
    distance <- as.numeric(sf::st_distance(points[1, ], points[2, ]))
    check("距離の計算", distance >= 1100 && distance <= 1120, sprintf("（%.1f m）", distance))
  })
  font <- ""
  run_check("日本語フォント", "systemfonts", {
    font <- japanese_font()
    check("日本語フォント", nzchar(font), paste0(" ", font))
  })
  run_check("地図の保存", c("sf", "ggplot2", "systemfonts", "ragg"), {
    check("地図の保存", nzchar(font) && test_plot(font))
  })

  options(timeout = 15)
  for (host in c("www.e-stat.go.jp", "nlftp.mlit.go.jp", "www.mhlw.go.jp", "www2.city.kyoto.lg.jp")) {
    connected <- tryCatch({
      response <- curlGetHeaders(paste0("https://", host), redirect = FALSE)
      attr(response, "status") > 0
    }, error = function(e) FALSE)
    record(paste(host, if (isTRUE(connected)) "接続 OK" else "注意（別の回線で試す）"))
  }

  if (length(failed)) {
    record(paste("準備が未完了", paste(failed, collapse = "、")))
  } else {
    record("準備OK 地図を作る準備ができました。")
  }
  writeLines(enc2utf8(results), "out/setup_result.txt", useBytes = TRUE)
  as.integer(length(failed) > 0)
}

if (sys.nframe() == 0) {
  quit(status = setup(commandArgs(trailingOnly = TRUE)))
} else {
  invisible(setup(character()))
}
