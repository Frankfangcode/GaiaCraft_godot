extends Node
signal changed

var items: Array[String] = []

# Stable item IDs also keep existing saves compatible with new artwork.
var item_data := {
	"Student_ID": {
		"name": "學生證",
		"description": "大學的學生證，上面有阿安的照片。",
		"icon": "res://assets/items/student_id.png",
	},
	"Umbrella": {
		"name": "雨傘",
		"description": "山裡必備。這裡常下雨，但這把傘好像有點漏水。",
		"icon": "res://assets/items/umbrella.png",
	},
	"Turtle_Blessing": {
		"name": "食蛇龜信物",
		"description": "在第 5 站掃描食蛇龜看板取得的信物。老輩人說，水位計要用龜的氣息才能打開。",
		"icon": "res://assets/items/turtle_blessing.png",
	},
	"Iron_Tea_Can": {
		"name": "鐵茶罐",
		"description": "從沉沒的老屋帶回來的鐵罐，還聞得到包種茶的味道。",
		"icon": "res://assets/items/iron_tea_can.png",
	},
	"Trap_Cage": {
		"name": "拆下來的捕獸籠",
		"description": "在八卦茶園的小路上拆掉的籠子。有人偷放來抓食蛇龜的。",
		"icon": "res://assets/items/trap_cage.png",
	},
	"Patrol_Badge": {
		"name": "巡守隊臂章",
		"description": "永安社區巡守隊的臂章。看到有人抓龜、放生、放籠子，就想到今天。",
		"icon": "res://assets/items/patrol_badge.png",
	},
	"Patrol_Camera": {
		"name": "巡守相機",
		"description": "阿公給的老相機。巡守隊看到動物，不抓、不帶走，只拍照。回到你住的地方，也拍給阿公看。",
		"icon": "res://assets/items/patrol_camera.png",
	},
	"Grandpa_Letter": {
		"name": "阿公的信",
		"description": "《水底寮的約定》。阿公一個字一個字寫給你的信，裡面有你們今天的約定。",
		"icon": "res://assets/items/grandpa_letter.png",
	},
}

func add_item(item_name: String) -> void:
	if not items.has(item_name):
		items.append(item_name)
		changed.emit()

func has_item(item_name: String) -> bool:
	return items.has(item_name)

func get_item_data(item_name: String) -> Dictionary:
	if item_data.has(item_name):
		return item_data[item_name]
	return {}

func get_item_icon(item_name: String) -> Texture2D:
	var path: String = get_item_data(item_name).get("icon", "")
	return load(path) as Texture2D if not path.is_empty() else null
