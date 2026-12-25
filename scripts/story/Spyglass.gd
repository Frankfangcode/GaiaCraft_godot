extends "res://scripts/story/StoryProp.gd"
## 觀景台的望遠鏡：鏡頭移到湖上的神龜島（舊稱大土虱），再聽阿公怎麼說。

const CameraTour = preload("res://scripts/fx/CameraTour.gd")
@export var focus_x := 4288.0
@export var focus_y := 576.0

func _story() -> void:
	var pages := info_description.split("\n", false)
	await DialogueManager.say("（你把眼睛湊上望遠鏡，慢慢轉向湖面。）")
	DialogueManager.set_speaker("")
	await CameraTour.look_at(self, _player, Vector2(focus_x, focus_y), "神龜島", "水庫蓄水以前，它是碧山村後面的山頭。")
	DialogueManager.set_speaker(info_title)
	await DialogueManager.say("\n".join(pages))
