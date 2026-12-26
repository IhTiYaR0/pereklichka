extends Control
## Шкала микрофона: серое ниже порога (шум), цветное выше (голос).
## Красная черта это порог, белая это обычная речь.

const MIN_DB := -75.0
const MAX_DB := -5.0

var mic: Node
var _shown := MIN_DB


func _init() -> void:
	custom_minimum_size = Vector2(220, 16)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_shown = maxf(mic.level_db, move_toward(_shown, MIN_DB, delta * 60.0))
	queue_redraw()


func _x(db: float) -> float:
	return clampf(inverse_lerp(MIN_DB, MAX_DB, db), 0.0, 1.0) * size.x


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.17, 0.19))
	var color := Color(0.4, 0.85, 1.0) if mic.is_open else Color(0.45, 0.47, 0.5)
	draw_rect(Rect2(0, 3, _x(_shown), size.y - 6), color)
	draw_line(Vector2(_x(mic.normal_db), 0), Vector2(_x(mic.normal_db), size.y), Color(1, 1, 1, 0.7), 2)
	draw_line(Vector2(_x(mic.threshold_db), 0), Vector2(_x(mic.threshold_db), size.y), Color(1, 0.3, 0.25), 3)
