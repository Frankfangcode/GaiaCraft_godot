# iPhone 網頁版啟動記憶體修復

2026-09-12：使用者回報 iPhone 在最初載入時當掉。沒有取得該手機的系統終止紀錄，因此尚不能宣稱已在實機確認根因或完全排除其他相容性問題。

## 發現與修正

- `assets/audio/bgm_relax.mp3` 長 600 秒、48 kHz、雙聲道。`MusicManager` 在 autoload 啟動時立即播放，而 Godot Web 預設使用 Sample 播放。
- 在舊版 Web 匯出中攔截 `BaseAudioContext.createBuffer`，觀察到兩次 `2 × 28,800,000 × 4` bytes 的配置，合計 **460,800,000 bytes（約 439 MiB）**。這僅計算這兩份音訊緩衝區，不包含暫存複製、引擎、PCK 與貼圖，也不是整個瀏覽器記憶體的量測。
- 將背景音樂播放器明確設為 `AudioServer.PLAYBACK_TYPE_STREAM`，逐段混音，保留原曲、循環與音量淡入淡出。短音效維持原本的播放方式。
- 匯出排除 `trailer/*` 與已不再使用的 `assets/video/*`，保留原始素材。PCK 從 **115,230,504 bytes** 降到 **64,104,904 bytes**，減少 **44.4%**。

## 驗證

- `scripts/tests/web_startup.mjs` 使用獨立 Chrome 設定檔、390 × 844 觸控視窗、DPR 3；在引擎載入前觀察音訊配置，載入標題並以觸控進入地圖，輸出畫面與主控台紀錄。這是桌面 Chromium 模擬，不是 iPhone/Safari 實機測試。
- 修正版標題與地圖正常顯示，未配置整首音樂的 Web Audio Sample 緩衝區，未發現 JavaScript/Godot 執行錯誤或 WebGL context loss。標題載入耗時屬本機測試，不代表行動網路速度。
- `scripts/tests/dive_transition_test.gd`：一般／跳過轉場、輸入鎖定、相機恢復、落點、音樂音量恢復全部通過。
- PCK 目錄檢查確認宣傳片及舊影片已排除，現用地圖與音訊資源仍存在。

重測方式：匯出 Web 並以本機 HTTP 伺服器提供檔案，再執行：

```sh
node scripts/tests/web_startup.mjs http://127.0.0.1:8766/index.html build/mobile-fixed
```

Godot 官方說明：[Web 音訊預設 Sample 與切換 Stream](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_web.html#audio-playback)。緩衝區複製實作：[Godot Web Audio](https://github.com/godotengine/godot/blob/4.6-stable/platform/web/js/libs/library_godot_audio.js)。
