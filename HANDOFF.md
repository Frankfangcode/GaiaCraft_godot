# 交接紀錄

## 本輪狀態（2026-12-27 · 試玩檢核與修正）

- 測試 agent 實際走完主線兩次（全對、全錯）、掃了 17 個畫面 × 5 種尺寸。結論：主線不會卡死，但**全部答錯也拿到同一個結局**，60 個互動點有 41 個按一下就結束。核心玩法提案寫在 Claude 文件《水底寮的約定》遊戲檢核報告與核心玩法提案，還沒開始做。
- 已修（`playtest_fixes_test.gd`、`speaker_tag_test.gd` 防止再壞）：名牌被前一個短名字撐高而蓋住文字；主角兩個影子；鍵盤玩家的教學停在 2/3；巡守做完嚮導不指向約定、寫完信還叫人拍照；橫式手機看不到選單和阿公的回答；連按 Z 一直重開同一段對話；對話中按 I 打開背包卡住；掃描看板蓋在結局上；按「重新約定」舊信不見；水底可以走出地圖；換頁第一行空白；英文玩家離線時聊天不亮燈、信是中文；英文信在直式手機切字；重新開始的確認框是英文標題；帶路時被綠火對話打斷。
- **還沒修、要先決定**：水底的村子和 2 枚章要到現場掃 QR 才玩得到，線上玩家只看到一句「到永安現場」。
- **還沒修（版面）**：直式手機部分字太小；橫式手機的水位面板被對話框蓋住；約定的三個選項要捲動；「存成圖片」只會存到看得到的部分（只看程式碼，沒實測）。

## 本輪狀態（2026-12-25 · 大地圖改照真實的永安）

- **原因**：試玩回饋「跟當地根本沒有很像」。舊地圖是照原型的分區畫的（北邊茶山、南邊湖），沒有對過地圖。
- **做法**：`map-source/worldgen/geo.py` 收進真實的水庫岸線、道路、步道、茶園、廟與校舍位置（OpenStreetMap，2026-12-25 擷取）和高度資料，整張地圖重畫成 228×172 格、北邊朝上。聚落放大、山林縮短，相對位置不變；房子本身是示意。對照用的衛星影像只拿來看，沒有放進遊戲。
- **看得到的東西**：北勢溪的 S 形大彎、千島湖的湖灣、水位線一圈一圈的黃土岸；北宜公路 27K 的勝安宮牌樓與社區大石頭；塗潭道路、直潭巷的髮夾彎，上坡側駁坎、下坡側護欄；土虱頭／千島湖觀景臺；八卦茶園；永安景觀步道南北口；塗潭、直潭、柑腳坑、水底寮站。
- **劇情點搬家**：出生點、Coco、阿公、學校、棧橋、失落的村莊在直潭；茶農阿嬤、捕獸籠、巡守隊員在學校右上方的茶山；杜鵑、姑婆芋、筆筒樹在永安景觀步道；望遠鏡在土虱頭觀景臺；年代石碑在千島湖觀景臺；水底寮站牌、淡蘭古道、掛鍋老樹在水底寮。對話裡的方向（南邊沙灘、北邊茶山…）都改成真的地名。
- **直潭核心區**：照使用者四月的手繪原圖 `assets/maps/TownMap.jpeg` 的相對位置 1:1 排（使用者確認原圖的相對位置是對的，**之後不要再改**）。學校在左上、門口石階接馬路；學校旁邊的石階往右上到茶山（茶梯田、茶農老厝、觀景木棧台）；水塔和藍屋頂小屋在牆的左邊；老房子、攤位、水井在「失落村莊美景」牆的正後方；千山茶莊在牆的右邊，上面一小片茶園；紅磚廢墟和公告牌在東邊湖岸。`finale_test.gd` 有位置檢查。
- **馬賽克牆**：校舍下面坡道的洗石子擋土牆，實際存在（Google 地圖「失落的村莊」的遊客照片，2024 年 8 月、2025 年 6 月）。實景由左到右是兩隻烏龜、校舍、水庫地圖、一枝植物、茶園，下面畫茶山、茶葉、茶壺。遊戲裡由 `map-source/worldgen/mosaic.py` 重畫，題材照實景、構圖是自己的；說明文字只寫照片裡看得到的。作者和完成年份還沒問到。
- **手冊的地圖**改成整張地圖的縮圖，寫上地名；走過的地方可以「直接過去」（`SceneChanger.travel`）。
- **存檔**：`MAP_REV = yongan-geo-v4`。舊存檔進度照舊，人回到直潭。
- **授權**：製作名單加了 OpenStreetMap 與高度資料的出處，**改動製作名單時不能拿掉**（ODbL 要求標示）。
- **還不確定、要問叔叔**：老茶廠的真實位置（現在放在直潭巷彎道旁，是示意）、鱷魚島從哪裡看最像、各聚落房子的樣子。

