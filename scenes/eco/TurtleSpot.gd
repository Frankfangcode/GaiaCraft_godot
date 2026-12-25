extends "res://scenes/eco/EcoInteractable.gd"
## 海灘上曬太陽的烏龜。任務 1：看圖鑑卡辨認是不是柴棺龜；任務 2：紅耳龜通報。

@export_enum("mutica", "sinensis", "slider", "box") var species: String = "mutica"
@export var spot_id: String = "t1"
@export var sprite_scale := 0.16

func _setup() -> void:
	var d: Dictionary = EcoData.SPECIES[species]
	$Sprite2D.texture = EcoData.tex(d["tex"])
	$Sprite2D.scale = Vector2(sprite_scale, sprite_scale)
	if randf() < 0.5:
		$Sprite2D.flip_h = true

func interact() -> void:
	var d: Dictionary = EcoData.SPECIES[species]
	var card := EcoData.tex(d["tex"])
	var key := "turtle_done_" + spot_id
	if QuestManager.stage < 1:
		await DialogueManager.say("（一隻烏龜在曬太陽。）\n" + d["look"] + "\n\n（先去找阿公領巡守任務，才能登記。）", card)
		return
	if QuestManager.flag(key):
		await DialogueManager.say("【%s】（已登記）\n%s\n\n%s" % [d["name"], d["look"], d["fact"]], card)
		if species == "slider":
			await _slider_report(card)
		return
	# 任務 1：辨認
	var ans := await DialogueManager.choose("（仔細看看這隻烏龜）\n" + d["look"] + "\n\n這是柴棺龜嗎？", ["是柴棺龜！", "不是"], card)
	var said_yes := ans == 0
	var correct := said_yes == bool(d["is_target"])
	QuestManager.set_flag(key, true)
	var n := QuestManager.inc("turtles_checked")
	if d["is_target"]:
		QuestManager.inc("mutica_count")
	if correct:
		QuestManager.inc("turtle_correct")
	await DialogueManager.say(("○ " if correct else "× ") + (d["yes_msg"] if said_yes else d["no_msg"]) + "\n\n【%s】%s" % [d["name"], d["fact"]], card)
	if QuestManager.stage == 1:
		if n >= 5:
			QuestManager.set_objective("5 隻都看過了！回去跟阿公報告：今天有幾隻柴棺龜？")
		else:
			QuestManager.set_objective("沿著直潭的河岸檢查烏龜（%d/5），回報柴棺龜的數量" % n)
	if species == "slider":
		await _slider_report(card)

## 任務 2：看到外來種紅耳龜該怎麼做
func _slider_report(card: Texture2D) -> void:
	if QuestManager.stage != 2 or QuestManager.flag("slider_reported"):
		return
	var ans := await DialogueManager.choose("這隻紅耳龜是外來種，不應該出現在這裡。\n身為巡守隊員，你會怎麼做？",
		["抓起來帶回家養", "沒關係，放著就好", "拍照、記下位置，回報巡守隊"], card)
	if ans == 2:
		await DialogueManager.say("○ 對！拍照記錄、通報巡守隊，讓大人來處理。\n\n外來種不是牠的錯——是有人把寵物「放生」到野外。所以，養了就要負責養到底，不要放生。", card)
	elif ans == 0:
		await DialogueManager.say("× 野外的動物不要隨便抓回家喔。而且如果養不下去，又會有人把牠放生……\n\n巡守隊的做法是：拍照、記下位置，回報給大人處理。", card)
	else:
		await DialogueManager.say("× 放著不管的話，紅耳龜會跟柴棺龜、斑龜搶食物和曬太陽的地方。\n\n巡守隊的做法是：拍照、記下位置，回報給大人處理。", card)
	QuestManager.set_flag("slider_reported", true)
	QuestManager.set_objective("已經記錄紅耳龜的位置了，回去告訴阿公")
