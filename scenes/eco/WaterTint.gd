extends Sprite2D
## 沉沒村莊上方的水面色層：水位高＝看不到屋子、水位低＝屋頂清楚。跟著 QuestManager.water_level 變。

const ALPHA := {"high": 0.85, "mid": 0.35, "low": 0.0}

func _ready() -> void:
	QuestManager.changed.connect(_refresh)
	modulate.a = ALPHA.get(QuestManager.water_level, 0.35)

func _refresh() -> void:
	var target: float = ALPHA.get(QuestManager.water_level, 0.35)
	if absf(modulate.a - target) > 0.01:
		create_tween().tween_property(self, "modulate:a", target, 1.2)
