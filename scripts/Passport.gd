extends Node
## 永安護照：把整趟旅程做過的事變成一枚一枚的章。
## 章不另外存檔——直接掛在 QuestManager.flags（"stamp_<id>"），所以沿用 SaveGame 的格式。
## 有些章是「做到某件事就算」（derived），由既有的任務／旅程狀態推得，不必另外發。

signal stamped(id: String)
signal changed

const AXES := [
	{"id": "eco", "name": "生態保育", "color": "397f73"},
	{"id": "history", "name": "遷村史", "color": "5a6f9c"},
	{"id": "tea", "name": "茶金歲月", "color": "8a6a2f"},
	{"id": "faith", "name": "地景與信仰", "color": "a4553f"},
	{"id": "action", "name": "行動與創生", "color": "6b5a8e"},
]

## parts：要集滿幾個小項目才算（例如三個土地公）
const STAMPS := [
	{"id": "coco", "axis": "eco", "name": "幫 Coco 脫困", "hint": "幫 Coco 移開卡住腳的罐子"},
	{"id": "turtle_count", "axis": "eco", "name": "柴棺龜點名", "hint": "到直潭的河岸幫柴棺龜點名，回報阿公"},
	{"id": "slider", "axis": "eco", "name": "紅耳龜通報", "hint": "看到外來種，拍照、記位置、通報"},
	{"id": "azalea", "axis": "eco", "name": "烏來杜鵑開了沒", "hint": "沿著永安景觀步道看看烏來杜鵑"},
	{"id": "traps", "axis": "eco", "name": "拆除捕獸籠", "hint": "把八卦茶園小路上的兩個籠子拆掉"},
	{"id": "badge", "axis": "eco", "name": "巡守隊臂章", "hint": "完成阿公交代的全部巡守"},
	{"id": "plants", "axis": "eco", "name": "步道三株植物", "hint": "茶樹在八卦茶園；姑婆芋和筆筒樹在永安景觀步道",
		"parts": ["plant_tea", "plant_taro", "plant_fern"]},
	{"id": "bus_sign", "axis": "history", "name": "水底寮站", "hint": "往山上走到北宜公路，看看那塊沒改名的站牌"},
	{"id": "school_bell", "axis": "history", "name": "最後一堂課", "hint": "敲一敲永安國小的鐘"},
	{"id": "year_steles", "axis": "history", "name": "三塊年代石碑", "hint": "在千島湖觀景臺，照時間順序摸過三塊石碑"},
	{"id": "turtle_island", "axis": "history", "name": "神龜島", "hint": "用土虱頭觀景臺的望遠鏡，看看水庫大彎裡的山頭"},
	{"id": "sunken_view", "axis": "history", "name": "失落的村莊", "hint": "到直潭的河岸，看看水面下的老屋"},
	{"id": "ferry", "axis": "history", "name": "清明的接駁船", "hint": "跟棧橋上的船長聊聊"},
	{"id": "underwater", "axis": "history", "name": "水下的記憶", "hint": "潛到碧山村，讀黑板和族譜"},
	{"id": "tea_factory", "axis": "tea", "name": "老茶廠", "hint": "從直潭往山上走，彎道旁有一間老廠房"},
	{"id": "orange_grove", "axis": "tea", "name": "米、橘子、茶", "hint": "看看橘子園旁的木牌"},
	{"id": "tea_quiz", "axis": "tea", "name": "茶農阿嬤的考題", "hint": "到八卦茶園找阿嬤，答對她的問題"},
	{"id": "farmstead", "axis": "tea", "name": "茶農老厝", "hint": "看看八卦茶園旁曬茶的老厝"},
	{"id": "tea_can", "axis": "tea", "name": "鐵茶罐回家", "hint": "把水底老屋的鐵茶罐帶回給阿公"},
	{"id": "tudigong", "axis": "faith", "name": "三個土地公", "hint": "庄裡有三個土地公，沒有大小之分——都去拜一下",
		"parts": ["tudigong_plaza", "tudigong_hill", "tudigong_lake"]},
	{"id": "pot_tree", "axis": "faith", "name": "魔神仔的鍋子", "hint": "古道旁有一棵掛著鍋子的老樹"},
	{"id": "trail_sign", "axis": "faith", "name": "淡蘭古道", "hint": "水底寮站旁邊，讀一讀古道入口的木牌"},
	{"id": "green_fire", "axis": "faith", "name": "綠火與紅火", "hint": "天黑以後，到馬路上走一走"},
	{"id": "water_gauge", "axis": "faith", "name": "讀水位", "hint": "到棧橋盡頭讀水位計"},
	{"id": "lanterns", "axis": "faith", "name": "六盞記憶燈", "hint": "陪阿公坐一下，點亮全部的記憶燈"},
	{"id": "photo", "axis": "action", "name": "只帶走照片", "hint": "用巡守相機拍一張放走的生物"},
	{"id": "questions", "axis": "action", "name": "問題簿", "hint": "問一個連阿公都不知道的問題"},
	{"id": "next_step", "axis": "action", "name": "永安的下一步", "hint": "跟社區理事長聊聊，選一件先做的事"},
	{"id": "promise", "axis": "action", "name": "水底寮的約定", "hint": "和阿公寫下約定，收下他的信"},
]

