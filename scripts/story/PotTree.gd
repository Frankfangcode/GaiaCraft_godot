extends "res://scripts/story/StoryProp.gd"
## 古道旁掛著鍋子的老樹（魔神仔的傳說）：可以敲敲看。

const Sfx = preload("res://scripts/fx/Sfx.gd")

func _story() -> void:
	await DialogueManager.say(info_description)
	var pick := await DialogueManager.choose("要敲敲看嗎？", ["用力敲三下", "先不要"])
	if pick != 0:
		return
	for i in range(3):
		Sfx.play(self, Sfx.clang(), -6.0, 1.0 - i * 0.03)
		var art := get_node_or_null("Artwork") as Sprite2D
		if art:
			var tw := create_tween()
			tw.tween_property(art, "position:x", 2.0, 0.04)
			tw.tween_property(art, "position:x", -2.0, 0.06)
			tw.tween_property(art, "position:x", 0.0, 0.05)
		await get_tree().create_timer(0.36).timeout
	await DialogueManager.say("（鏘——鏘——鏘——）\n聲音在山谷裡傳得好遠。\n長輩說，小時候大家走山路，都怕走最後一個。")
