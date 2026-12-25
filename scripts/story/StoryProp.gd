extends "res://scripts/MapPropInfo.gd"
## 支線互動點：讀完說明後，在「永安護照」蓋一個章。
## 地圖產生器（map-source/worldgen/compose.py）會把 stamp_id 寫進場景。

@export var stamp_id := ""

func request_interaction(player: CharacterBody2D) -> void:
	if _busy or DialogueManager.is_active or SceneChanger.is_transitioning or not Focus.reachable_from(player, self, player.global_position):
		return
	await perform()

## 實際的互動內容（測試會直接呼叫，跳過「走得到才算」的檢查）
func perform() -> void:
	_busy = true
	_prompt.visible = false
	DialogueManager.set_speaker(info_title)
	GameFeel.play_cue("open")
	await _story()
	DialogueManager.set_speaker("")
	_busy = false
	if not stamp_id.is_empty() and _earned():
		Passport.award(stamp_id)

## 子類別覆寫：演出內容（預設就是把說明念完）
func _story() -> void:
	await DialogueManager.say(info_description)

## 子類別覆寫：這次互動有沒有拿到章
func _earned() -> bool:
	return true