## 印章上的兩個字（英文介面改用名稱的字首，所以不進翻譯表）
const SEALS := {
	"coco": "龜友", "turtle_count": "點名", "slider": "通報", "azalea": "杜鵑", "traps": "拆籠", "badge": "臂章", "plants": "草木",  # i18n-skip
	"bus_sign": "站牌", "school_bell": "鐘聲", "year_steles": "年碑", "turtle_island": "龜島", "sunken_view": "沉村", "ferry": "渡船", "underwater": "水底",  # i18n-skip
	"tea_factory": "茶廠", "orange_grove": "橘園", "tea_quiz": "茶考", "farmstead": "曬茶", "tea_can": "茶罐",  # i18n-skip
	"tudigong": "福德", "pot_tree": "敲鍋", "trail_sign": "古道", "green_fire": "火光", "water_gauge": "水位", "lanterns": "記憶",  # i18n-skip
	"photo": "相片", "questions": "提問", "next_step": "起步", "promise": "約定",  # i18n-skip
}

var _by_id := {}
var _timer := 0.0
var _layer: CanvasLayer
var _toast_queue: Array = []
var _toast_busy := false
var toasts_enabled := true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for s in STAMPS:
		_by_id[s.id] = s
	_layer = CanvasLayer.new()
	_layer.layer = 12
	add_child(_layer)

func stamp(id: String) -> Dictionary:
	return _by_id.get(id, {})

func total() -> int:
	return STAMPS.size()

func count() -> int:
	var n := 0
	for s in STAMPS:
		if has(s.id):
			n += 1
	return n

func axis_count(axis: String) -> Vector2i:
	var got := 0
	var all := 0
	for s in STAMPS:
		if s.axis == axis:
			all += 1
			if has(s.id):
				got += 1
	return Vector2i(got, all)

## 小項目（parts）集了幾個
func parts_done(id: String) -> int:
	var n := 0
	for p in stamp(id).get("parts", []):
		if QuestManager.flag("stamp_" + p):
			n += 1
	return n

func has(id: String) -> bool:
	if QuestManager.flag("stamp_" + id):
		return true
	return _derived(id)

func _derived(id: String) -> bool:
	var s: Dictionary = stamp(id)
	if s.has("parts"):
		return parts_done(id) >= s.parts.size()
	match id:
		"coco": return QuestManager.flag("coco_rescued")
		"turtle_count": return QuestManager.stage >= 2
		"slider": return QuestManager.flag("slider_reported")
		"azalea": return QuestManager.stage >= 4
		"traps": return QuestManager.count("traps_removed") >= 2
		"badge": return QuestManager.stage >= 7
		"sunken_view": return QuestManager.flag("seen_sunken_village")
		"underwater": return QuestManager.flag("read_Memory_Blackboard") and QuestManager.flag("read_Memory_Genealogy")
		"tea_can": return QuestManager.flag("hometown_returned")
		"water_gauge": return QuestManager.flag("water_read")
		"lanterns": return Journey.lit_count() >= 6
		"photo": return Journey.keepable_photo_count() >= 1
		"questions": return Journey.questions.size() >= 1
		"promise": return not Journey.letter.is_empty()
	return false