## 本輪狀態（2026-12-25 · 平面版完結篇）

- 分支 `finale-2d`（從 `sanhao-2026` 開出，完整歷史只在本機）。GitHub 上推的是另一條 `finale-2d-public`（從 `main` 接一個整理過的 commit；不含給叔叔的小冊子、三好報名文件、個人設定檔、YouTube 音樂、宣傳片、AI 美術草稿）；試玩版在 `gh-pages` 的 `finale/`。《水底寮的約定》完結版：畫面全面重做、內容收尾、介面升級。
- **地圖**：`map-source/worldgen/` 改版後重產 `WorldMap.tscn`。自然海岸線與露灘、草地層次、土路、茶叢、方向一致的影子；舊手繪地標像素化並清掉背景殘留（`clean_oldprops.py`）；水底場景與人物也轉成同一種像素密度（`underwater_art.py`、`npc_art.py`）。
- **氛圍**（autoload `Atmosphere`）：時段色調、夜燈、雲影、晨霧、風、蝴蝶／蜻蜓／螢火蟲／飛鳥／魚群。時間預設跟著故事走（早上出門，寫完約定入夜）；玩家沒選過畫質而且連續 8 秒低於 26 fps，會自動切精簡。
- **內容**：永安護照 29 枚章（`Passport.gd`）；茶農阿嬤、船長、理事長（`StoryNPC.gd`）；石頭土地公、年代石碑、望遠鏡、學校的鐘、老茶廠、橘子園、掛鍋老樹等互動點（文字在 `worldgen/story_props.json`，每則標來源）；結尾演出與製作名單（`Finale.gd`，讀完阿公的信之後接上，可在設定重看）。
- **史料處理**：水底黑板原本有三個杜撰的學生姓名，已拿掉，只留「最後一屆 7 人、1997 停招」。老茶廠的正式名稱還沒問到，畫面上有註明。
- **介面**：標題畫面是活的大地圖（走完結局會變成夜裡的湖）；探險手冊（Esc／Tab／M）收護照、地圖、設定。
- **聲音**：環境聲與腳步聲由 `scripts/audio/make_soundscape.py` 合成，走獨立的 SFX 匯流排。背景音樂沒換，仍是上一輪的合成配樂。
- **網頁版**：`index.pck` 由 64 MB（2026-10-05 的 build/web）降到約 20 MB。`assets/tilesets/modernexteriors-win/` 放了 `.gdignore`，編輯器裡看不到這包素材；要在編輯器用就刪掉那個檔。
- **修掉的舊問題**：`qr_scan_test`、`map_prop_interaction_test`（測試沒指定語言、少等一格）；切換語言後 QR 獎勵卡不換字；網頁版字型沒有的 ✔ ✘ 會變方框，改用 ○ ×；水底物件標題寫成「校園植物」。
- **測試**：新增 `finale_test.gd`（可加 `-- --english`）。Godot 測試全數通過，英文字典 675 條全覆蓋，worker 16/16。`turtle_art_test.py` 需要 ImageMagick，這次的環境沒有，未跑（龜的圖沒動）。
- **瀏覽器實測**：Chromium（軟體繪圖）開過標題、大地圖、手冊、水底、夜晚、手機直式，沒有錯誤訊息。**還沒在真的手機上測過速度**，AI 功能這輪沒有接真的服務測。
- 工具：`scripts/tools/capture_world.gd`（任意地點／時刻截圖）、`capture_scene.gd`、`capture_finale.gd`。

