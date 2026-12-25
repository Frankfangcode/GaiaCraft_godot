extends "res://scripts/story/StoryProp.gd"
## 觀景台的三塊年代石碑：要照 1979 → 1987 → 1998 的順序摸，才會一塊一塊亮起來。
## 進度放在 QuestManager 的旗標 stele_step（0..3），存檔會跟著走。

const ORDER := [1979, 1987, 1998]
const Sfx = preload("res://scripts/fx/Sfx.gd")
@export var year := 1979
var _glow := 0.0

func _ready() -> void:
	super._ready()
	QuestManager.changed.connect(_refresh)
	_refresh()

func _lit() -> bool:
	return ORDER.find(year) < QuestManager.count("stele_step")

func _refresh() -> void:
	var art := get_node_or_null("Artwork") as Sprite2D
	if art:
		art.self_modulate = Color(1.18, 1.14, 0.92) if _lit() else Color.WHITE

func _story() -> void:
	await DialogueManager.say(info_description)
	var step := QuestManager.count("stele_step")
	if step >= ORDER.size():
		await DialogueManager.say("三塊石碑都亮著。從動工到廢村，十九年。")
		return
	if year == ORDER[step]:
		QuestManager.set_flag("stele_step", step + 1)
		Sfx.play(self, Sfx.bell(523.25 + step * 130.0, 1.2), -12.0)
		if step + 1 >= ORDER.size():
			await DialogueManager.say("三塊石碑依序亮起。\n從動工到廢村，十九年。")
			Passport.award("year_steles")
		else:
			await DialogueManager.say("石碑微微亮了起來。")
	else:
		QuestManager.set_flag("stele_step", 0)
		await DialogueManager.say("石碑沒有反應，亮著的也暗了下去。\n也許……要照時間的順序。")

func _earned() -> bool:
	return false
