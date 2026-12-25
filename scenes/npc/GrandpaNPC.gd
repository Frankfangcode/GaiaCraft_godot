extends "res://scenes/eco/EcoInteractable.gd"
## 阿公 — 社區巡守隊的老隊長。派「巡守隊任務」給玩家（生態教育關卡），也保留原本的老家故事。
## 任務進度存在 QuestManager.stage：
##   0 未開始 → 1 柴棺龜點名 → 2 紅耳龜通報 → 3 烏來杜鵑開了沒 → 4 拆捕獸籠 → 5 讀水位 → 6 巡守日誌問答 → 7 完成

func _setup() -> void:
	interaction_name = "阿公"
	interaction_verb = "聊聊 · "

func interact() -> void:
	# 選單隨旅程長出來：巡守 → 記憶燈 → 巡守相機 → 水底寮的約定
	# 巡守任務進行中（1–6）時「巡守隊的任務」排第一；其他時候「陪阿公坐一下」排第一
	var entries: Array = []
	var patrolling := QuestManager.stage >= 1 and QuestManager.stage <= 6
	if patrolling:
		entries.append(["巡守隊的任務", _patrol])
	entries.append(["陪阿公坐一下（記憶燈 %d/6）" % Journey.lit_count(), _memory])
	if Journey.camera_given:
		entries.append(["巡守相機：拍給阿公看（%d 張）" % Journey.photos.size(), _camera])
	if Journey.letter_unlocked():
		entries.append(["再讀一次阿公的信" if not Journey.letter.is_empty() else "寫下我們的約定", _promise])
	if not patrolling:
		entries.append(["巡守隊的任務", _patrol])
	entries.append(["聽阿公講老家的事", _hometown])
	entries.append(["先不用", Callable()])
	var labels: Array = entries.map(func(e): return e[0])
	var prompt := "阿公：阿安啊，你來了。今天要做什麼？" if QuestManager.stage == 0 and Journey.lit_count() == 0 else "阿公：阿安啊，今天要做什麼？"
	var pick := await DialogueManager.choose(prompt, labels)
	var action: Callable = entries[pick][1]
	if action.is_valid():
		await action.call()

# ---------------- 第二章：記憶燈（AI 對話） ----------------
func _memory() -> void:
	if not Journey.chat_intro_seen:
		await DialogueManager.say("阿公：阿公老了。記憶就像那座水庫，水太滿的時候，舊的事情就沉到水底下去。")
		await DialogueManager.say("阿公：可是你問得溫柔，阿公就想得起來。想起一段，就像點亮一盞燈——\n水底寮有六盞記憶燈，看你能點亮幾盞。")
		await DialogueManager.say("阿公：這些故事，很多是庄裡一位叔叔講給年輕人聽的。\n想知道什麼，就直接打字問阿公。阿公答不出來的，我們記進「問題簿」，下次帶去問叔叔。")
		Journey.chat_intro_seen = true
		Journey.save()
	GrandpaChat.open()
	await GrandpaChat.closed
	if not Journey.camera_given and Journey.lit_count() >= 2:
		await _give_camera(true)
	await _hint_letter()

# ---------------- 第一章：巡守相機（AI 看照片） ----------------
func _give_camera(offer_now: bool) -> void:
	await DialogueManager.say("阿公：來，這台老相機給你。這是巡守隊的「巡守相機」。")
	await DialogueManager.say("阿公：巡守隊看到動物，不抓、不帶走，只拍照、記下來。\n你回到自己住的地方，看到小動物、花草，也這樣做——拍回來給阿公看，阿公幫你認。")
	Journey.camera_given = true
	Journey.save()
	InventoryManager.add_item("Patrol_Camera")
	await DialogueManager.say("【獲得：巡守相機】\n跟阿公說話時，選「巡守相機」就能上傳你在真實世界拍的照片。")
	if offer_now:
		var pick := await DialogueManager.choose("阿公：現在就拍一張給阿公看嗎？", ["好，現在拍", "等一下再拍"])
		if pick == 0:
			await _camera()

