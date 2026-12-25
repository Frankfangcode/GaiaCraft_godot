extends "res://scenes/eco/EcoInteractable.gd"
## 步道口的巡守隊員：提示籠子的位置、講巡守隊在做什麼。

func interact() -> void:
	if QuestManager.stage < 4:
		await DialogueManager.say("巡守隊員：你是阿公找來幫忙的？\n我們是社區的食蛇龜巡守隊，茶園這幾條小路每個月都要走一遍，看有沒有人偷放籠子。")
	elif QuestManager.count("traps_removed") < 2:
		await DialogueManager.say("巡守隊員：今天早上我看到步道上有兩個可疑的籠子——一個在草地上，一個在上面靠近茶園的路邊。\n你去幫我拆掉，我這邊守著路口。")
	else:
		await DialogueManager.say("巡守隊員：兩個都拆了？好。\n這種事做一次沒用，要一直做。我們這幾年就是這樣守下來的。")
