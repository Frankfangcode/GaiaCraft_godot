# 大地圖產生器（LimeZu 圖塊）

`scenes/maps/WorldMap.tscn` 和 `assets/maps/world/*` 都是這裡的程式產生的，不要直接手改那些檔案；要改地圖就改這裡再重產。

- `layout.py`：160×120 格的分區（湖、茶山梯田、馬路、小路、沙灘、溪流、棧橋）
- `ground.py`：地面（草、泥土、沙岸、水、深水）用 Godot 3x3 minimal 自動圖塊烘焙
- `compose.py`：梯田石牆、茶樹、馬路、棧橋、溪橋、房子、樹、湖底的水底寮、碰撞格；劇情點座標在 `anchor(...)`
- `export.py`：輸出 `ground.png`、道具圖集 `props.png`、`WorldMap.tscn`、`data/maps/TownMapScene.json`（每格 32px）、`world_anchors.json`
- `paint.py`／`tea.py`／`props_art.py`：程式繪製的地面、茶叢、石碑、草叢等
- `story_props.json`：支線互動點的標題、說明與來源；`info_props.json`：原有地標的說明
- `clean_oldprops.py`：清掉舊手繪地標夾帶的背景（已套用在 `oldprops/`）
- `underwater_art.py`、`npc_art.py`：水底場景與人物的像素化，跑一次就好，和重產地圖無關
- 另外輸出 `data/maps/world_meta.json`：夜燈位置、每格地表（腳步聲、小地圖用）
- `check_reach.py`：從出生點檢查每個劇情點走得到

## 原型地圖的地標
`compose.py` 會把原型地圖的地標照原尺寸放回來（`OLD = WORLDGEN_ASSETS/oldprops/`）：「失落村莊美景」牆、永安國小與大榕樹、千山茶莊、茶農老厝、紅磚廢墟、社區公告牌、「翡翠水庫」牌、水塔小屋、公車站牌、木屋、攤車與水井。
這些圖來自 `assets/maps/layered-v2/world/props/`；牆是從舊底圖裁下來的（`oldprops/lost_village_wall.png`）。原圖現在都收在這裡的 `oldprops/`。

## 重產
需要 Python 3、numpy、scipy、Pillow。
```bash
cd map-source/worldgen
WORLDGEN_ASSETS=../../assets/tilesets/ WORLDGEN_CUSTOM=../../assets/tilesets/ WORLDGEN_OLD=oldprops/ WORLDGEN_OUT=../../ python3 export.py
cd ../.. && python3 map-source/apply_world_anchors.py
```
（`export.py` 會寫 `map-source/world_anchors.json`，`apply_world_anchors.py` 再把 NPC、生態點搬到新座標。）

素材：LimeZu Modern Exteriors、Modern Farm（limezu.itch.io，授權可用於商業／非商業專案，不可轉售或散布原始素材）。
