if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
if (!file.exists("out/step4.rds")) stop("先に step4 を実行してください")
suppressPackageStartupMessages({
  library(sf)
  library(dplyr)
  library(ggplot2)
  library(patchwork)
})
sf_use_s2(FALSE)
previous <- readRDS("out/step4.rds")

japanese_font <- function() {
  candidates <- switch(Sys.info()[["sysname"]],
    Windows = c("Meiryo", "Yu Gothic", "MS Gothic"),
    Darwin = c("Hiragino Sans", "Hiragino Kaku Gothic ProN"),
    c("Noto Sans CJK JP", "IPAexGothic")
  )
  available <- systemfonts::system_fonts()$family
  c(candidates[candidates %in% available], "")[1]
}
font <- japanese_font()

# 印刷用の各段を「市区町村」の列から5列ずつ取り出す
path <- "data/zuhyou.xlsx"
sheets <- grep("^統計表", readxl::excel_sheets(path), value = TRUE)
read_sheet <- function(sheet) {
  rows <- readxl::read_excel(path, sheet = sheet, col_names = FALSE,
    col_types = "text", .name_repair = "unique_quiet")
  rows[] <- lapply(rows, function(x) gsub("[[:space:]　]", "", x))
  starts <- which(vapply(rows, function(x) any(x == "市区町村", na.rm = TRUE), logical(1)))
  read_block <- function(i) {
    block <- rows[, i:(i + 4)]
    names(block) <- c("upper", "lower", "birth_rate", "male", "female")
    block
  }
  bind_rows(lapply(starts, read_block))
}
rows <- bind_rows(lapply(sheets, read_sheet))
if (!ncol(rows)) stop("市区町村の見出しが見つかりません。")
smr <- rows |>
  filter(upper == "京都市", lower %in% previous$wards$ward) |>
  transmute(ward = lower, smr_m = as.numeric(male), smr_f = as.numeric(female))
if (anyDuplicated(smr$ward)) stop("京都市の区が重複しています。")
by_ward <- left_join(previous$by_ward, smr, by = "ward")
missing_count <- sum(is.na(by_ward))
print(paste("結合後", nrow(by_ward), "行、欠損", missing_count, "個"))
if (nrow(by_ward) != 11 || n_distinct(by_ward$ward) != 11 || missing_count > 0) {
  stop("11区の値がそろっていません。")
}
readr::write_excel_csv(by_ward, "out/kyoto_byward.csv")

wards <- left_join(previous$wards, by_ward, by = "ward")
positions <- st_point_on_surface(st_geometry(wards)) |> st_coordinates()
ward_labels <- data.frame(positions, ward = wards$ward)
male_map <- ggplot(wards) +
  geom_sf(aes(fill = smr_m), linewidth = 0.3) +
  scale_fill_gradient2(name = "男性のSMR", midpoint = 100,
    low = "steelblue", mid = "white", high = "firebrick") +
  ggrepel::geom_label_repel(data = ward_labels, aes(X, Y, label = ward),
    family = font, size = 3, max.overlaps = Inf, seed = 1) +
  labs(title = "男性の標準化死亡比", subtitle = "全国を100とした値") +
  theme_void(base_family = font) +
  theme(legend.position = "bottom")
map <- previous$map | male_map
ragg::agg_png("out/map_smr.png", width = 16, height = 9, units = "in", res = 180)
tryCatch(print(map), finally = grDevices::dev.off())