## 本輪狀態（2026-11-25 · 三好 AI 參賽版《水底寮的約定》）

- 分支 `sanhao-2026`。2026 三好 AI 創新應用競賽（大專組 B 類，11/30 截止）參賽版：新增三個執行期 AI 章節（記憶燈對話、巡守相機、水底寮的約定），作品更名《水底寮的約定》。設計見 `docs/三好2026_故事設計.md`。
- AI：`worker/`（Cloudflare Worker，key 只在 secret；遊戲放 GitHub Pages，因 Cloudflare 單檔上限 25 MiB 放不下 index.pck）。本機試玩：`ANTHROPIC_API_KEY=... node scripts/sanhao_local.mjs`，見 `docs/三好2026_部署步驟.md`。Godot 端在 `scripts/ai/`。連不上 AI 時有離線備援並標示「離線模式」。
- 安全／規則：三處 AI 揭露、求救訊息固定給 1925／113、照片不保存且有人不留縮圖、匿名（移除姓名與學校字樣，匯出排除舊校園場景）、背景音樂換成原創合成（`docs/sanhao/make_bgm.py`），原 YouTube 音檔不再打包。
- 測試：`sanhao_ai_test.gd`（含 640×1385／1385×640 版面）、eco_quest（含 --english）、adventure、language 等全數通過；`cd worker && node --test` 13/13。`qr_scan_test`、`map_prop_interaction_test` 在本輪開始前就失敗（baseline 同樣失敗），未處理。
- 已用 Linux Godot 4.6.1 匯出 `build/sanhao-web/`，並在 Chromium 以模擬 AI 走過完整流程（聊天、求救、追問、照片卡、信）。尚未接真的 Claude API、尚未部署。
- 待辦（需要本人）：部署並設定花費上限、決定隊員與授權、確認作品是否需向主辦單位說明與先前原型的關係、補說明書【待確認】項目、找人試玩、錄影。

## 本輪狀態（2026-10-05 · 對話文字排版修正）

- 目標／修正：依使用者回報修正撿到學生證、水位計文字與一般對話的排版。`DialogueManager` 現在保留完整原始分頁文字，但顯示時移除頁尾空白列，避免段落換頁造成大塊空白；新增不顯示說話者標籤的 `show_notice()`，`PickupItem` 以此顯示取得學生證提示。一般角色對話與選項仍顯示說話者標籤。
- TDD／回歸：新增 `scripts/tests/dialogue_text_layout_test.gd`。先重現水位計頁尾空白與缺少系統提示模式，再修到 7/7；既有 `dialogue_layout_test.gd` 10,346 個版面／字形檢查通過。全套 15 個 Godot `*_test.gd` 與 `turtle_art_test.py` 全數通過，原始證據在 `/private/tmp/dialogue-final-suite/`；Impeccable 偵測 0 項。
- 真實瀏覽器：本機 Web 匯出在 Chromium 實際操作學生證、水位計與阿公選項對話。第一輪 `.screenshots/dialogue-round1/`，第二輪最終 `.screenshots/dialogue-round2/desktop.png`（1280×800）與 `mobile.png`（375×812）；console 0 errors／0 warnings。八項自評：資訊層次、留白、字體、配色、對齊、響應式、狀態、動效均沿用既有系統且未見裁切或重疊；水位計頁尾空白與學生證多餘標籤已消失。
- QA：以學生／首次玩家與手機 UX 角度，走過取得學生證、讀水位、角色對話與尺寸切換；中英文、長文、圖片、選項、旋轉重排由自動測試覆蓋。已證實缺陷均已修復並重測；改善提案為日後可將短提示改成較窄的浮動 toast，但本輪不需要新增另一套元件。未用實體 iPhone／Android 測試。本輪未碰登入、權限、付費、個資或新增外部輸入，未觸發完整資安模擬。
- 正式發布：itch.io `html` 已更新為版本 `2026.10.05-2253`、build `#2070502`，正式頁 iframe 指向該 build。GitHub Pages `gh-pages` 發布提交 `874b4cd`，workflow `37328524137` 成功；公開站以合成測試存檔實際重現學生證與水位計流程，畫面分別在 `.screenshots/dialogue-live-pages-student.png`、`dialogue-live-pages-water.png`，console 0 errors。網址仍為 `https://frankfangcode.github.io/GaiaCraft_godot/` 與 `https://frankfangcode.itch.io/gaiacraftyongan`。
- Git 限制：主工作區仍有本輪開始前即存在的大量未提交／未追蹤完整遊戲內容；沒有把 `main` 混合提交或推送。GitHub Pages 使用既有獨立 `gh-pages` 工作區發布，未覆蓋 `main` 歷史。

