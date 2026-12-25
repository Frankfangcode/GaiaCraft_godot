extends Node
## 巡守隊任務狀態（旗標、計數、目前任務標題／目標）。純資料，UI 在 QuestHUD。

signal changed

const TOTAL_QUESTS := 6

var flags := {}
var stage := 0          # 0 未開始 … 7 全部完成（見 GrandpaNPC）
var quest_no := 0       # 目前第幾個任務（1..6）
var quest_title := ""
var objective := ""
var water_level := "mid"   # high / mid / low — 水位計模擬，TownMapScene 的 WaterTint 會跟著變

func flag(key: String, default = false):
	return flags.get(key, default)

func set_flag(key: String, value = true) -> void:
	flags[key] = value
	changed.emit()

func inc(key: String) -> int:
	flags[key] = int(flags.get(key, 0)) + 1
	changed.emit()
	return flags[key]

func count(key: String) -> int:
	return int(flags.get(key, 0))

func set_quest(no: int, title: String, obj: String) -> void:
	quest_no = no
	quest_title = title
	objective = obj
	changed.emit()

func set_objective(obj: String) -> void:
	objective = obj
	changed.emit()

func clear_quest() -> void:
	quest_no = 0
	quest_title = ""
	objective = ""
	changed.emit()

func set_water_level(level: String) -> void:
	water_level = level
	changed.emit()
