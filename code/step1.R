if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
options(timeout = 600)
dir.create("data", showWarnings = FALSE)
dir.create("out", showWarnings = FALSE)

# 一時ファイルを検査してから正式な名前にする
download_data <- function(url, file_name, member = NULL) {
  destination <- file.path("data", file_name)
  is_valid <- function(path) {
    if (!file.exists(path) || file.size(path) < 1000) return(FALSE)
    if (endsWith(file_name, ".pdf")) {
      return(identical(readBin(path, "raw", 5), charToRaw("%PDF-")))
    }
    available <- tryCatch(unzip(path, list = TRUE), error = function(e) NULL)
    member %in% available$Name
  }

  if (!is_valid(destination)) {
    temp_path <- tempfile(tmpdir = "data")
    on.exit(unlink(temp_path))
    status <- tryCatch(download.file(url, temp_path, mode = "wb"), error = function(e) 1)
    if (status != 0 || !is_valid(temp_path) || !file.rename(temp_path, destination)) {
      stop("取得したファイルを確認できません。取得先は ", url)
    }
  }
  if (endsWith(file_name, ".zip")) {
    extraction_failed <- function(condition) {
      file.remove(destination)
      stop("展開できません。取得先は ", url)
    }
    tryCatch(unzip(destination, exdir = "data"),
      warning = extraction_failed, error = extraction_failed)
    # 中身が壊れていても警告が出ないことがあるので、展開後の大きさを書庫の記録と比べる
    contents <- unzip(destination, list = TRUE)
    contents <- contents[!endsWith(contents$Name, "/"), ]
    if (!isTRUE(all(file.size(file.path("data", contents$Name)) == contents$Length))) {
      extraction_failed()
    }
  }
  cat(file_name, file.size(destination), "バイト\n")
}

stats_url <- "https://www.e-stat.go.jp/gis/statmap-search/data?"
download_data(paste0(stats_url, "statsId=T001102&code=5235&downloadType=2"),
  "mesh.zip", "tblT001102Q5235.txt")
download_data(paste0(stats_url, "dlserveyId=A002005212020&code=26&coordSys=1&format=shape&downloadType=5&datum=2011"),
  "boundary.zip", "r2ka26.shp")
download_data(paste0(stats_url, "statsId=T001082&code=26&downloadType=2"),
  "age.zip", "tblT001082C26.txt")
for (pref_code in c(26, 25, 27)) {
  file_name <- paste0("P04-20_", pref_code)
  archive <- paste0(file_name, "_GML.zip")
  download_data(paste0("https://nlftp.mlit.go.jp/ksj/gml/data/P04/P04-20/", archive),
    archive, paste0(file_name, "_GML/", file_name, ".geojson"))
}
download_data("https://www2.city.kyoto.lg.jp/sogo/toukei/Population/Census/Data/2020/e-Stat/09_kyoto_city_population/3_gaiyou.pdf",
  "3_gaiyou.pdf")
download_data("https://www.mhlw.go.jp/toukei/saikin/hw/jinkou/other/hoken24/xlsx/zuhyou.xlsx",
  "zuhyou.xlsx", "xl/workbook.xml")

# 2行目に名前がない列は1行目のコードを使う
read_stats <- function(path, required_codes, required_labels = character()) {
  read_rows <- function(...) {
    readr::read_csv(path, locale = readr::locale(encoding = "CP932"),
      col_types = readr::cols(.default = "c"), name_repair = "minimal", ...)
  }
  header <- read_rows(col_names = FALSE, n_max = 2)
  codes <- unlist(header[1, ], use.names = FALSE)
  labels <- gsub("　", "", unlist(header[2, ], use.names = FALSE))
  blank <- is.na(labels) | labels == ""
  labels[blank] <- codes[blank]
  positions <- c(match(required_codes, codes), match(required_labels, labels))
  required <- c(required_codes, required_labels)
  if (anyNA(positions)) stop("列が見つかりません。", paste(required[is.na(positions)], collapse = "、"))
  rows <- read_rows(skip = 2, col_names = codes, col_select = dplyr::all_of(codes[positions]))
  print(setNames(labels[positions], codes[positions]))
  names(rows) <- names(required)
  rows
}

mesh <- read_stats("data/tblT001102Q5235.txt", c(
  key_code = "KEY_CODE", htksyori = "HTKSYORI", htksaki = "HTKSAKI",
  population = "T001102001", seniors = "T001102019",
  households = "T001102035", solo_households = "T001102049"
))
age <- read_stats("data/tblT001082C26.txt",
  c(hyosyo = "HYOSYO", city_name = "CITYNAME"),
  c(population = "総数、年齢「不詳」含む", seniors = "総数６５歳以上"))
saveRDS(list(mesh = mesh, age = age), "out/step1.rds")
print(paste("メッシュ表の行数", nrow(mesh)))
