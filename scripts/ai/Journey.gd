extends Node
## 2026 參賽版的旅程紀錄：記憶燈、問題簿、巡守相機的照片卡、約定與阿公的信。
## 獨立於 SaveGame（不改動既有存檔格式），網頁版存在 localStorage。

signal changed
signal lantern_lit(topic_id: String)

const KEY := "yongan.journey.v1"
const PATH := "user://journey.json"
const MAX_PHOTOS := 12
const MAX_QUESTIONS := 12
const MAX_HISTORY := 8

var lanterns: Dictionary = {}      # topic_id -> {"warm": bool}
var questions: Array = []          # 阿公答不出來、要帶回去問叔叔的問題
var photos: Array = []             # [{name, how, action, comment, link, kind, confidence, held, thumb}]
var chat_history: Array = []       # [{role: "player"/"grandpa", text}]
var warm_words := 0
var rude_words := 0
var camera_given := false
var chat_intro_seen := false
var promise := ""
var letter: Dictionary = {}        # {title, text, echo, offline}
var storage_enabled := true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--script" in OS.get_cmdline_args():
		storage_enabled = false
		return
	load_from_storage()

func reset() -> void:
	lanterns = {}
	questions = []
	photos = []
	chat_history = []
	warm_words = 0
	rude_words = 0
	camera_given = false
	chat_intro_seen = false
	promise = ""
	letter = {}
	_changed()

func lit_ids() -> Array:
	var out: Array = []
	for id in FieldMemory.ids():
		if lanterns.has(id):
			out.append(id)
	return out

func lit_count() -> int:
	return lit_ids().size()

func is_lit(id: String) -> bool:
	return lanterns.has(id)

## 回傳 true 表示這次是第一次點亮
func light(id: String, warm: bool) -> bool:
	if not id in FieldMemory.ids():
		return false
	if lanterns.has(id):
		if warm and not lanterns[id].get("warm", false):
			lanterns[id]["warm"] = true
			_changed()
		return false
	lanterns[id] = {"warm": warm}
	_changed()
	lantern_lit.emit(id)
	return true

func add_question(q: String) -> bool:
	var text := q.strip_edges().left(60)
	if text.is_empty() or questions.has(text) or questions.size() >= MAX_QUESTIONS:
		return false
	questions.append(text)
	_changed()
	return true

func add_photo(card: Dictionary) -> void:
	photos.push_front(card)
	if photos.size() > MAX_PHOTOS:
		photos.resize(MAX_PHOTOS)
	_changed()

func add_turn(role: String, text: String) -> void:
	chat_history.append({"role": role, "text": text.left(300)})
	while chat_history.size() > MAX_HISTORY:
		chat_history.pop_front()
	_changed()

func note_kindness(kindness: String) -> void:
	if kindness == "warm":
		warm_words += 1
	elif kindness == "rude":
		rude_words += 1
	_changed()

## 只算「拍了就放走」的照片；被抓住、還沒放回的不算
func photo_names() -> Array:
	var out: Array = []
	for p in photos:
		if not str(p.get("name", "")).is_empty() and not p.get("held", false):
			out.append(str(p.name))
	return out

func keepable_photo_count() -> int:
	var n := 0
	for p in photos:
		if not p.get("held", false):
			n += 1
	return n

func letter_unlocked() -> bool:
	return QuestManager.stage >= 7 or (lit_count() >= 3 and keepable_photo_count() >= 1)

## 傳給 AI 的旅程摘要（只給白名單欄位，不含照片本身）
func state_for_ai() -> Dictionary:
	return {
		"stage": QuestManager.stage,
		"traps_removed": QuestManager.count("traps_removed"),
		"slider_reported": QuestManager.flag("slider_reported"),
		"lanterns": lit_ids(),
		"photos": photo_names(),
		"questions": questions.duplicate(),
		"warm_words": warm_words,
		"rude_words": rude_words,
	}

func to_dict() -> Dictionary:
	return {"version": 1, "lanterns": lanterns, "questions": questions, "photos": photos,
		"chat_history": chat_history, "warm_words": warm_words, "rude_words": rude_words,
		"camera_given": camera_given, "chat_intro_seen": chat_intro_seen,
		"promise": promise, "letter": letter}

func from_dict(data) -> bool:
	if not data is Dictionary or data.get("version") != 1:
		return false
	lanterns = {}
	var raw_lanterns = data.get("lanterns", {})
	if raw_lanterns is Dictionary:
		for id in raw_lanterns:
			if id in FieldMemory.ids():
				lanterns[id] = {"warm": bool(raw_lanterns[id].get("warm", false)) if raw_lanterns[id] is Dictionary else false}
	questions = []
	for q in data.get("questions", []):
		if q is String and questions.size() < MAX_QUESTIONS:
			questions.append(q.left(60))
	photos = []
	for p in data.get("photos", []):
		if p is Dictionary and photos.size() < MAX_PHOTOS:
			photos.append(p)
	chat_history = []
	for h in data.get("chat_history", []):
		if h is Dictionary and h.get("role") in ["player", "grandpa"] and h.get("text") is String:
			chat_history.append({"role": h.role, "text": h.text.left(300)})
	warm_words = int(data.get("warm_words", 0))
	rude_words = int(data.get("rude_words", 0))
	camera_given = bool(data.get("camera_given", false))
	chat_intro_seen = bool(data.get("chat_intro_seen", false))
	promise = str(data.get("promise", "")).left(120)
	letter = data.get("letter", {}) if data.get("letter", {}) is Dictionary else {}
	return true

func load_from_storage() -> void:
	var text := ""
	if OS.has_feature("web"):
		var value = JavaScriptBridge.eval("try { localStorage.getItem('" + KEY + "') || ''; } catch(e) { ''; }", true)
		if value is String:
			text = value
	elif FileAccess.file_exists(PATH):
		text = FileAccess.get_file_as_string(PATH)
	if not text.is_empty():
		from_dict(JSON.parse_string(text))

func save() -> void:
	if not storage_enabled:
		return
	var encoded := JSON.stringify(to_dict())
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try { localStorage.setItem('" + KEY + "', " + JSON.stringify(encoded) + "); } catch(e) {}", true)
	else:
		var file := FileAccess.open(PATH, FileAccess.WRITE)
		if file:
			file.store_string(encoded)
			file.close()

func _changed() -> void:
	save()
	changed.emit()