func _camera() -> void:
	var before := Journey.photos.size()
	PhotoJournal.open()
	await PhotoJournal.closed
	if Journey.photos.size() > before and Journey.photos[0].get("held", false):
		await DialogueManager.say("阿公：牠被抓著，心裡一定很害怕。\n先把牠放回原來的地方，再拍一張牠自由的樣子給阿公看，好不好？")
	elif Journey.photos.size() > before and not QuestManager.flag("first_photo_talk"):
		QuestManager.set_flag("first_photo_talk")
		var photo_name: String = str(Journey.photos[0].get("name", "")) if not Journey.photos.is_empty() else ""
		await DialogueManager.say("阿公：你拍的「%s」，阿公收進巡守日誌了。\n沒有把牠帶走，只帶回照片和故事。這就是巡守隊。" % photo_name)
	await _hint_letter()

# ---------------- 終章：水底寮的約定（AI 寫信） ----------------
func _hint_letter() -> void:
	if Journey.letter_unlocked() and Journey.letter.is_empty() and not QuestManager.flag("letter_hinted"):
		QuestManager.set_flag("letter_hinted")
		await DialogueManager.say("阿公：……阿安，等你準備好了，跟阿公做一個約定好不好？\n（跟阿公說話時，多了「寫下我們的約定」）")

func _promise() -> void:
	var had_letter := not Journey.letter.is_empty()
	EndingLetter.open()
	await EndingLetter.closed
	if not had_letter and not Journey.letter.is_empty() and not QuestManager.flag("ending_seen"):
		QuestManager.set_flag("ending_seen")
		await DialogueManager.say("阿公：信收好。阿公寫字慢，可是每個字都是真心的。")
		await DialogueManager.say("阿公：明天太陽出來，烏龜又會出來曬太陽；春天到了，杜鵑又會開。\n水底寮沉在水下，可是有人記得，它就不會不見。謝謝你，阿安。")
		await Finale.play()

