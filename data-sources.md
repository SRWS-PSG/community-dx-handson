# データの取得先

すべて公開データで、登録も API キーも要りません。2026年12月18日に取得できることを確かめました。

| データ | 中身 | 取得先 |
| --- | --- | --- |
| 国勢調査2020 250mメッシュ（表 T001102、1次メッシュ 5235） | 人口、世帯数、高齢単身世帯 | <https://www.e-stat.go.jp/gis/statmap-search/data?statsId=T001102&code=5235&downloadType=2> |
| 国勢調査2020 小地域の境界（京都府） | 区の境界を作る | <https://www.e-stat.go.jp/gis/statmap-search/data?dlserveyId=A002005212020&code=26&coordSys=1&format=shape&downloadType=5&datum=2011> |
| 国勢調査2020 小地域集計 年齢別人口（表 T001082、京都府） | 区の人口と65歳以上（照合用） | <https://www.e-stat.go.jp/gis/statmap-search/data?statsId=T001082&code=26&downloadType=2> |
| 京都市 令和2年国勢調査結果の概要（10ページの表9） | 区ごとの高齢単身世帯（照合用） | <https://www2.city.kyoto.lg.jp/sogo/toukei/Population/Census/Data/2020/e-Stat/09_kyoto_city_population/3_gaiyou.pdf> |
| 国土数値情報 医療機関（P04、2020年度）京都府 | 病院・診療所の位置 | <https://nlftp.mlit.go.jp/ksj/gml/data/P04/P04-20/P04-20_26_GML.zip> |
| 同 滋賀県 | 市の境の近くの分 | <https://nlftp.mlit.go.jp/ksj/gml/data/P04/P04-20/P04-20_25_GML.zip> |
| 同 大阪府 | 市の境の近くの分 | <https://nlftp.mlit.go.jp/ksj/gml/data/P04/P04-20/P04-20_27_GML.zip> |
| 人口動態保健所・市区町村別統計（平成30年〜令和4年）図表データ | 区ごとの標準化死亡比（SMR） | <https://www.mhlw.go.jp/toukei/saikin/hw/jinkou/other/hoken24/xlsx/zuhyou.xlsx> |

## 読むときの注意

- e-Stat の表は文字コードが cp932 で、1行目が列コード、2行目が列名です
- 高齢単身世帯の列名は「高齢単身世帯数一般世帯数」です。割合の分母は「一般世帯数」です
- 人数の少ないメッシュは値が伏せられ（HTKSYORI が 2）、近くのメッシュに合算されています（HTKSYORI が 1）。ただし一般世帯数は伏せられず、合算もされません。そのまま割ると、割合が100%を超えるメッシュが京都市で18個できます。割合を出すときは、伏せられたメッシュの一般世帯数を合算先（HTKSAKI）に足してから割ります
- SMR の表には市区町村のコードがありません。「北区」は京都市のほかにもあるので、市の名前と組で探します
- 表9は PDF です。文字の並びが崩れて読み取られることがあるので、区ごとの値の合計が市の合計 95,220 になるかを確かめます

図表に使うときは、出典として統計の名前と年、取得元を書きます。