## 本輪狀態（2026-10-05 · GitHub Pages 與測試 QR）

- 部署：重新授權 GitHub CLI，建立獨立 `gh-pages` root branch，沒有碰觸工作區的 `main` 歷史。GitHub Pages 來源為 `gh-pages:/`，公開站 `https://frankfangcode.github.io/GaiaCraft_godot/` 已建置完成；最新發布提交為 `e9e837a`。
- QR 入口：`https://frankfangcode.github.io/GaiaCraft_godot/scan/?s=st05&k=K7M2P9QX` 已回傳 HTTP 200 並能載入遊戲。`QRScanManager` 白名單加入精確主機 `frankfangcode.github.io`，仍要求網址路徑以 `/scan` 結尾及合法 `s`、`k` 格式；任意 `example.com` 仍被拒絕。
- TDD：先新增 GitHub Pages QR URL 的解析案例，舊實作出現 1 failure，再加入精確可信主機後 `qr_scan_test.gd` 回到 0 failures。收尾跑完 14 個 Godot `*_test.gd` 及 `turtle_art_test.py`，全部通過；原始紀錄在 `/private/tmp/gaiacraft-pages-suite/`。
- QR 圖：產生測試用 `assets/qr/st05-github-pages-test.png`（1600×1600、H 級容錯）、`st05-github-pages-test.svg` 與同名 `.txt`，並發布到 Pages 的 `/qr/`。用獨立 `jsQR` 解碼 PNG，結果精確等於 GitHub Pages QR URL；再下載公開 PNG 與本機檔案比對 SHA-256，兩者同為 `2c0699de10341f96686d275ae0aa46882c17bc2504bef67364da8661fb9f42a3`。這是實機 demo 測試碼；自訂正式網域啟用後應重生正式看板碼。
- 正式站驗收／QA：Chrome 實際開啟首頁與 `/scan/`，遊戲均完成載入、console 0 errors；`curl -I` 兩個入口均為 HTTP/2 200 且 HTTPS 強制開啟。學生角度可由 QR 進入遊戲，帶隊老師可先用測試碼做 iPhone／Android 流程測試。資安檢查聚焦 QR 外部輸入、精確主機白名單、路徑與參數格式；未對 GitHub 第三方服務執行主動攻擊測試。
- 網域限制：用 `dig` 先以 `github.com` 校準查詢，再查 `gaiacraft.tw` 得到空 NS；TWNIC WHOIS 回覆 `No Found`，表示目前沒有可設定的 `gaiacraft.tw` 網域。`play.gaiacraft.tw` 因此尚不能使用。下一個產品決策是購買 `gaiacraft.tw` 或先沿用免費 GitHub Pages 網址。

## 本輪狀態（2026-10-05 · itch.io 正式發布）

