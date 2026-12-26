extends SceneTree
## 名牌：短名字之後接長名字，牌子要照新名字量高度，不能蓋住第一行字。
## 影子：主角腳下只能看到一個影子（素材本身就畫了影子，程式畫的要疊在同一個位置）。

var fails := 0

func check(ok: bool, what: String) -> void:
	print("  %s   %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)
	var dm := root.get_node("DialogueManager")
	var tag: Label = dm._speaker
	for size in [Vector2i(640, 480), Vector2i(1280, 720), Vector2i(874, 480), Vector2i(390, 844)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		for pair in [["阿公", "學校坡道的馬賽克牆"], ["龜", "《水底寮的約定》製作團隊與所有幫忙的鄉親"], ["學校坡道的馬賽克牆", "阿公"]]:
			for speaker in pair:
				dm.set_speaker(speaker)
				dm.show_dialogue("第一行字要看得到。\n第二行也是。")
				await process_frame
				await process_frame
				var one_line: float = tag.get_theme_font("font").get_height(13) + tag.get_theme_stylebox("normal").get_minimum_size().y
				check(tag.size.y <= one_line * maxf(1.0, tag.get_line_count()) + 6.0, "%s %s：名牌高 %.0f（%d 行）" % [size, speaker, tag.size.y, tag.get_line_count()])
				check(tag.position.y + tag.size.y <= dm._label.position.y + 1.0, "%s %s：名牌沒有蓋住第一行" % [size, speaker])
				check(tag.position.x + tag.size.x <= dm._panel.size.x, "%s %s：名牌沒有超出對話框" % [size, speaker])
	dm.set_speaker("")
	var player: Node2D = load("res://scenes/player/Player.tscn").instantiate()
	root.add_child(player)
	await process_frame
	var sprite: Sprite2D = player.get_node("Sprite2D")
	var frame_h := sprite.texture.get_height() / float(sprite.vframes)
	var image := sprite.texture.get_image()
	if image.is_compressed():
		image.decompress()
	var baked := 0
	for y in int(frame_h):
		for x in int(sprite.texture.get_width() / float(sprite.hframes)):
			var a := image.get_pixel(x, y).a
			if a > 0.02 and a < 0.98:
				baked = maxi(baked, y)
	var baked_y := sprite.position.y + (baked + 0.5 - frame_h * 0.5) * sprite.scale.y
	var drawn: Vector2 = player.get_node("Shadow")._foot
	check(absf(drawn.y - baked_y) <= 5.0, "兩個影子疊在一起（素材 %.1f，程式 %.1f）" % [baked_y, drawn.y])
	print("== 結果：%s" % ("全部通過" if fails == 0 else "%d 項失敗" % fails))
	quit(0 if fails == 0 else 1)
