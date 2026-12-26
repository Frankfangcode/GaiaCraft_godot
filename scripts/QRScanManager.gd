extends Node
## 第 5 站 QR 入口。驗證與發獎刻意分開，保留日後插入 XR 內容的位置。

const FieldTheme = preload("res://scripts/FieldTheme.gd")

signal scan_state_changed(state: String, message: String)
signal station_validated(station: String)
signal station_unlocked(station: String)

const STATION := "st05"
const STATION_KEY := "K7M2P9QX"
const ITEM := "Turtle_Blessing"
const SCAN_PATH := "/scan"
const TRUSTED_HOSTS := ["play.gaiacraft.tw", "frankfangcode.github.io", "frankfangcode.itch.io", "127.0.0.1", "localhost"]

var _validated_station := ""
var _pending_launch_url := ""
var _scan_callback
var _error_callback
var _cancel_callback
var _task_panel: PanelContainer
var _status: Label
var _scan_button: Button
var _toast_layer: CanvasLayer
var _quiz_backdrop: ColorRect
var _quiz_feedback: Label
var _reward_card: PanelContainer
var _reward_description: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	get_viewport().size_changed.connect(_layout_task_panel)
	QuestManager.changed.connect(_refresh_task_ui)
	InventoryManager.changed.connect(_refresh_task_ui)
	AdventureGuide.changed.connect(_refresh_task_ui)
	if OS.has_feature("web"):
		_scan_callback = JavaScriptBridge.create_callback(_on_js_scan)
		_error_callback = JavaScriptBridge.create_callback(_on_js_error)
		_cancel_callback = JavaScriptBridge.create_callback(_on_js_cancel)
		var window = JavaScriptBridge.get_interface("window")
		window.gaiacraftQRSuccess = _scan_callback
		window.gaiacraftQRError = _error_callback
		window.gaiacraftQRCancel = _cancel_callback
		capture_launch_url(str(JavaScriptBridge.eval("window.location.href", true)))
		_install_browser_scanner()
		Language.changed.connect(_install_browser_scanner)
	_refresh_task_ui()
	_layout_task_panel()

func parse_payload(payload: String) -> Dictionary:
	var value := payload.strip_edges()
	if not (value.begins_with("https://") or value.begins_with("http://")):
		return {}
	var scheme_end := value.find("://") + 3
	var path_start := value.find("/", scheme_end)
	if path_start < 0:
		return {}
	var authority := value.substr(scheme_end, path_start - scheme_end)
	var host := authority.get_slice(":", 0).to_lower()
	if host not in TRUSTED_HOSTS:
		return {}
	var query_start := value.find("?")
	if query_start < 0:
		return {}
	var route := value.substr(0, query_start).trim_suffix("/")
	if not route.ends_with(SCAN_PATH):
		return {}
	var query := value.substr(query_start + 1)
	var hash_start := query.find("#")
	if hash_start >= 0:
		query = query.left(hash_start)
	var params := {}
	for part in query.split("&"):
		var equals := part.find("=")
		if equals > 0:
			params[part.left(equals).uri_decode()] = part.substr(equals + 1).uri_decode()
	var station := str(params.get("s", ""))
	var key := str(params.get("k", ""))
	var station_pattern := RegEx.new()
	station_pattern.compile("^st[0-9]{2}$")
	var key_pattern := RegEx.new()
	key_pattern.compile("^[A-Z0-9]{8}$")
	if station_pattern.search(station) == null or key_pattern.search(key) == null:
		return {}
	return {"station": station, "key": key}

func capture_launch_url(url: String) -> void:
	_pending_launch_url = url if not parse_payload(url).is_empty() else ""

func validate_payload(payload: String) -> String:
	var parsed := parse_payload(payload)
	if parsed.is_empty():
		return "not_gaia"
	if parsed.station == STATION and parsed.key == STATION_KEY and (QuestManager.flag("qr_unlocked_" + STATION) or InventoryManager.has_item(ITEM)):
		return "duplicate"
	if not QuestManager.flag("coco_rescued") or str(QuestManager.flag("qr_task_station", "")) != STATION:
		return "task_inactive"
	if parsed.station != STATION:
		return "wrong_station"
	if parsed.key != STATION_KEY:
		return "invalid_key"
	return "valid"

func accept_scan(payload: String) -> String:
	var result := validate_payload(payload)
	if result == "valid":
		_validated_station = STATION
		station_validated.emit(STATION)
		scan_state_changed.emit("validated", "找到第 5 站：食蛇龜解說看板")
		return "validated"
	_show_result(result)
	return result

