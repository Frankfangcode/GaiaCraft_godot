class_name FieldMemory
## 阿公的六盞記憶燈（田野資料：《永安的記憶：水底寮的老故事》，在地長輩口述）。
## 正式的知識庫與角色設定在 worker/src/knowledge.js；這裡只放畫面需要的名稱，
## 以及連不上 AI 時的「備援」說法——備援只做關鍵字比對，不會產生新內容。

const TOPICS := [
	{"id": "place_name", "lantern": "水底寮", "title": "從水底寮到永安",
		"hint": "永安以前叫什麼名字？",
		"quote": "水底寮這個名字不夠歡喜，永安，才是永保安康。",
		"keys": ["水底寮", "名字", "改名", "永安", "地名", "以前叫", "上村", "站牌"],
		"offline": "聽庄裡的叔叔講，日本時代這整片都叫「水底寮」。後來村長覺得「水底」不夠歡喜，就改成「永安」——永保安康。可是你知道嗎？庄裡到現在還有一個「水底寮站」的站牌喔。"},
	{"id": "sunken_village", "lantern": "沉村", "title": "沉在水底的村莊",
		"hint": "水庫底下真的有村子嗎？",
		"quote": "有水的地方，大家才比較有辦法居住。",
		"keys": ["水庫", "沉", "水底", "村莊", "淹", "失落", "碧山", "國小", "學校", "挑水", "清明"],
		"offline": "叔叔說，沉在水底的那個村子，日本時代反而最熱鬧。那時候沒有水管，要挑水，有水的低地才住得下人。碾米廠、雜貨店、碧山國小，後來都沉到水裡了，連照片都很少留下來。"},
	{"id": "tea", "lantern": "茶香", "title": "從米、橘子到茶葉",
		"hint": "以前這裡種什麼？",
		"keys": ["茶", "種", "米", "橘子", "茶廠", "工廠", "包種", "農"],
		"offline": "這片土地種的東西是慢慢變的：先種米，再種橘子，最後茶葉才進來。永安有了第一間製茶工廠，茶大多賣到東南亞。叔叔說，以前茶葉跟鹽、糖一樣，要有證照才能賣喔。"},
	{"id": "trail", "lantern": "古道", "title": "淡蘭古道上的茶路",
		"hint": "山上那條老路通到哪裡？",
		"keys": ["古道", "淡蘭", "路", "挑茶", "大隔門", "宜蘭", "淡水", "登山"],
		"offline": "上村有一條老路，是淡蘭古道的南段，以前是挑茶的人走的，登山口在大隔門附近。整條古道連起淡水和宜蘭，裡面還分成茶道、魚道。南線是老百姓走的民道，路比較短。"},
	{"id": "legends", "lantern": "山的傳說", "title": "山裡的傳說",
		"hint": "魔神仔是什麼？",
		"keys": ["魔神仔", "傳說", "鬼", "火", "精靈", "紙錢", "北宜", "可怕", "妖"],
		"offline": "叔叔說，魔神仔不是電視上的紅衣小女孩，是山裡矮矮小小的精靈，喜歡在太陽下山、陽氣弱的時候出來，把人「牽」走。被牽走的人，要拿大鍋子用力敲、大聲叫才會醒。叔叔還說，小時候大家走路，都怕走最後一個。"},
	{"id": "gods", "lantern": "土地公", "title": "土地公與庄裡的神明",
		"hint": "土地公為什麼是一塊石頭？",
		"quote": "以前的土地公，不像現在這麼漂亮，就是一塊石頭。",
		"keys": ["土地公", "神", "廟", "石頭", "拜", "媽祖", "玄天", "保儀", "石敢當", "信仰"],
		"offline": "以前的土地公，不像現在這麼漂亮，就是一塊石頭。叔叔說，那時候鐵器難得，石頭最好找，連睡覺都在床頭擺一顆，野獸來了好應付——這就是「石敢當」的道理。村裡有三個土地公，沒有大小之分喔。"},
]

## 求救訊息比「不禮貌」優先判斷：不罵、不扣分，直接給求助資訊
const CONCERN_WORDS := ["想死", "想去死", "我去死", "我要去死", "不想活", "活不下去", "自殺", "傷害自己", "割自己", "被打", "被欺負", "被霸凌", "家暴", "好想消失", "kill myself", "want to die"]
const HELP_TEXT := "阿安，阿公很擔心你。你說的話很重要——請馬上告訴身邊信任的大人，像家人或老師。\n也可以打 1925 安心專線（24 小時），或 113 保護專線。如果現在有危險，請打 110 或 119。"
const RUDE_WORDS := ["笨", "白痴", "白癡", "閉嘴", "無聊", "爛", "滾", "廢話", "老頭", "去死", "智障", "快點講", "煩死", "stupid", "shut up", "boring", "idiot"]
const WARM_WORDS := ["請", "謝謝", "感謝", "辛苦", "阿公好", "您", "麻煩", "拜託", "好想聽", "thank", "please"]

## 靜態函式拿不到 autoload 的名字，從場景樹找（測試直接載入這支時也能用）
static func _t(source: String) -> String:
	var language = Engine.get_main_loop().root.get_node_or_null("/root/Language")
	return language.text(source) if language else source

static func topic(id: String) -> Dictionary:
	for t in TOPICS:
		if t.id == id:
			return t
	return {}

static func ids() -> Array:
	return TOPICS.map(func(t): return t.id)

static func is_concern(message: String) -> bool:
	var lower := message.to_lower()
	for w in CONCERN_WORDS:
		if lower.contains(w):
			return true
	return false

static func kindness_of(message: String) -> String:
	var lower := message.to_lower()
	for w in RUDE_WORDS:
		if lower.contains(w):
			return "rude"
	for w in WARM_WORDS:
		if lower.contains(w):
			return "warm"
	return "neutral"

## 連不上 AI 時的備援：用關鍵字找最接近的記憶燈，回傳和伺服器相同的格式。
static func offline_reply(message: String, lit: Array) -> Dictionary:
	if is_concern(message):
		return {"reply": _t(HELP_TEXT), "topic": "none", "told_story": false, "kindness": "neutral", "unanswered_question": "", "concern": "self_harm", "offline": true}
	var kindness := kindness_of(message)
	if kindness == "rude":
		return {"reply": _t("阿安，你這樣講，阿公聽了心裡揪一下。慢慢問，阿公慢慢想，好嗎？"), "topic": "none", "told_story": false, "kindness": "rude", "unanswered_question": "", "offline": true}
	var best := {}
	var best_score := 0
	for t in TOPICS:
		var score := 0
		for k in t.keys:
			if message.contains(k):
				score += 1
		if message.strip_edges() in [str(t.hint), _t(t.hint)]:
			score += 100
		if score > best_score:
			best_score = score
			best = t
	if best.is_empty():
		var next := {}
		for t in TOPICS:
			if not lit.has(t.id):
				next = t
				break
		var tip := _t("要不要問阿公：「%s」" % next.hint) if not next.is_empty() else _t("六盞燈都亮了，阿公很開心。")
		return {"reply": _t("阿公的耳朵今天有點不好，聽不太清楚……") + tip, "topic": "none", "told_story": false, "kindness": kindness, "unanswered_question": "", "offline": true}
	var reply: String = _t(best.offline)
	if kindness == "warm":
		reply = _t("你這麼有禮貌，阿公聽了真歡喜。") + reply
	return {"reply": reply, "topic": best.id, "told_story": true, "kindness": kindness, "unanswered_question": "", "offline": true}
