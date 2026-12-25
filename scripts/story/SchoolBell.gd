extends "res://scripts/story/StoryProp.gd"
## 永安國小的鐘：敲一下，聽兩聲鐘響，再讀「最後一堂課」。

const Sfx = preload("res://scripts/fx/Sfx.gd")

func _story() -> void:
	Sfx.play(self, Sfx.bell(392.0), -7.0)
	var art := get_node_or_null("Artwork") as Sprite2D
	if art:
		var tw := create_tween()
		tw.tween_property(art, "rotation", 0.10, 0.12).set_trans(Tween.TRANS_SINE)
		tw.tween_property(art, "rotation", -0.08, 0.22).set_trans(Tween.TRANS_SINE)
		tw.tween_property(art, "rotation", 0.05, 0.22).set_trans(Tween.TRANS_SINE)
		tw.tween_property(art, "rotation", 0.0, 0.25).set_trans(Tween.TRANS_SINE)
	get_tree().create_timer(0.95).timeout.connect(func(): Sfx.play(self, Sfx.bell(392.0), -9.0))
	await DialogueManager.say("（噹——噹——）")
	await DialogueManager.say(info_description)
