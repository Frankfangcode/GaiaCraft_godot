# 永安探險記 · Claude 開發契約

本專案是 **Godot 4.6（GL Compatibility）** 的 2D 俯視角 RPG，主要發佈為網頁版（Web export）。
修 bug、改場景、寫 GDScript 前，先把它當成 Godot 專案來思考（節點、場景、autoload、匯出限制）。

## 目前目標
2026 三好 AI 創新應用競賽（大專組 B 類）參賽版，分支 `sanhao-2026`，11/30 前繳交。
故事與系統設計見 `docs/三好2026_故事設計.md`。核心新增：
1. AI 阿公記憶燈對話（`scripts/ai/GrandpaChat.gd`）
2. 巡守相機：真實照片 → AI 圖鑑卡（`scripts/ai/PhotoJournal.gd`）
3. 水底寮的約定：AI 依旅程寫阿公的信（`scripts/ai/EndingLetter.gd`）
AI 呼叫一律經過 `worker/`（Cloudflare Worker）；**API key 永遠不進遊戲程式碼或 Git**。

## 工作方式
- 分階段做，每階段都要能跑測試、能試玩，再往下做。
- 一般對話用 `DialogueManager.say/choose`（可 await）；任務狀態在 `QuestManager`；旅程（記憶燈、相片、問題簿、約定）在 `Journey`。
- 跟 AI 相關的每個功能都要有「連不上時」的備援，不能讓評審卡住。
- 匿名規定：遊戲畫面、文字、影片不得出現參賽者姓名、學校、團隊名稱或 Logo。
- 田野資料只用 `docs/永安的記憶_給叔叔.pdf` 與既有 GDD／EcoData；不可捏造地方史，不確定就說不確定。

## 主地圖（2026-11 起）
- `TownMapScene` 的地圖是 `scenes/maps/WorldMap.tscn`（LimeZu 圖塊，228×172 格，每格 32px＝玩家一步）；水庫岸線、道路、步道、茶園、地標照真實地理（`map-source/worldgen/geo.py`，資料來自 OpenStreetMap）。
- 這張圖和 `assets/maps/world/*`、`data/maps/TownMapScene.json` 都由 `map-source/worldgen/` 產生，**不要手改產物**；改 `layout.py`／`compose.py` 再重產，接著跑 `python3 map-source/apply_world_anchors.py` 搬劇情點。
- 舊的手繪地圖在 `scenes/main/TownMapScene_painted.tscn`（不匯出）。

## 測試
`godot --headless --path . --script res://scripts/tests/<name>_test.gd`（每支印出 `結果：全部通過` 或 FAIL）。
Worker：`cd worker && node --test`。
