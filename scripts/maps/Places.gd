extends RefCounted
## 大地圖上的地名。名字和說明寫在這裡，位置由 worldgen 寫進 data/maps/world_meta.json（places）。
## 左上角的地名、手冊的地圖、「直接過去」都讀這一份，地圖重產就會跟著動。

const LIST := [
	{"id": "zhitan", "name": "直潭", "sub": "湖邊的聚落", "label": true},
	{"id": "school", "name": "永安國小", "sub": "舊校舍", "label": true},
	{"id": "lost_village", "name": "失落的村莊", "sub": "直潭河岸", "label": true},
	{"id": "tea_hill", "name": "茶山", "sub": "茶梯田與老厝", "label": true},
	{"id": "tea_shop", "name": "千山茶莊", "sub": "直潭", "label": false},
	{"id": "pier", "name": "直潭棧橋", "sub": "水位計", "label": false},
	{"id": "orange", "name": "橘子園", "sub": "直潭", "label": false},
	{"id": "tea_factory", "name": "老茶廠", "sub": "直潭巷", "label": true},
	{"id": "ganjiao", "name": "柑腳坑", "sub": "護安宮", "label": true},
	{"id": "shuidiliao", "name": "水底寮站", "sub": "北宜公路", "label": true},
	{"id": "old_trail", "name": "淡蘭古道", "sub": "水底寮", "label": false},
	{"id": "entrance", "name": "永安社區入口", "sub": "北宜公路 27 公里", "label": true},
	{"id": "tushitou", "name": "土虱頭觀景臺", "sub": "塗潭道路", "label": true},
	{"id": "qiandao", "name": "千島湖觀景臺", "sub": "塗潭道路", "label": true},
	{"id": "fork", "name": "岔路口", "sub": "往茶園，往直潭", "label": false},
	{"id": "bagua", "name": "八卦茶園", "sub": "獅仔頭坑巷", "label": true},
	{"id": "crocodile", "name": "鱷魚島", "sub": "千島湖邊", "label": false},
	{"id": "tutan", "name": "塗潭", "sub": "福德宮", "label": true},
	{"id": "shengan", "name": "勝安宮", "sub": "塗潭巷", "label": false},
	{"id": "trail_north", "name": "永安景觀步道", "sub": "北口", "label": true},
	{"id": "trail_south", "name": "永安景觀步道", "sub": "南口", "label": false},
]
## 只用來報路名，不出現在地圖上
const ROADS := [
	{"id": "rd_highway_w", "name": "北宜公路", "sub": "台九線"},
	{"id": "rd_highway_e", "name": "北宜公路", "sub": "台九線"},
	{"id": "rd_tutan", "name": "塗潭道路", "sub": "一路彎到湖邊"},
	{"id": "rd_zhitan", "name": "直潭巷", "sub": "往水底寮"},
	{"id": "rd_lake", "name": "塗潭巷", "sub": "沿著水庫走"},
]

static func at(id: String) -> Vector2:
	var p = Atmosphere.meta().get("places", {}).get(id)
	return Vector2(p[0], p[1]) if p is Array else Vector2.INF

static func start(key: String, fallback := Vector2.ZERO) -> Vector2:
	var p = Atmosphere.meta().get("start", {}).get(key)
	return Vector2(p[0], p[1]) if p is Array else fallback

static func nearest(world: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for p in LIST + ROADS:
		var d := at(p.id).distance_to(world)
		if d < best_d:
			best_d = d
			best = p
	return best

static func by_id(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return {}

static func visited(id: String) -> bool:
	return QuestManager.flag("been_" + id)
