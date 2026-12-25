extends Node
## 呼叫 AI 中繼（worker/）。API key 不在遊戲裡；這裡只知道中繼網址。
## 網址來源（先找到先用）：網頁的 window.YONGAN_AI_ENDPOINT → res://assets/ai/ai_config.json。
## 沒有網址或連不上時回傳 ok=false，呼叫端要改用備援內容。

signal status_changed(online: bool)

const CONFIG := "res://assets/ai/ai_config.json"

var endpoint := ""
var online := true          # 最近一次呼叫是否成功（給 UI 顯示「離線模式」）
var test_responder: Callable  # 測試用：取代真正的網路呼叫

var checked := false        # 是否已經做過連線檢查
var provider := ""          # "anthropic" 或 "gemini"（給隱私說明用）
var free_tier := false      # Gemini 免費方案：資料可能被 Google 用來改進產品

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	endpoint = _read_endpoint()
	online = false
	if not "--script" in OS.get_cmdline_args():
		check_health.call_deferred()

func _read_endpoint() -> String:
	if OS.has_feature("web"):
		var value = JavaScriptBridge.eval("(window.YONGAN_AI_ENDPOINT || '')", true)
		if value is String and not value.is_empty():
			return value.trim_suffix("/")
	if FileAccess.file_exists(CONFIG):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
		if data is Dictionary and data.get("endpoint") is String and not str(data.endpoint).strip_edges().is_empty():
			return str(data.endpoint).strip_edges().trim_suffix("/")
	# 遊戲和 AI 中繼部署在同一個網址時（worker/wrangler.toml 的 [assets]），直接用目前網址
	if OS.has_feature("web"):
		var origin = JavaScriptBridge.eval("(location.protocol.startsWith('http') ? location.origin : '')", true)
		if origin is String:
			return origin
	return ""

## 開場檢查 AI 是否連得上（給畫面顯示「AI 已連線／離線」）
func check_health() -> bool:
	if endpoint.is_empty():
		checked = true
		_set_online(false)
		return false
	var http := HTTPRequest.new()
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	http.timeout = 8.0
	add_child(http)
	if http.request(endpoint + "/api/health") != OK:
		http.queue_free()
		checked = true
		_set_online(false)
		return false
	var result: Array = await http.request_completed
	http.queue_free()
	var data = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8()) if result[1] == 200 else null
	checked = true
	var ok: bool = data is Dictionary and data.get("ok", false) and data.get("ai", false)
	if data is Dictionary:
		provider = str(data.get("provider", ""))
		free_tier = bool(data.get("free_tier", false))
	_set_online(ok)
	status_changed.emit(ok)
	return ok

func has_endpoint() -> bool:
	return not endpoint.is_empty() or test_responder.is_valid()

## path 例如 "/api/chat"。回傳 {ok, status, data, error}
func post(path: String, body: Dictionary, timeout: float = 35.0) -> Dictionary:
	body["lang"] = "en" if Language.locale == "en" else "zh"
	if test_responder.is_valid():
		var fake = await test_responder.call(path, body)
		_set_online(fake.get("ok", false))
		return fake
	if endpoint.is_empty():
		_set_online(false)
		return {"ok": false, "status": 0, "data": {}, "error": "offline"}
	var http := HTTPRequest.new()
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	http.timeout = timeout
	http.use_threads = false
	add_child(http)
	var err := http.request(endpoint + path, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		_set_online(false)
		return {"ok": false, "status": 0, "data": {}, "error": "request_failed"}
	var result: Array = await http.request_completed
	http.queue_free()
	var code: int = result[1]
	var text: String = (result[3] as PackedByteArray).get_string_from_utf8()
	var data = JSON.parse_string(text) if not text.is_empty() else {}
	if not data is Dictionary:
		data = {}
	var ok: bool = result[0] == HTTPRequest.RESULT_SUCCESS and code == 200
	_set_online(ok)
	return {"ok": ok, "status": code, "data": data, "error": "" if ok else str(data.get("error", "network"))}

## 給玩家看的「照片會送去哪裡」說明
func photo_privacy_text() -> String:
	if provider == "gemini" and free_tier:
		return Language.text("照片會傳給 Google Gemini（免費方案）辨認生物：Google 可能用這些內容改進產品，也可能由人員審閱。本遊戲不保存照片，圖鑑卡只存在你的瀏覽器裡。請不要拍到人臉、門牌、制服或名牌。")
	if provider == "gemini":
		return Language.text("照片會傳給 Google Gemini 辨認生物；本遊戲不保存照片，圖鑑卡只存在你的瀏覽器裡。請不要拍到人臉、門牌、制服或名牌。")
	return Language.text("照片會傳給 AI 服務（Anthropic Claude）辨認生物；本遊戲不保存照片，AI 服務商依其政策最多暫存 30 天。圖鑑卡只存在你的瀏覽器裡。請不要拍到人臉、門牌、制服或名牌。")

func _set_online(value: bool) -> void:
	if online != value:
		online = value
		status_changed.emit(value)