- 發布：依使用者授權，執行 `./scripts/publish.sh web`，沿用既有 `frankfangcode/gaiacraftyongan:html` 頻道。butler 回報正式版本 `2026.10.05-1156`、build `#2068107`（upload `#19191928`）；正式網址為 `https://frankfangcode.itch.io/gaiacraftyongan`。
- 正式站驗收：Chrome 重新載入後，itch iframe 明確指向 `html-classic.itch.zone/html/19191928-2068107/index.html`。實際由標題畫面進入既有存檔，看到新版 Coco、任務「尋找食蛇龜看板」與「掃描看板」按鈕；未再把 itch iframe 網址誤判為 QR 掃碼結果。
- 發布中修正：新增 `QRScanManager.capture_launch_url()`，只接收符合 `/scan?s=...&k=...` 的啟動網址，避免 itch iframe 的普通 `index.html` 觸發錯誤提示。掃描器啟動相機若 8 秒仍無回應，會改顯示「相機沒有回應，請改用手機相機掃看板 QR Code」，避免永久停在載入狀態；逾時後若相機才回應會立刻停止。
- TDD／邊界驗證：`qr_scan_test.gd` 先以 itch iframe 網址會被排入待處理狀態重現失敗，再確認普通網址被忽略且合法 `/scan` 網址仍可排入；`qr_web_test.mjs --hanging-camera` 先在舊匯出包重現逾時後仍顯示「正在開啟相機」，修正後於本機 Web 匯出通過。正式站再實際按「掃描看板」，8 秒後看見同一替代提示。
- QA／限制：正式頁可開啟且核心任務與掃描器替代流程可用。itch iframe 在本次 Chrome 測試未回傳相機結果，因此已驗證備援提示；系統相機掃碼後把 `s`、`k` 參數帶回遊戲的 F3 流程仍需要獨立正式網域（例如預備的 `play.gaiacraft.tw`），itch 外層網址無法把參數傳入內層 iframe。console 只有相機未授權與裝置不支援鎖定螢幕方向的能力錯誤，均有降級流程，未發現阻斷遊玩的伺服器錯誤。
- Git：itch 發布已完成，但工作區仍在 `main...origin/main` 且有大量本輪開始前即存在的未提交／未追蹤完整遊戲內容；本輪沒有 commit 或 push Git，以免把未整理差異混成單一提交。

## 本輪狀態（2026-10-05 · 第 5 站 QR 掃碼任務）

- 目標／驗收：依 `GaiaCraft_QRCode_需求開發文件.md` 實作 Coco 派任務 → 遊戲內相機掃碼／系統相機網址入口 → 驗證第 5 站 → 三選一食蛇龜題 → 食蛇龜信物動畫與本機存檔。掃碼驗證和發獎為兩個方法，預留 XR 插入點。
- 實作：新增 `QRScanManager` autoload、手機相機 DOM 掃描框、10 秒光線提示、權限／錯碼／錯站／假金鑰／重複掃描提示、可信網域與 `/scan` 路徑檢查；Coco 救援後改派看板任務，答對 B 圖才取得 `Turtle_Blessing`。存檔沿用 `SaveGame`，旗標含匿名 8 碼玩家代號、`qr_unlocked_st05` 與 UTC 解鎖時間。`html5-qrcode` 2.3.8 連授權檔放在 `web/vendor/`，發布腳本會一起打包並產生 `/scan/` 入口。
- TDD／全測：新增 `scripts/tests/qr_scan_test.gd` 與 `qr_web_test.mjs`。先重現缺少管理器、Coco 提早發獎、重複掃描順序、惡意網域、獎勵卡越界等失敗，再修正。14 個 Godot `*_test.gd` 全數無 `FAIL`／`SCRIPT ERROR`，證據 `/private/tmp/qr-final-suite/`；`turtle_art_test.py`、英文 JSON 解析、`bash -n scripts/publish.sh` 通過。
- 真實網頁邊界：最終 Web 包 `build/YonganAdventure-Web.zip`（約 61 MB）匯出成功。Chromium 以 1280×800、375×812 實際從 `/scan/?s=st05&k=K7M2P9QX` 恢復任務、答題、解鎖並讀回 localStorage；相機拒絕情境顯示備援文字，console 0 errors。最終證據 `.screenshots/qr-verified/`、`.screenshots/qr-final-export/`。
- QA／資安：首次學生、帶隊老師、生態教學與手機 UX 角度檢查正常、錯誤、重試、中斷與重複流程。外部 QR 輸入只接受可信主機、`/scan`、目前任務、第 5 站及 8 碼金鑰；不導向掃到的網址。金鑰隨前端發佈，僅能防隨手改網址，不能當伺服器密碼。相機只在按鈕操作後請求，掃描套件本地打包。
- 未完成／限制：尚未用實體 iPhone Safari、Android Chrome、A4 戶外看板測試，也未做一分鐘實機影片。`play.gaiacraft.tw` 是程式中的預備可信網域，尚未建立獨立正式站，因此 itch.io 外層網址參數限制仍使系統相機 F3 無法在正式環境完成；老師後台／Supabase 同步及閃光燈屬 P1，未做。
- itch.io／Git：`butler status frankfangcode/gaiacraftyongan` 顯示 html 正式頻道仍是 upload `#19191928`、版本 `2026.09.12-153450-item-art`。本輪未上傳。工作區仍在 `main...origin/main` 且包含大量原有未提交／未追蹤完整遊戲檔案，未 commit、push 或覆蓋 itch 正式版。下一步先決定獨立正式網址並整理可重現提交，再將同一 Web 包上傳 itch 展示頁與獨立站。