# ---------------- 巡守隊任務 ----------------
func _patrol() -> void:
	match QuestManager.stage:
		0:
			await DialogueManager.say("阿公：阿公今天腳不太舒服，走不動。\n巡守隊的例行工作，今天換你當一天的「小小巡守隊員」，幫阿公跑一趟好不好？")
			await DialogueManager.say("阿公：第一件事——去學校前面的河岸，數一數今天出來曬太陽的「柴棺龜」有幾隻。")
			await DialogueManager.say("阿公：記住，柴棺龜的記號是：眼睛後面「一條」粗粗的黃線、殼扁扁的。\n別的烏龜也會混在裡面，要看清楚喔。河岸上總共有 5 隻，每隻都要看。")
			QuestManager.stage = 1
			QuestManager.set_quest(1, "柴棺龜點名", "沿著直潭的河岸檢查 5 隻烏龜（0/5），數數看有幾隻柴棺龜")
		1:
			if QuestManager.count("turtles_checked") < 5:
				await DialogueManager.say("阿公：河岸上有 5 隻烏龜，每隻都要走過去看（目前 %d/5）。\n記號是：一條粗黃線、扁扁的殼。" % QuestManager.count("turtles_checked"))
				return
			var real := QuestManager.count("mutica_count")
			var opts := ["%d 隻" % (real - 1), "%d 隻" % real, "%d 隻" % (real + 1)]
			var ans := await DialogueManager.choose("阿公：都看過了？那今天有幾隻柴棺龜？", opts)
			if ans == 1:
				await DialogueManager.say("阿公：對，%d 隻！你眼睛很利。\n巡守隊每次巡查都要記下數量，這樣一年比一年，才知道牠們是變多還是變少。" % real)
			else:
				await DialogueManager.say("阿公：嗯……阿公算過，今天應該是 %d 隻。沒關係，記住：一條粗黃線＋扁殼才是柴棺龜，斑龜是很多條細紋，紅耳龜有紅耳朵。" % real)
			await DialogueManager.say("阿公：你剛剛有沒有看到一隻「紅耳朵」的？那是紅耳龜，外來種，不是我們這裡的。\n第二件事：回去找到牠，用巡守隊的方法處理。")
			QuestManager.stage = 2
			QuestManager.set_quest(2, "紅耳龜通報", "回到河岸找到紅耳龜，選出巡守隊該做的事")
		2:
			if not QuestManager.flag("slider_reported"):
				await DialogueManager.say("阿公：紅耳龜還在河岸上。想想看，巡守隊員看到外來種應該怎麼做？")
				return
			await DialogueManager.say("阿公：拍照、記位置、通報——這就是巡守隊的做法。\n以前很多人以為「放生」是做好事，其實把寵物龜放到野外，是害了牠、也害了本來住在這裡的龜。")
			if not Journey.camera_given:
				await _give_camera(false)
			await DialogueManager.say("阿公：第三件事，是花的事。\n沿著水庫往西走，到塗潭有一條「永安景觀步道」，旁邊我們種了幾叢「烏來杜鵑」。你去看看開了沒有。")
			await DialogueManager.say("阿公：烏來杜鵑的葉子「細細長長」像柳葉；旁邊還有公園那種寬葉子的杜鵑，別認錯了。草地上總共 4 叢，每叢都看一下。")
			QuestManager.stage = 3
			QuestManager.set_quest(3, "烏來杜鵑開了沒", "到塗潭的永安景觀步道檢查 4 叢杜鵑（0/4），找出烏來杜鵑並看看開花了沒")
		3:
			if QuestManager.count("azalea_checked") < 4:
				await DialogueManager.say("阿公：步道旁邊有 4 叢杜鵑（目前 %d/4）。葉子細長的才是烏來杜鵑。" % QuestManager.count("azalea_checked"))
				return
			var ans := await DialogueManager.choose("阿公：烏來杜鵑開了沒？", ["兩叢都開了", "一叢開了，另一叢還是花苞", "都還沒開"])
			if ans == 1:
				await DialogueManager.say("阿公：對，一叢開了、一叢還在等。春天到了。")
			else:
				await DialogueManager.say("阿公：阿公早上遠遠看，是一叢開了、一叢還是花苞。同一條溪邊的花，也不一定同時開。")
			await DialogueManager.say("阿公：你知道嗎？烏來杜鵑本來就長在北勢溪邊。水庫蓋好、水淹上來，它的老家和阿公的老家一起沉到水底，有一陣子野外一株都找不到。")
			await DialogueManager.say("阿公：現在這些，是大家一株一株種回來的。所以每年春天去看它開了沒，是巡守隊的功課。")
			await DialogueManager.say("阿公：第四件事比較辛苦。從學校旁邊的石階上去是茶山步道，那裡有人偷放「捕獸籠」抓食蛇龜。你去把籠子拆掉，步道口的巡守隊員會告訴你在哪。")
			QuestManager.stage = 4
			QuestManager.set_quest(4, "拆除捕獸籠", "到學校旁邊的茶山步道找出 2 個捕獸籠（%d/2）並拆除" % QuestManager.count("traps_removed"))
			if QuestManager.count("traps_removed") >= 2:
				QuestManager.set_objective("籠子已經拆掉了，回報阿公")
		4:
			if QuestManager.count("traps_removed") < 2:
				await DialogueManager.say("阿公：籠子還沒拆完（%d/2）。去學校旁邊的茶山步道，問問步道口的巡守隊員。" % QuestManager.count("traps_removed"))
				return
			await DialogueManager.say("阿公：兩個都拆了？好。\n這種事做一次沒用，要一直做。巡守隊這幾年就是這樣守下來的。")
			await DialogueManager.say("阿公：最後一件事，去學校前面的棧橋，看盡頭的「水位計」，記下今天水庫的水位，順便看看水位高低會有什麼不一樣。\n這也是每天要記的。")
			QuestManager.stage = 5
			QuestManager.set_quest(5, "讀水位", "到直潭棧橋盡頭的水位計，讀今天的水位，試試看不同水位會看到什麼")
		5:
			if not QuestManager.flag("water_read"):
				await DialogueManager.say("阿公：水位計在棧橋盡頭，從學校前面走下去就是。看完再回來。")
				return
			var ans := await DialogueManager.choose("阿公：今天水位幾成？", ["滿水位，100%", "偏低，大概 62%", "剩 20%，快乾了"])
			if ans == 1:
				await DialogueManager.say("阿公：對，62%，枯水期。再低一點，水底的老屋頂就會露出來。")
			else:
				await DialogueManager.say("阿公：阿公今天早上看是 62%，偏低。再低一點，老屋頂就會露出來了。")
			await DialogueManager.say("阿公：水位低，阿公看得到老家；水位高，台北的人才有水喝。\n這件事沒有標準答案，但巡守隊每天記水位，就是在幫大家看著這片水。")
			await DialogueManager.say("阿公：好，今天的巡守都做完了。最後阿公考考你，答對就給你巡守隊的臂章！")
			QuestManager.stage = 6
			QuestManager.set_quest(6, "巡守日誌問答", "回答阿公的 3 個問題，拿到巡守隊臂章")
			await _quiz()
		6:
			await _quiz()
		_:
			await DialogueManager.say("阿公：今天辛苦了，小小巡守隊員。\n明天太陽出來，烏龜又會出來曬太陽；春天到了，杜鵑又會開。我們就是這樣一年一年看著。")

