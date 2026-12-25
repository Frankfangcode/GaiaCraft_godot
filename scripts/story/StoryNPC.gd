extends "res://scenes/eco/EcoInteractable.gd"
## 完結版新增的三位鄉親：茶農阿嬤、接駁船船長、社區發展協會理事長。
## 對白依 docs/永安探險記_20個教學任務.md（任務 3、5、6、20）與長輩口述改寫，
## 只用標了來源的內容；沒問到的事就讓角色自己說「這個我不確定」。

@export_enum("tea_grandma", "captain", "chairperson") var role := "tea_grandma"

const ART := {
	"tea_grandma": "res://assets/characters/pixel/TeaGrandma.png",
	"captain": "res://assets/characters/pixel/Captain.png",
	"chairperson": "res://assets/characters/pixel/Chairperson.png",
}
const NAMES := {"tea_grandma": "茶農阿嬤", "captain": "船長", "chairperson": "理事長"}
const NEXT_STEPS := [
	["生態：擴大食蛇龜巡守，發展友善環境的導覽", "生態"],
	["茶：復興包種茶產業，讓年輕人回來做茶", "茶"],
	["文史：把遷村前後的故事完整記下來", "文史"],
]
const TEA_QUIZ := [
	{"q": "茶農阿嬤：考考你。香氣清、茶湯金黃、發酵比較輕的，是哪一種？",
		"options": ["東方美人", "文山包種", "紅茶"], "answer": 1,
		"right": "茶農阿嬤：對啦，文山包種。清香，像花一樣。",
		"wrong": "茶農阿嬤：不對喔。再想想——包種茶的「包」，是以前用紙包起來賣的意思，走的是清香路線。"},
	{"q": "茶農阿嬤：第二題。茶菁剛採下來，第一件事要做什麼？",
		"options": ["拿去太陽下曬一曬", "馬上下鍋炒", "用力揉成一團"], "answer": 0,
		"right": "茶農阿嬤：對，先曬。這叫「萎凋」，讓葉子的水分慢慢散掉，香氣才出得來。",
		"wrong": "茶農阿嬤：太急了。要先曬，這叫「萎凋」；水分散掉了，才輪到炒菁、揉捻、烘乾。"},
	{"q": "茶農阿嬤：最後一題。長輩說，這片土地上的作物是慢慢換的。順序是哪一個？",
		"options": ["茶 → 橘子 → 米", "米 → 橘子 → 茶", "橘子 → 茶 → 米"], "answer": 1,
		"right": "茶農阿嬤：嗯，先是米，後來有人種橘子，再後來茶才進來。你有在聽老人家講話。",
		"wrong": "茶農阿嬤：不是啦。先是米，後來有人種橘子，再後來，茶才進來。"},
]

func _setup() -> void:
	interaction_name = NAMES.get(role, "")
	interaction_verb = "聊聊 · "
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite and ResourceLoader.exists(ART.get(role, "")):
		sprite.texture = load(ART[role])

func interact() -> void:
	match role:
		"tea_grandma":
			await _tea_grandma()
		"captain":
			await _captain()
		"chairperson":
			await _chairperson()

