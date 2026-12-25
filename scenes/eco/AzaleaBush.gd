extends "res://scenes/eco/EcoInteractable.gd"
## 湖邊的杜鵑叢。任務 3：看葉子分辨烏來杜鵑，順便看開花了沒。

@export_enum("wulai_bloom", "wulai_bud", "broadleaf") var kind: String = "wulai_bloom"
@export var bush_id: String = "a1"
@export var sprite_scale := 0.24

func _setup() -> void:
	var d: Dictionary = EcoData.PLANTS[kind]
	$Sprite2D.texture = EcoData.tex(d["tex"])
	$Sprite2D.scale = Vector2(sprite_scale, sprite_scale)

func interact() -> void:
	var d: Dictionary = EcoData.PLANTS[kind]
	var card := EcoData.tex(d["tex"])
	var key := "azalea_done_" + bush_id
	if QuestManager.stage < 3:
		await DialogueManager.say("（一叢杜鵑。）\n" + d["look"], card)
		return
	if QuestManager.flag(key):
		await DialogueManager.say("【%s】（已檢查）\n%s\n\n%s" % [d["name"], d["look"], d["fact"]], card)
		return
	var ans := await DialogueManager.choose("（蹲下來看葉子）\n" + d["look"] + "\n\n這是烏來杜鵑嗎？", ["是烏來杜鵑", "不是"], card)
	var said_yes := ans == 0
	var correct := said_yes == bool(d["is_target"])
	QuestManager.set_flag(key, true)
	var n := QuestManager.inc("azalea_checked")
	if correct:
		QuestManager.inc("azalea_correct")
	if d["is_target"] and d["bloom"]:
		QuestManager.set_flag("azalea_bloom_seen", true)
	await DialogueManager.say(("○ " if correct else "× ") + (d["yes_msg"] if said_yes else d["no_msg"]) + "\n\n【%s】%s" % [d["name"], d["fact"]], card)
	if QuestManager.stage == 3:
		if n >= 4:
			QuestManager.set_objective("4 叢都看過了。回去告訴阿公：烏來杜鵑開了沒？")
		else:
			QuestManager.set_objective("沿著東邊湖岸的草地檢查杜鵑叢（%d/4），看烏來杜鵑開了沒" % n)
