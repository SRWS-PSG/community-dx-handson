if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
if (!file.exists("out/step1.rds")) stop("先に step1 を実行してください")
suppressPackageStartupMessages({
  library(sf)
  library(dplyr)
})
sf_use_s2(FALSE)
previous <- readRDS("out/step1.rds")

# 京都市の小地域を少し広げてつなぎ、元の幅に戻す
wards <- st_read("data/r2ka26.shp", options = "ENCODING=CP932", quiet = TRUE) |>
  mutate(city_ward = gsub("[ 　]", "", CITY_NAME)) |>
  filter(grepl("^京都市.+区$", city_ward)) |>
  mutate(ward = sub("^京都市", "", city_ward)) |>
  st_transform(6674) |>
  st_buffer(0.5) |>
  group_by(ward) |>
  summarise(.groups = "drop") |>
  st_buffer(-0.5)
if (nrow(wards) != 11) stop("京都市の11区を確認できません。")

# 10桁のコードから南西の角を求め、そこから東と北に辺を伸ばす
mesh_polygon <- function(code) {
  s <- as.integer(strsplit(code, "")[[1]])
  h <- s[9] - 1
  q <- s[10] - 1
  latitude <- (10 * s[1] + s[2]) / 1.5 + s[5] * 5 / 60 + s[7] * 30 / 3600
  longitude <- 100 + 10 * s[3] + s[4] + s[6] * 7.5 / 60 + s[8] * 45 / 3600
  latitude <- latitude + ((h %/% 2) * 15 + (q %/% 2) * 7.5) / 3600
  longitude <- longitude + ((h %% 2) * 22.5 + (q %% 2) * 11.25) / 3600
  x <- longitude + c(0, 1, 1, 0, 0) * 11.25 / 3600
  y <- latitude + c(0, 0, 1, 1, 0) * 7.5 / 3600
  st_polygon(list(cbind(x, y)))
}

to_numeric <- function(x) suppressWarnings(as.numeric(x))
rows <- previous$mesh |>
  filter(grepl("^[0-9]{10}$", key_code)) |>
  mutate(across(population:solo_households, to_numeric))
polygons <- st_sfc(lapply(rows$key_code, mesh_polygon), crs = 4326)
grid <- st_sf(rows, geometry = polygons) |> st_transform(6674)
centroids <- st_centroid(st_geometry(grid))
matches <- st_within(centroids, wards)
grid$ward <- wards$ward[vapply(matches, function(i) i[1], integer(1))]
in_city <- !is.na(grid$ward)
grid <- grid[in_city, ]
centroids <- centroids[in_city]

# 秘匿値は合算先のメッシュに含まれるため、空欄があっても合計は欠けない。
totals <- grid |>
  st_drop_geometry() |>
  mutate(has_missing = if_any(population:solo_households, is.na)) |>
  group_by(ward) |>
  summarise(na_meshes = sum(has_missing),
    across(c(population, seniors, solo_households), ~ sum(.x, na.rm = TRUE)))

# 京都市「令和2年国勢調査」3_gaiyou.pdf 10ページ 表9の高齢単身世帯
official_solo <- setNames(
  c(7325, 6583, 9987, 7136, 3254, 9628, 5077, 7077, 12879, 7582, 18692),
  c("北区", "上京区", "左京区", "中京区", "東山区", "山科区", "下京区", "南区", "右京区", "西京区", "伏見区"))
official <- previous$age |>
  filter(hyosyo == "1", grepl("^京都市.+区$", city_name)) |>
  transmute(ward = sub("^京都市", "", city_name), official_population = to_numeric(population),
    official_seniors = to_numeric(seniors), official_solo_households = official_solo[ward])
comparison <- left_join(totals, official, by = "ward")
comparison <- bind_rows(comparison, summarise(comparison, across(where(is.numeric), sum), ward = "市計")) |>
  select(ward, population, official_population, seniors, official_seniors, solo_households, official_solo_households, na_meshes) |>
  mutate(population_ratio = sprintf("%.3f", population / official_population),
    senior_ratio = sprintf("%.3f", seniors / official_seniors), solo_ratio = sprintf("%.3f", solo_households / official_solo_households))
saveRDS(list(wards = wards, grid = grid, centroids = centroids), "out/step2.rds")
display <- as.data.frame(comparison)
names(display) <- c("区", "人口", "原人口", "高齢者", "原高齢者", "単身", "原単身",
  "値が空のメッシュ", "人口比", "高齢者比", "単身比")
print(display)
