extends "res://scenes/eco/EcoInteractable.gd"
## Rescue survives scene changes; reward is given once.
const PORTRAIT = preload("res://assets/characters/coco/portrait.png")
var _idle_time := 0.0

func _setup() -> void:
	interaction_name = "Coco"
	interaction_verb = "聊聊 · "

func _process(delta: float) -> void:
	super._process(delta)
	_idle_time = fmod(_idle_time + delta, 5.0)
	$Sprite2D.frame = 0 if _idle_time < 4.4 else (1 if _idle_time < 4.55 else (2 if _idle_time < 4.72 else 3))

func interact() -> void:
	if InventoryManager.has_item("Turtle_Blessing"):
		await DialogueManager.say("Coco 輕輕點頭。\n「我在這片山林等你。帶著祝福，到水位計看看吧！」", PORTRAIT)
		return
	if QuestManager.flag("coco_rescued"):
		await DialogueManager.say("Coco 伸長脖子，望向小鎮上面的校門口。\n「阿公在那裡等你。他有好多水底寮的老故事，去陪他坐一下吧！」\n（到永安現場時，也可以找步道旁的食蛇龜看板掃一掃。）", PORTRAIT)
		return
	await DialogueManager.say("「你好，我是 Coco，一隻食蛇龜。\n哎呀……腳邊卡住了一個廢棄罐子。」", PORTRAIT)
	var answer := await DialogueManager.choose("Coco 縮了縮腳，望向你。", ["幫 Coco 移開罐子", "等一下再回來"], PORTRAIT)
	if answer != 0:
		return
	QuestManager.set_flag("coco_rescued")
	QuestManager.set_flag("qr_task_station", "st05")
	GameFeel.play_cue("reward")
	var t := create_tween()
	t.tween_property($Sprite2D, "position:y", -28.0, 0.14).set_trans(Tween.TRANS_SINE)
	t.tween_property($Sprite2D, "position:y", -24.0, 0.24).set_trans(Tween.TRANS_SINE)
	await DialogueManager.say("「謝謝你！罐子卡了好久，你一來就幫我拿開了。」\n\n（你把罐子帶下山，沒有留在林子裡。）", PORTRAIT)
	await DialogueManager.say("「阿公在小鎮上面的校門口等你。他有好多水底寮的老故事——\n去陪他坐一下吧！」\n\n延伸探索：到永安現場，步道旁的食蛇龜看板可以用「掃描看板」掃 QR Code。", PORTRAIT)
