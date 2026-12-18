if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
if (!file.exists("out/step2.rds")) stop("先に step2 を実行してください")
suppressPackageStartupMessages({
  library(sf)
  library(dplyr)
  library(ggplot2)
})
sf_use_s2(FALSE)
previous <- readRDS("out/step2.rds")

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

# 近隣府県の施設も次の距離計算に残す
read_facilities <- function(pref_code) {
  file_name <- paste0("P04-20_", pref_code)
  path <- file.path("data", paste0(file_name, "_GML"), paste0(file_name, ".geojson"))
  st_read(path, quiet = TRUE) |>
    filter(P04_001 %in% c(1, 2)) |>
    st_geometry() |>
    st_transform(6674)
}
facilities <- do.call(c, lapply(c(26, 25, 27), read_facilities))
wards <- previous$wards
city_facilities <- st_sf(geometry = facilities[lengths(st_within(facilities, wards)) > 0])
grid <- previous$grid
# 高齢単身世帯数は合算先に含まれるため、一般世帯数も同じ組で足し、割合を共有する。
# 市内に合算先がない場合や分母が 0 の場合は、割合を求められないので灰色にする。
hidden <- grid$htksyori %in% "2"
targets <- which(grid$htksyori %in% "1")
group_row <- seq_len(nrow(grid))
group_row[hidden] <- targets[match(grid$htksaki[hidden], grid$key_code[targets])]
total_households <- ave(grid$households, group_row, FUN = sum)
grid$share <- if_else(total_households > 0,
  grid$solo_households[group_row] / total_households, NA_real_)
positions <- st_point_on_surface(st_geometry(wards)) |> st_coordinates()
ward_labels <- data.frame(positions, ward = wards$ward)

map <- ggplot() +
  geom_sf(data = grid, aes(fill = share), colour = NA) +
  scale_fill_gradient(name = "高齢単身世帯数／一般世帯数",
    low = "#dbe9f6", high = "#08306b", na.value = "grey85",
    limits = c(0, 0.4), oob = scales::squish,
    breaks = c(0, 0.1, 0.2, 0.3, 0.4),
    labels = c("0%", "10%", "20%", "30%", "40%以上")) +
  geom_sf(data = wards, fill = NA, linewidth = 0.3) +
  geom_sf(data = city_facilities, size = 0.7, stroke = 0, colour = "firebrick") +
  ggrepel::geom_label_repel(data = ward_labels, aes(X, Y, label = ward),
    family = font, size = 3, max.overlaps = Inf, seed = 1) +
  labs(title = "高齢単身世帯の割合", subtitle = "赤い点は病院・診療所") +
  theme_void(base_family = font) +
  theme(legend.position = "bottom", legend.key.width = grid::unit(1.6, "cm"))
previous$facilities <- facilities
previous$map <- map
saveRDS(previous, "out/step3.rds")
ragg::agg_png("out/map_mesh.png", width = 8, height = 9, units = "in", res = 180)
tryCatch(print(map), finally = grDevices::dev.off())
print(paste("割合が100%を超えるメッシュ数", sum(grid$share > 1, na.rm = TRUE)))
print(paste("割合の最大", if (all(is.na(grid$share))) NA_real_ else max(grid$share, na.rm = TRUE)))
print(paste("灰色のメッシュ数", sum(is.na(grid$share))))
