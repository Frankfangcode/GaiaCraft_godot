extends "res://scenes/eco/EcoInteractable.gd"
## 步道上的捕獸籠。任務 4：拆除（撿起來），回報阿公。

func _setup() -> void:
	if QuestManager.flag("trap_removed_" + str(name)):
		queue_free()

func interact() -> void:
	if QuestManager.stage < 4:
		await DialogueManager.say("（草叢裡有一個鐵籠子，裡面放了餌。）\n\n看起來是抓動物用的……先去問阿公怎麼辦。")
		return
	if QuestManager.flag("trap_removed_" + str(name)):
		return
	QuestManager.set_flag("trap_removed_" + str(name))
	var n := QuestManager.inc("traps_removed")
	InventoryManager.add_item("Trap_Cage")
	await DialogueManager.say("（把籠子的門卡住、拆掉機關，整個收起來。）\n\n拆除捕獸籠 %d/2。\n\n這種籠子是專門抓食蛇龜的。一隻食蛇龜在黑市可以賣很多錢，所以才有人偷偷來放籠子。" % n)
	if QuestManager.stage == 4:
		if n >= 2:
			QuestManager.set_objective("兩個籠子都拆了。回去跟阿公回報")
		else:
			QuestManager.set_objective("茶園的小路上還有捕獸籠（%d/2），找出來拆掉" % n)
	queue_free()