## 本輪狀態（2026-10-05 · 收合指南靠右上）

- 依使用者畫面回饋，收合後的小指南改為直接對齊 `EN / 繁中` 按鈕的右邊緣，並放在語言按鈕下方；因此不受 Godot 640px 內部畫布與瀏覽器縮放比例影響。展開後仍回到原本的完整指南位置。
- TDD：更新 `scripts/tests/quest_hud_toggle_test.gd`，先確認觸控版右上定位失敗，再增加「桌機／觸控版皆與語言按鈕右緣誤差 ≤ 2px、位於其下方」的檢查；修正後全部通過。
- 驗證：Godot 4.6.1 跑完 13 個 `*_test.gd`，全數 exit 0，紀錄在 `/private/tmp/guide-right-suite/`。Web 匯出成功並在 Chromium 實際收合；最終畫面為 `.screenshots/guide-right/desktop-final.png`（1280×800）及 `mobile-final.png`（375×812）。
- 工作區仍有原先大量未提交／未追蹤內容，本輪未提交、推送或部署，避免發布不完整版本。

## 本輪狀態（2026-10-05 · 遊戲指示收合）

- 目標／驗收：玩家按「隱藏」後，指示面板收成可按的「顯示指示」；重新展開時內容與教學標記回來，任務／教學進度不變。桌機與觸控版均可使用，中英文均有標籤。
- 實作：`scripts/QuestHUD.gd` 加入可逆的收合按鈕、精簡面板與按鈕懸停／按下狀態；`scripts/AdventureGuide.gd` 在收合時隱藏金色標記與對話點擊提示；`assets/i18n/en.json` 加入英譯。收合狀態在同一次遊戲執行中跨地圖保留，重新啟動會回到顯示。
- TDD：新增 `scripts/tests/quest_hud_toggle_test.gd`；先看到缺少按鈕、標記未隱藏、英譯缺漏、標題換行、收合按鈕未填滿面板的各次失敗，再逐項修到 0 failures。桌機 640×480 與觸控版 640×1385 均在測試內檢查。
- 完整驗證：Godot 4.6.1 用 `--headless --path . --log-file /private/tmp/... --script res://scripts/tests/<name>.gd` 跑完 13 個 `*_test.gd`，全數 exit 0；原始輸出在 `/private/tmp/guide-toggle-suite/`。`python3 scripts/tests/turtle_art_test.py` 通過。Web 匯出到 `/private/tmp/turtle-web/` 成功；本機 Chromium 實際從標題進入、按隱藏／顯示，console 0 errors。
- 畫面證據：第一輪 `.screenshots/guide-round1/desktop.png`、`mobile.png`；第二輪 `.screenshots/guide-round2/desktop.png`、`mobile.png`；修正收合按鈕與懸停狀態後的最終 `.screenshots/guide-verified/desktop.png`（1280×800）、`mobile.png`（375×812）。八項自評：層次（收合鈕清楚）、留白（收合後釋出地圖）、字體（標題不換行）、配色（按鈕懸停維持深綠）、對齊（面板貼原角落）、響應式（雙尺寸無裁切）、狀態（收合／展開及英文可用）、動效（即時切換，無多餘過場）。
- QA：以首次玩家角度驗證不會誤把收合當成略過教學；以手機使用者／UX 角度驗證小面板可辨且可再按開。未做實體手機測試。沒有新增登入、權限、付費、個資或對外輸入，未觸發完整資安模擬。
- 工作區／發布：仍在 `main...origin/main`，原有大量無關未提交與未追蹤檔案；遠端版本缺少目前遊戲多項素材。沒有提交、推送或部署，以免發布不完整版本。下一步需先整理既有工作區差異，再以完整可重現版本提交與發布。