func confirm_validated_scan() -> String:
	if _validated_station != STATION:
		return "not_validated"
	_validated_station = ""
	InventoryManager.add_item(ITEM)
	QuestManager.set_flag("qr_unlocked_" + STATION)
	QuestManager.set_flag("qr_unlocked_" + STATION + "_at", Time.get_datetime_string_from_system(true))
	if str(QuestManager.flag("qr_player_id", "")).is_empty():
		QuestManager.set_flag("qr_player_id", "%08X" % randi())
	QuestManager.set_flag("qr_task_station", "")
	SaveGame.save_now.call_deferred()
	station_unlocked.emit(STATION)
	scan_state_changed.emit("unlocked", "獲得 · 食蛇龜信物")
	_show_unlock()
	return "unlocked"

func answer_quiz(choice: int) -> String:
	if _validated_station != STATION:
		return "not_validated"
	if choice != 1:
		if is_instance_valid(_quiz_feedback):
			_quiz_feedback.text = Language.text("再看一次：食蛇龜的殼高高圓圓，背上有一條黃色線。")
		return "wrong_answer"
	if is_instance_valid(_quiz_backdrop):
		_quiz_backdrop.hide()
	return confirm_validated_scan()

func open_scanner() -> void:
	if validate_payload("https://local/scan?s=%s&k=%s" % [STATION, STATION_KEY]) == "duplicate":
		_show_result("duplicate")
		return
	scan_state_changed.emit("opening", "正在開啟相機…")
	if not OS.has_feature("web"):
		_show_result("camera_unavailable")
		return
	JavaScriptBridge.eval("window.GaiaQR && window.GaiaQR.start()", true)

func _process(_delta: float) -> void:
	_refresh_task_ui()
	if not _pending_launch_url.is_empty() and SaveGame.session_active:
		var pending := _pending_launch_url
		_pending_launch_url = ""
		var result := accept_scan(pending)
		if result == "validated":
			_show_quiz.call_deferred()

func _on_js_scan(args: Array) -> void:
	var payload := str(args[0]) if not args.is_empty() else ""
	var result := accept_scan(payload)
	if result == "validated":
		JavaScriptBridge.eval("window.GaiaQR && window.GaiaQR.stop()", true)
		_show_quiz.call_deferred()

func _on_js_error(args: Array) -> void:
	var code := str(args[0]) if not args.is_empty() else "camera_denied"
	_show_result(code)

func _on_js_cancel(_args: Array) -> void:
	scan_state_changed.emit("cancelled", "已關閉掃描器")

func _show_result(code: String) -> void:
	var messages := {
		"not_gaia": "這不是遊戲的看板喔",
		"wrong_station": "Coco 說：這是別的地方，先去找食蛇龜",
		"invalid_key": "看板好像模糊了，再掃一次",
		"task_inactive": "先去找 Coco 接下看板任務",
		"duplicate": "你已經拿到食蛇龜信物了",
		"camera_denied": "要開啟相機才能掃看板，也可以改用手機相機掃 QR Code",
		"camera_unavailable": "此版本無法開啟相機，請改用手機相機掃看板 QR Code",
		"camera_timeout": "靠近一點，讓看板亮一點再試一次",
		"offline": "已記下，有網路會自動同步",
	}
	var message: String = messages.get(code, "鏡頭暫時無法使用，請改用手機相機掃看板 QR Code")
	_status.text = Language.text(message)
	scan_state_changed.emit(code, message)

