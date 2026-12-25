extends "res://scenes/eco/EcoInteractable.gd"
## 水位計 — 讀水位、模擬不同水位（南邊水面下的沉沒村莊會跟著變清楚／變模糊）；
## 持「龜的祝福」可以潛下去看沉沒的碧山村（原本的傳送機制）。

const TODAY_PERCENT := 62   # 遊戲設定值，非即時資料

var _readout: PanelContainer
var _readout_layer: CanvasLayer

func _setup() -> void:
	interaction_name = "水位計"
	interaction_verb = "觀測 · "
	_readout_layer = CanvasLayer.new()
	_readout_layer.layer = 9
	add_child(_readout_layer)
	_readout = PanelContainer.new()
	_readout.set_script(preload("res://scripts/WaterGaugeReadout.gd"))
	_readout_layer.add_child(_readout)
	_readout.visible = false

func interact() -> void:
	_readout.visible = true
	var lines := "【翡翠水庫 水位計】\n觀測紀錄：約 %d%%（枯水期）
這是遊戲設定，非即時水庫資料。\n\n這座水庫供應大台北好幾百萬人每天用的自來水。" % TODAY_PERCENT
	if QuestManager.stage >= 5:
		await DialogueManager.say(lines)
		await _simulate()
		if not QuestManager.flag("water_read"):
			var ans := await DialogueManager.choose("小考：翡翠水庫的水，主要是給誰用的？", ["只給永安社區的人", "大台北地區好幾百萬人的自來水", "只用來養魚"])
			if ans == 1:
				await DialogueManager.say("○ 對！你家水龍頭流出來的水，很可能就是從這裡來的。所以這片水要保護好，永安才會是「水源保護區」。")
			else:
				await DialogueManager.say("× 是大台北地區好幾百萬人的自來水喔。所以這片水要保護好，永安才會是「水源保護區」。")
			QuestManager.set_flag("water_read", true)
			QuestManager.set_objective("記好了：今天水位約 62%。回去跟阿公報告")
	else:
		await DialogueManager.say(lines)
	await _dive_option()
	_readout.visible = false

## 水位模擬：改 QuestManager.water_level，TownMapScene 的 WaterTint 會把沉沒村莊蓋住或露出來
func _simulate() -> void:
	var pick := await DialogueManager.choose("試試看：把水位轉到——", ["豐水期 95%：颱風過後", "枯水期 62%：今天", "大旱 35%：好幾個月沒下雨", "不用了"])
	match pick:
		0:
			QuestManager.set_water_level("high")
			await DialogueManager.say("水位 95%：水滿滿的，台北不缺水；水面下的老村莊完全看不見了。\n（回到河岸上，看看水面。）")
		1:
			QuestManager.set_water_level("mid")
			await DialogueManager.say("水位 62%：水位偏低。從河岸往水裡看，隱隱約約看得到屋子的影子。\n再低一點，屋頂就會露出來。")
		2:
			QuestManager.set_water_level("low")
			await DialogueManager.say("水位 35%：老村莊的屋頂、電線桿都清清楚楚。\n阿公會很高興看到老家——可是台北要開始限水了。你希望水位高，還是低？")
		_:
			pass

func _dive_option() -> void:
	if not InventoryManager.has_item("Turtle_Blessing"):
		await DialogueManager.say("水位計上刻著奇特的符文。\n似乎需要某種特殊的氣息才能啟動……")
		return
	var go := await DialogueManager.choose("水位計感應到「龜的祝福」，符文亮了起來。\n要潛下去看沉沒的碧山村嗎？", ["潛下去", "先不要"])
	if go != 0:
		return
	await DialogueManager.say("銅製刻度泛起微光，Coco 的祝福輕輕包圍著你。\n\n跟著光，慢慢潛入水底。")
	_readout.visible = false
	SceneChanger.change_scene_with_dive(
		"res://scenes/main/WatermapScene.tscn",
		Vector2(576, 448))