## 本輪狀態（2026-10-05）

- 目標：依使用者提供的食蛇龜照片，更新 Coco 地圖角色、對話肖像與生態辨識卡；保留既有互動、題目和圖片尺寸。
- 已完成：`assets/characters/coco/idle.png`、`portrait.png`、`assets/eco/turtle_box.png` 換成深紅黑高拱背甲、細中央黃線、黃色頭頸的同一造型。生成原稿保存在 `map-source/polish/coco-real/raw-sheet.png`。新增 `scripts/tests/turtle_art_test.py`；`.gitignore` 加入 `.screenshots/`。
- 工作區：`main`，起始為 `main...origin/main`，且已有大量未提交及未追蹤的遊戲檔案；本輪沒有覆蓋其他現有程式修改。此檔原先不存在。
- 驗證：先執行 `python3 scripts/tests/turtle_art_test.py`，確認舊素材因殼色過淺失敗；替換後通過。Godot 4.6.1 以 `--headless --path . --log-file /private/tmp/... --script res://scripts/tests/<name>.gd` 跑完 12 個 `*_test.gd`，全數 exit 0，原始輸出在 `/private/tmp/coco-real-suite/`。Web 匯出到 `/private/tmp/turtle-web/` 成功；本機 Chromium 從標題開始遊戲、點 Coco 開啟對話，console 0 errors。
- 畫面檢查：第一輪 `.screenshots/turtle-round1/desktop.png`（1280×800）、`mobile.png`（375×812）；第二輪 `.screenshots/turtle-round2/desktop.png`、`mobile.png`。最後一輪可看到地圖角色與對話肖像。
- 兩輪八項自評：層次（Coco 與對話肖像清楚）、留白（角色未壓到對話文字）、字體（沿用現有遊戲字體）、配色（新殼色融入林地）、對齊（肖像在原框內）、響應式（375px 沒有裁切或橫向捲動）、狀態（開始遊戲、點龜、對話狀態可用）、動效（沿用原本眨眼格與互動回饋）。手機下既有介面字體與角色偏小，列為後續介面改善提案，未擴大本輪素材範圍。
- 使用者／生態教育角度 QA：角色在地圖及對話使用一致外觀，龜殼輪廓、中央黃線在實際遊戲尺寸可辨；辨識卡保留透明背景及原尺寸。物種外觀由使用者照片指導，插畫不取代鑑定照片。未做實體手機驗證；本輪不涉及登入、權限、付費、個資或對外輸入，未觸發完整資安模擬。
- 收尾限制：因 `main` 原已有大量無關的未提交和未追蹤內容，且遠端未必包含目前遊戲素材，本輪沒有提交、推送或部署，以免發布不完整的專案。下一步是先釐清／整理既有工作區差異，再以完整可重現版本提交與發布。
