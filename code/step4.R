if (!isTRUE(l10n_info()[["UTF-8"]])) suppressWarnings(Sys.setlocale("LC_CTYPE", if (.Platform$OS.type == "windows") ".UTF-8" else "en_US.UTF-8"))
if (!file.exists("out/step3.rds")) stop("先に step3 を実行してください")
suppressPackageStartupMessages({
  library(sf)
  library(dplyr)
})
sf_use_s2(FALSE)
previous <- readRDS("out/step3.rds")

# 3府県の病院・診療所から、各代表点に最も近い施設を選ぶ
nearest <- st_nearest_feature(previous$centroids, previous$facilities)
distance <- st_distance(previous$centroids, previous$facilities[nearest], by_element = TRUE)
rows <- previous$grid |>
  st_drop_geometry() |>
  mutate(distance_m = as.numeric(distance))

by_ward <- rows |>
  group_by(ward) |>
  summarise(hh65solo = sum(solo_households, na.rm = TRUE),
    over1km = sum(solo_households[distance_m > 1000], na.rm = TRUE)) |>
  mutate(share_over1km = over1km / hh65solo)
city_total <- sum(rows$solo_households, na.rm = TRUE)
city_over_limit <- sum(rows$solo_households[rows$distance_m > 1000], na.rm = TRUE)
matches <- sum(by_ward$hh65solo) == city_total && sum(by_ward$over1km) == city_over_limit

saveRDS(list(by_ward = by_ward, wards = previous$wards, map = previous$map), "out/step4.rds")
display <- as.data.frame(by_ward)
display$share_over1km <- scales::percent(display$share_over1km, accuracy = 0.01)
names(display) <- c("区", "高齢単身世帯", "一キロ超", "割合")
print(display)
print(paste("市の高齢単身世帯", city_total, "うち1km超", city_over_limit,
  if (matches) "区の合計と一致" else "区の合計と不一致"))