func _quiz() -> void:
	var score := 0
	var q1 := await DialogueManager.choose("第一題：柴棺龜的記號是什麼？", ["眼睛後面一條粗粗的黃線、殼扁扁的", "眼睛後面一塊紅色的斑", "脖子上很多條細條紋"])
	await DialogueManager.say("○ 對！一條粗黃線＋扁殼。" if q1 == 0 else "× 是「一條粗粗的黃線＋扁殼」喔。紅斑是紅耳龜，很多細紋是斑龜。")
	score += 1 if q1 == 0 else 0
	var q2 := await DialogueManager.choose("第二題：在野外看到外來種紅耳龜，巡守隊員該怎麼做？", ["抓回家養", "拍照、記位置、通報大人", "帶去別的池塘放生"])
	await DialogueManager.say("○ 對！記錄和通報，不要自己抓、也不要放生。" if q2 == 1 else "× 巡守隊的做法是：拍照、記位置、通報大人。不要自己抓，更不要放生。")
	score += 1 if q2 == 1 else 0
	var q3 := await DialogueManager.choose("第三題：烏來杜鵑為什麼一度在野外找不到？", ["被蟲吃光了", "天氣太冷", "水庫蓄水，淹掉了它住的溪邊"])
	await DialogueManager.say("○ 對！水庫蓄水淹掉了北勢溪邊的老家，現在是人一株一株種回來的。" if q3 == 2 else "× 是因為水庫蓄水，淹掉了它原本住的北勢溪邊。")
	score += 1 if q3 == 2 else 0
	if score >= 2:
		InventoryManager.add_item("Patrol_Badge")
		QuestManager.stage = 7
		QuestManager.set_flag("patrol_done", true)
		QuestManager.set_quest(6, "巡守日誌問答", "全部完成！你是正式的小小巡守隊員了")
		await DialogueManager.say("阿公：%d 題答對 %d 題，可以了！\n這個臂章你拿著。以後看到有人抓龜、放生、亂丟籠子，就想到今天。\n\n【獲得：巡守隊臂章】" % [3, score])
		await DialogueManager.say("阿公：（笑）巡守做完了。想聽水底寮的老故事、給阿公看你拍的照片，都再來找阿公。")
		QuestManager.clear_quest()
	else:
		await DialogueManager.say("阿公：3 題只對 %d 題，再去河岸和步道看一看，等一下再來考一次。" % score)

# ---------------- 原本的老家故事 ----------------
func _hometown() -> void:
	QuestManager.set_flag("hometown_heard")
	if InventoryManager.has_item("Iron_Tea_Can"):
		QuestManager.set_flag("hometown_returned")
		await DialogueManager.say("阿公：聞到了。還是一樣的味道。\n你曾祖父說，包種茶是文山的魂。\n現在魂還在，就夠了。")
	elif InventoryManager.has_item("Turtle_Blessing"):
		await DialogueManager.say("阿公：你看，浮出來了。\n每次枯水期，我就站在這裡看。\n那個屋頂，是阿公家。")
	else:
		await DialogueManager.say("阿公：阿安啊，阿公今天腳不太好，走不過去。\n你幫阿公去做三件事——\n取回鐵罐、看看老學校、找到牆上那份名冊。\n那是我們家族的根。")