func _build_ui() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = 14
	add_child(_toast_layer)
	_task_panel = PanelContainer.new()
	_task_panel.add_theme_stylebox_override("panel", FieldTheme.panel(false, 10))
	_task_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_task_panel.custom_minimum_size = Vector2(360, 74)
	_toast_layer.add_child(_task_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_task_panel.add_child(row)
	_status = Label.new()
	_status.text = "提示：尋找食蛇龜看板"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", FieldTheme.INK)
	row.add_child(_status)
	_scan_button = Button.new()
	_scan_button.text = "掃描看板"
	_scan_button.custom_minimum_size = Vector2(112, 46)
	_scan_button.add_theme_stylebox_override("normal", FieldTheme.panel(true, 8))
	_scan_button.add_theme_color_override("font_color", FieldTheme.PAPER)
	_scan_button.pressed.connect(open_scanner)
	row.add_child(_scan_button)
	_build_quiz_ui()
	_build_reward_ui()

func _build_quiz_ui() -> void:
	_quiz_backdrop = ColorRect.new()
	_quiz_backdrop.color = Color(0.03, 0.08, 0.07, 0.9)
	_quiz_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quiz_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_quiz_backdrop.hide()
	_toast_layer.add_child(_quiz_backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quiz_backdrop.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 330)
	panel.add_theme_stylebox_override("panel", FieldTheme.panel(false, 14))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "哪一隻是食蛇龜？"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", FieldTheme.INK)
	box.add_child(title)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 10)
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(choices)
	var images := ["res://assets/eco/turtle_slider.png", "res://assets/eco/turtle_box.png", "res://assets/eco/turtle_sinensis.png"]
	var labels := ["A", "B", "C"]
	for index in range(3):
		var button := Button.new()
		button.text = labels[index]
		button.icon = load(images[index])
		button.expand_icon = true
		button.custom_minimum_size = Vector2(160, 190)
		button.add_theme_stylebox_override("normal", FieldTheme.panel(true, 8))
		button.add_theme_color_override("font_color", FieldTheme.PAPER)
		button.pressed.connect(answer_quiz.bind(index))
		choices.add_child(button)
	_quiz_feedback = Label.new()
	_quiz_feedback.text = "看殼的形狀和背上的線索"
	_quiz_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quiz_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quiz_feedback.add_theme_color_override("font_color", FieldTheme.MUTED)
	box.add_child(_quiz_feedback)

func _show_quiz() -> void:
	if _validated_station != STATION:
		return
	_quiz_feedback.text = Language.text("看殼的形狀和背上的線索")
	_quiz_backdrop.show()