# ---------------------------------------------------------------- 茶農阿嬤
func _tea_grandma() -> void:
	if not QuestManager.flag("met_tea_grandma"):
		QuestManager.set_flag("met_tea_grandma")
		await DialogueManager.say("茶農阿嬤：少年仔，你知道這一排一排的是什麼嗎？是茶。這裡以前整座山都是茶。")
		await DialogueManager.say("茶農阿嬤：我們做文山包種，也做東方美人。民國六十四年全國比賽，石碇的茶農把獎都搬回來了。")
		await DialogueManager.say("茶農阿嬤：水庫來了以後，茶園淹了一大半。剩下的，就是你現在看到的這幾階。")
	var done := Passport.has("tea_quiz")
	var pick := await DialogueManager.choose("茶農阿嬤：怎麼樣，要不要讓阿嬤考考你？", ["好，考我", "茶是怎麼做出來的？", "下次再來"] if not done else ["再考一次", "茶是怎麼做出來的？", "下次再來"])
	if pick == 1:
		await DialogueManager.say("茶農阿嬤：採茶、日光萎凋、室內靜置攪拌、殺青、揉捻、乾燥。六個步驟，少一個都不行。")
		await DialogueManager.say("茶農阿嬤：前埕那些竹棚看到沒有？曬茶就是第一步。太陽太大不行，沒太陽也不行，要一直看著。")
		return
	if pick != 0:
		return
	var correct := 0
	for item in TEA_QUIZ:
		var answer := await DialogueManager.choose(item.q, item.options)
		if answer == item.answer:
			correct += 1
			GameFeel.play_cue("success")
			await DialogueManager.say(item.right)
		else:
			await DialogueManager.say(item.wrong)
	if correct == TEA_QUIZ.size():
		await DialogueManager.say("茶農阿嬤：三題全對！以後有人問你永安的茶，你就照這樣講給他聽。")
		Passport.award("tea_quiz")
	else:
		await DialogueManager.say("茶農阿嬤：答對 %d 題。沒關係，茶也不是一天學得會的，想再試就來找我。" % correct)

# ---------------------------------------------------------------- 船長
func _captain() -> void:
	if Passport.has("ferry"):
		await DialogueManager.say("船長：船平常就停在這裡。等清明到了，它才有工作。")
		await DialogueManager.say("船長：到時候岸邊會很多人。有的帶花，有的什麼都沒帶，就站著看水。")
		return
	await DialogueManager.say("船長：來看船的？這艘是接駁船，清明節管理局才開。平常這裡是水源保護區，不能隨便進來的。")
	await DialogueManager.say("船長：每年那時候，老村子的人就回來掃墓。船過去、上岸，還要自己披荊斬棘走進林子裡。")
	var pick := await DialogueManager.choose("船長：年年都這樣，沒有斷過。", ["這麼麻煩，為什麼不把墳遷走？", "（靜靜看著水面）"])
	if pick == 0:
		await DialogueManager.say("船長：有些遷了，有些……還在水底。他們只能在岸邊遙祭。")
	else:
		await DialogueManager.say("船長：……有些墳遷走了，有些還在水底。回來的人，就在岸邊遙祭。")
	await DialogueManager.say("船長：所以「每年回來」不是誰心血來潮。是大家講好的事，船也是為這個開的。")
	Passport.award("ferry")

# ---------------------------------------------------------------- 理事長
func _chairperson() -> void:
	if QuestManager.stage < 7:
		await DialogueManager.say("理事長：你是阿安吧？你阿公常提起你。")
		await DialogueManager.say("理事長：先跟阿公把巡守走完。等你把永安走過一圈，再來找我——我有一件事想問你。")
		return
	var chosen := int(QuestManager.flag("next_step_choice", 0))
	if chosen == 0:
		await DialogueManager.say("理事長：你是阿安？今天走一圈了吧。我們社區現在和大學的師生一起做一些事——巡守隊、茶、文史記錄。")
	else:
		await DialogueManager.say("理事長：又來啦。上次你說要先做「%s」。想法有沒有變？" % NEXT_STEPS[chosen - 1][1])
	var labels: Array = NEXT_STEPS.map(func(e): return e[0])
	var pick := await DialogueManager.choose("理事長：人不多，事很多。如果只能先做一件，你覺得是哪一件？", labels)
	QuestManager.set_flag("next_step_choice", pick + 1)
	await DialogueManager.say("理事長：好，就從這裡開始。不過你知道嗎——這三件，到最後其實是同一件事。")
	await DialogueManager.say("理事長：烏龜有人顧，茶有人做，故事有人記。少了哪一樣，永安都不算還在。")
	Passport.award("next_step")
