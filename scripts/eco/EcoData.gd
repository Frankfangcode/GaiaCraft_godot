class_name EcoData
## 生態教育關卡的物種／植物資料（辨識特徵、教學小知識）。文字給國小中高年級看。
## 知識點來源：柴棺龜／斑龜／紅耳龜／食蛇龜／烏來杜鵑 為公開的圖鑑與保育資料；
## 「水位 65% 老屋浮現」「巡守隊」出自 GDD 在地知識備忘錄；數字類請以 docs/生態巡守隊demo.md 的標記為準。

const SPECIES := {
	"mutica": {
		"name": "柴棺龜",
		"is_target": true,
		"tex": "res://assets/eco/turtle_mutica.png",
		"look": "頭的兩邊各有「一條」粗粗的黃色線，從眼睛後面一直畫到脖子。背上的殼扁扁的、黃褐色。",
		"fact": "柴棺龜是台灣的保育類烏龜，喜歡住在低海拔的池塘、水田，還有水流慢慢的溪邊。",
		"yes_msg": "答對了！「一條粗黃線＋扁扁的殼」就是柴棺龜的記號。登記一隻！",
		"no_msg": "再看一次：牠眼睛後面只有一條粗粗的黃線、殼扁扁的——這是柴棺龜喔。登記一隻！",
	},
	"sinensis": {
		"name": "斑龜",
		"is_target": false,
		"tex": "res://assets/eco/turtle_sinensis.png",
		"look": "頭和脖子上有「很多條」細細的黃綠色條紋，像穿了條紋衫。殼上有三條淺淺的稜線。",
		"fact": "斑龜是台灣最常見的本土烏龜之一，也叫「長尾龜」。牠不是柴棺龜，但一樣是這片水域的居民。",
		"yes_msg": "不對喔——牠的脖子是「很多條」細條紋，這是斑龜。柴棺龜只有一條粗粗的黃線。",
		"no_msg": "答對了！很多條細條紋的是斑龜，不用算進柴棺龜。",
	},
	"slider": {
		"name": "紅耳龜",
		"is_target": false,
		"tex": "res://assets/eco/turtle_slider.png",
		"look": "眼睛後面有一塊「紅色」的斑，像戴了紅耳環。殼是綠色帶黃色條紋。",
		"fact": "紅耳龜是從美洲來的外來種寵物龜。被人「放生」到野外以後，會跟本土烏龜搶食物、搶曬太陽的位置。",
		"yes_msg": "不對喔——紅色的「耳朵」是紅耳龜，牠是外來種，不是柴棺龜。",
		"no_msg": "答對了！紅耳朵的是紅耳龜，牠是外來種寵物龜，不算在柴棺龜裡。",
	},
	"box": {
		"name": "食蛇龜",
		"is_target": false,
		"tex": "res://assets/eco/turtle_box.png",
		"look": "殼高高圓圓的像個小山丘，背上有一條黃色的線；肚子下面的殼可以整個關起來。",
		"fact": "食蛇龜是保育類，其實不太吃蛇，愛吃蝸牛和果子。永安社區有一支專門保護牠的巡守隊。",
		"yes_msg": "不對喔——殼高高圓圓、可以關起來的是食蛇龜。柴棺龜的殼是扁的。",
		"no_msg": "答對了！高高圓圓的殼是食蛇龜，牠是 Coco 的親戚。",
	},
}

const PLANTS := {
	"wulai_bloom": {
		"name": "烏來杜鵑",
		"is_target": true,
		"bloom": true,
		"tex": "res://assets/eco/azalea_wulai_bloom.png",
		"look": "葉子「細細長長」的，像柳樹的葉子；枝頭開滿粉紅色的小花。長在溪邊的岩石上。",
		"fact": "烏來杜鵑只有台灣才有。它原本住在北勢溪邊，水庫蓄水後老家被淹掉，一度在野外找不到了，現在是大家一株一株種回來的。",
		"yes_msg": "答對了！細長的葉子就是烏來杜鵑——而且它開花了！",
		"no_msg": "再看一次：葉子細細長長的，這就是烏來杜鵑喔，而且已經開花了。",
	},
	"wulai_bud": {
		"name": "烏來杜鵑",
		"is_target": true,
		"bloom": false,
		"tex": "res://assets/eco/azalea_wulai_bud.png",
		"look": "葉子一樣「細細長長」的，但枝頭上只有緊緊的花苞，還沒有開。",
		"fact": "烏來杜鵑大約在春天二到四月開花。同一條溪邊的杜鵑，也不一定同時開。",
		"yes_msg": "答對了！葉子細長，是烏來杜鵑——不過這一叢還是花苞。",
		"no_msg": "再看一次：葉子細細長長的，這也是烏來杜鵑，只是還沒開。",
	},
	"broadleaf": {
		"name": "平戶杜鵑（公園裡常見的杜鵑）",
		"is_target": false,
		"bloom": true,
		"tex": "res://assets/eco/azalea_broadleaf.png",
		"look": "葉子「寬寬圓圓」的、比較大片；花很大朵、紫紅色，種在花圃裡。",
		"fact": "這是公園和校園裡最常見的園藝杜鵑，葉子寬大。分辨烏來杜鵑的祕訣就是看葉子細不細。",
		"yes_msg": "不對喔——這種葉子寬寬圓圓的是平戶杜鵑，公園裡很常見。烏來杜鵑的葉子是細長的。",
		"no_msg": "答對了！葉子寬寬的是平戶杜鵑，不是烏來杜鵑。",
	},
}

static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D