func _build_reward_ui() -> void:
	_reward_card = PanelContainer.new()
	_reward_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_reward_card.custom_minimum_size = Vector2(420, 120)
	_reward_card.add_theme_stylebox_override("panel", FieldTheme.panel(false, 12))
	_reward_card.hide()
	_toast_layer.add_child(_reward_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_reward_card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = InventoryManager.get_item_icon(ITEM)
	icon.custom_minimum_size = Vector2(88, 88)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	var title := Label.new()
	title.text = Language.text("獲得 · 食蛇龜信物")
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", FieldTheme.INK)
	copy.add_child(title)
	_reward_description = Label.new()
	_reward_description.text = Language.text(InventoryManager.get_item_data(ITEM).description)
	_reward_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward_description.add_theme_color_override("font_color", FieldTheme.MUTED)
	copy.add_child(_reward_description)

func _refresh_task_ui() -> void:
	if not is_instance_valid(_task_panel):
		return
	var scene := get_tree().current_scene
	var active: bool = SaveGame.session_active and bool(QuestManager.flag("coco_rescued")) and str(QuestManager.flag("qr_task_station", "")) == STATION and not InventoryManager.has_item(ITEM)
	# 參賽版：看板掃描是到永安現場的延伸探索，只在嚮導帶到這一步時顯示，不搶主線
	active = active and str(AdventureGuide.info.get("title", "")) == "尋找食蛇龜看板"
	_task_panel.visible = active and scene != null and scene.get_node_or_null("Player") != null and not DialogueManager.is_active and not InventoryUI.is_open and not Finale.playing
	_layout_task_panel()

func _layout_task_panel() -> void:
	if not is_instance_valid(_task_panel):
		return
	var reserved := TouchControls.get_bottom_reserved_height()
	_task_panel.offset_left = -180
	_task_panel.offset_right = 180
	_task_panel.offset_top = -92 - reserved
	_task_panel.offset_bottom = -18 - reserved
	if is_instance_valid(_reward_card):
		var reward_top := 250.0 if TouchControls.enabled else 28.0
		_reward_card.offset_left = -210
		_reward_card.offset_right = 210
		_reward_card.offset_top = reward_top
		_reward_card.offset_bottom = reward_top + 120

func _show_unlock() -> void:
	_reward_description.text = Language.text(InventoryManager.get_item_data(ITEM).description)
	GameFeel.play_cue("reward")
	_status.text = Language.text("獲得 · 食蛇龜信物")
	_reward_card.show()
	_reward_card.modulate.a = 0.0
	_reward_card.scale = Vector2(0.92, 0.92)
	_reward_card.pivot_offset = _reward_card.size * 0.5
	var card_tween := create_tween()
	card_tween.tween_property(_reward_card, "modulate:a", 1.0, 0.18)
	card_tween.parallel().tween_property(_reward_card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK)
	card_tween.tween_interval(2.7)
	card_tween.tween_property(_reward_card, "modulate:a", 0.0, 0.25)
	card_tween.tween_callback(_reward_card.hide)
	var icon := TextureRect.new()
	icon.texture = InventoryManager.get_item_icon(ITEM)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.position = Vector2(-48, -48)
	icon.size = Vector2(96, 96)
	icon.pivot_offset = Vector2(48, 48)
	_toast_layer.add_child(icon)
	var tween := create_tween()
	tween.tween_property(icon, "scale", Vector2(1.25, 1.25), 0.24).set_trans(Tween.TRANS_BACK)
	tween.tween_interval(0.5)
	tween.tween_property(icon, "position", Vector2(get_viewport().get_visible_rect().size.x * 0.5 - 56, -get_viewport().get_visible_rect().size.y * 0.5 + 28), 0.5).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(icon, "scale", Vector2(0.45, 0.45), 0.5)
	tween.tween_callback(icon.queue_free)

## 掃描框是網頁元素，不會自動翻譯：安裝時依目前語言換字（長的先換）
const OVERLAY_TEXT := ["要開啟相機才能掃看板，也可以改用手機相機", "相機沒有回應，請改用手機相機掃看板 QR Code", "把 QR Code 放進框內，不用按快門",
	"靠近一點，讓看板亮一點再試一次", "掃描元件未載入，請改用手機相機", "掃描食蛇龜看板", "正在開啟相機…", "取消掃描"]

func _install_browser_scanner() -> void:
	JavaScriptBridge.eval("(function(){var e=document.getElementById('gaia-qr-overlay'); if(e) e.remove(); window.GaiaQR=undefined;})()", true)
	var code := """
(function(){
 if(window.GaiaQR) return;
	 let scanner=null, timer=null, openingTimer=null;
 function ensureOverlay(){
  let el=document.getElementById('gaia-qr-overlay'); if(el) return el;
  el=document.createElement('div'); el.id='gaia-qr-overlay';
  el.innerHTML='<div class="gaia-card"><div class="gaia-title">掃描食蛇龜看板</div><div id="gaia-qr-reader"></div><div class="gaia-help">把 QR Code 放進框內，不用按快門</div><div id="gaia-qr-message" role="status"></div><button id="gaia-qr-cancel">取消掃描</button></div>';
  document.body.appendChild(el); document.getElementById('gaia-qr-cancel').onclick=()=>window.GaiaQR.stop(true); return el;
 }
 window.GaiaQR={
  start:async function(){
   const el=ensureOverlay(); el.style.display='grid'; const msg=document.getElementById('gaia-qr-message'); msg.textContent='正在開啟相機…';
   if(typeof Html5Qrcode==='undefined'){ msg.textContent='掃描元件未載入，請改用手機相機'; window.gaiacraftQRError('camera_unavailable'); return; }
	   let openingExpired=false;
	   openingTimer=setTimeout(()=>{openingExpired=true;msg.textContent='相機沒有回應，請改用手機相機掃看板 QR Code';window.gaiacraftQRError('camera_denied')},8000);
	   try{ scanner=new Html5Qrcode('gaia-qr-reader'); await scanner.start({facingMode:'environment'},{fps:10,qrbox:{width:230,height:230}},t=>window.gaiacraftQRSuccess(t),()=>{}); clearTimeout(openingTimer); if(openingExpired){try{await scanner.stop()}catch(e){} return;} msg.textContent=''; timer=setTimeout(()=>{msg.textContent='靠近一點，讓看板亮一點再試一次';window.gaiacraftQRError('camera_timeout')},10000); }
	   catch(e){ clearTimeout(openingTimer); msg.textContent='要開啟相機才能掃看板，也可以改用手機相機'; window.gaiacraftQRError('camera_denied'); }
	  },
	  stop:async function(cancelled){ clearTimeout(openingTimer); clearTimeout(timer); if(scanner){try{await scanner.stop()}catch(e){} scanner.clear(); scanner=null;} const el=document.getElementById('gaia-qr-overlay'); if(el)el.style.display='none'; if(cancelled)window.gaiacraftQRCancel(); }
 };
})();
"""
	for zh in OVERLAY_TEXT:
		code = code.replace(zh, Language.text(zh))
	JavaScriptBridge.eval(code, true)
