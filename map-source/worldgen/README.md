# 大地圖產生器（LimeZu 圖塊）

`scenes/maps/WorldMap.tscn` 和 `assets/maps/world/*` 都是這裡的程式產生的，不要直接手改那些檔案；要改地圖就改這裡再重產。

- `geo.py`：**永安的真實地理**（2026-12-25 起）。水庫岸線、北宜公路、塗潭道路、塗潭巷、直潭巷、步道、茶園、廟與校舍的位置來自 OpenStreetMap（© OpenStreetMap contributors，ODbL）；`dem_yongan.txt` 是高度（Terrain Tiles）。單位是格，1 格約 16.9 公尺，北邊朝上。`warp()` 把聚落附近放大、沒有人住的山林縮短，相對位置不變
- `layout.py`：222×172 格的分區。路先照真實走向，再在聚落旁邊微調讓房子放得下
- `terrain.py`：照高度畫上去的東西——路面、上坡側的石砌駁坎、下坡側的護欄、八卦茶園的同心茶樹、山的明暗
- `signs.py`：地名牌、「永安社區」大石頭、勝安宮牌樓、反光鏡
- `ground.py`：地面（草、泥土、露出來的黃土岸、水）
- `compose.py`：房子、樹、湖底的碧山村、碰撞格；劇情點座標在 `anchor(...)`，地名的位置在 `PLACE_AT`（名字在 `scripts/maps/Places.gd`）
- `export.py`：輸出 `ground.png`、道具圖集 `props.png`、`WorldMap.tscn`、`data/maps/TownMapScene.json`（每格 32px）、`world_anchors.json`
- `paint.py`／`props_art.py`：程式繪製的地面、石碑、草叢等
- `story_props.json`：支線互動點的標題、說明與來源；`info_props.json`：原有地標的說明
- `clean_oldprops.py`：清掉舊手繪地標夾帶的背景（已套用在 `oldprops/`）
- `underwater_art.py`、`npc_art.py`：水底場景與人物的像素化，跑一次就好，和重產地圖無關
- 另外輸出 `data/maps/world_meta.json`：夜燈位置、每格地表（腳步聲、小地圖用）
- 另外輸出 `assets/maps/world/minimap.png`：手冊裡的地圖
- `check_reach.py`：從出生點檢查每個劇情點、每個地名走得到

## 原型地圖的地標
`compose.py` 會把原型地圖的地標照原尺寸放回來（`OLD = WORLDGEN_ASSETS/oldprops/`）：「失落村莊美景」牆、永安國小與大榕樹、千山茶莊、茶農老厝、紅磚廢墟、社區公告牌、「翡翠水庫」牌、水塔小屋、公車站牌、木屋、攤車與水井。
這些圖來自 `assets/maps/layered-v2/world/props/`；牆是從舊底圖裁下來的（`oldprops/lost_village_wall.png`）。原圖現在都收在這裡的 `oldprops/`。

## 重產
需要 Python 3、numpy、scipy、Pillow、contourpy，還有 Noto CJK 字型（畫牌子上的字）。
```bash
cd map-source/worldgen
WORLDGEN_ASSETS=../../assets/tilesets/ WORLDGEN_CUSTOM=../../assets/tilesets/ WORLDGEN_OLD=oldprops/ WORLDGEN_OUT=../../ python3 export.py
cd ../.. && python3 map-source/apply_world_anchors.py
```
（`export.py` 會寫 `map-source/world_anchors.json`，`apply_world_anchors.py` 再把 NPC、生態點搬到新座標。）

素材：LimeZu Modern Exteriors、Modern Farm（limezu.itch.io，授權可用於商業／非商業專案，不可轉售或散布原始素材）。