## 直接蓋章（支線互動點、NPC 對話用）。小項目也走這裡。
func award(id: String) -> void:
	if QuestManager.flag("stamp_" + id):
		return
	var parent := _parent_of(id)
	var parent_had := not parent.is_empty() and has(parent)
	QuestManager.set_flag("stamp_" + id, true)
	if _by_id.has(id):
		QuestManager.set_flag("stamp_seen_" + id, true)
		_announce(id)
	elif not parent.is_empty():
		if has(parent) and not parent_had:
			QuestManager.set_flag("stamp_seen_" + parent, true)
			_announce(parent)
		else:
			_toast_part(parent)
	changed.emit()

func _parent_of(part: String) -> String:
	for s in STAMPS:
		if part in s.get("parts", []):
			return s.id
	return ""

func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.5:
		return
	_timer = 0.0
	if not SaveGame.session_active or DialogueManager.is_active or SceneChanger.is_transitioning:
		return
	# 由既有任務狀態推得的章：第一次成立時補一個提示
	for s in STAMPS:
		if not QuestManager.flag("stamp_seen_" + s.id) and has(s.id):
			QuestManager.set_flag("stamp_seen_" + s.id, true)
			_announce(s.id)
			changed.emit()
			return

func _announce(id: String) -> void:
	stamped.emit(id)
	if not toasts_enabled:
		return
	var s: Dictionary = stamp(id)
	_toast_queue.append({"title": "永安護照 · 蓋章", "text": s.get("name", id), "axis": s.get("axis", "eco"), "seal": seal_text(id)})
	_next_toast()

func _toast_part(parent: String) -> void:
	if not toasts_enabled:
		return
	var s: Dictionary = stamp(parent)
	_toast_queue.append({"title": "永安護照", "text": "%s（%d/%d）" % [s.name, parts_done(parent), s.parts.size()], "axis": s.axis, "seal": seal_text(parent)})
	_next_toast()

func seal_text(id: String) -> String:
	if Language.locale != "en":
		return SEALS.get(id, "")
	var out := ""
	for word in Language.text(stamp(id).get("name", id)).split(" ", false):
		if out.length() < 2 and word[0].to_upper() != word[0].to_lower() and not word.to_lower() in ["the", "a", "of", "and"]:
			out += word[0].to_upper()
	return out

func axis_color(axis: String) -> Color:
	for a in AXES:
		if a.id == axis:
			return Color(a.color)
	return Color("397f73")

func _next_toast() -> void:
	if _toast_busy or _toast_queue.is_empty():
		return
	_toast_busy = true
	while DialogueManager.is_active or SceneChanger.is_transitioning or Finale.playing:
		await get_tree().create_timer(0.2).timeout
	var item: Dictionary = _toast_queue.pop_front()
	var FieldTheme := preload("res://scripts/FieldTheme.gd")
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := FieldTheme.panel(false, 10)
	style.border_color = axis_color(item.axis)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var seal := preload("res://scripts/ui/StampSeal.gd").new()
	seal.custom_minimum_size = Vector2(38, 38)
	seal.color = axis_color(item.axis)
	seal.label = item.seal
	row.add_child(seal)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	row.add_child(box)
	var small := Label.new()
	small.text = Language.text(item.title)
	small.add_theme_font_size_override("font_size", 11)
	small.add_theme_color_override("font_color", FieldTheme.MUTED)
	box.add_child(small)
	var big := Label.new()
	big.text = Language.text(item.text)
	big.add_theme_font_size_override("font_size", 15)
	big.add_theme_color_override("font_color", FieldTheme.INK)
	box.add_child(big)
	_layer.add_child(panel)
	panel.reset_size()
	var vp := get_viewport().get_visible_rect().size
	var x := (vp.x - panel.size.x) * 0.5
	# 桌機放在畫面下方（上面有任務欄）；手機下方是方向鍵，改放在上緣按鈕的下面
	var y := vp.y * 0.22 if TouchControls.enabled else vp.y - panel.size.y - 58.0
	panel.position = Vector2(x, y + 26.0)
	panel.modulate.a = 0.0
	GameFeel.play_cue("reward")
	var tw := create_tween()
	tw.tween_property(panel, "position:y", y, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.1)
	tw.tween_property(panel, "modulate:a", 0.0, 0.4)
	await tw.finished
	panel.queue_free()
	_toast_busy = false
	_next_toast()
