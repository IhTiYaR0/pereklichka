extends Control
## Точка в центре экрана: куда смотришь. Навёл на то, с чем можно что-то сделать, и вокруг точки появляется кружок.

var main: Node
var on := false               # навёлся на вещь
var _k := 0.0                 # 0 просто точка, 1 кружок раскрыт


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var p: Node3D = main.local_player() if main.playing else null
	visible = p != null and main.story.active and (p.is_active() or main.other.on) and not main.world.riding and main.controls_on and not main.gear._map.visible and not main.gear._ear.visible
	if not visible:
		return
	on = _aimed(p)
	var was := _k
	_k = move_toward(_k, 1.0 if on else 0.0, delta * 9.0)
	if _k != was or main.work.grab != "":
		queue_redraw()


func _aimed(p: Node3D) -> bool:
	if main.other.on:
		return main.other.hint.begins_with("E:") or main.other.hint.begins_with("Держи")
	if main.work.grab != "":
		return true
	var hit: Dictionary = main.things._ray(p)
	if hit.is_empty():
		return false
	var c: Object = hit.collider
	if c.has_meta("part"):
		return main.work.now().has(c.get_meta("part"))
	return c.has_meta("door") or c.has_meta("item") or c.has_meta("note")


func _draw() -> void:
	var c := get_viewport_rect().size / 2.0 - global_position      # ровно туда смотрит камера
	var s := clampf(get_viewport_rect().size.y / 720.0, 1.0, 2.5)                  # на большом экране точка не теряется
	# Тёмный ободок, чтобы точку было видно и на белой стене, и в луче фонаря
	draw_circle(c, 3.4 * s, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(c, 2.1 * s, Color(1, 1, 1, lerpf(0.75, 1.0, _k)), true, -1.0, true)
	if _k > 0.01:
		var r := lerpf(5.0, 11.0, _k) * s
		draw_arc(c, r, 0.0, TAU, 48, Color(0, 0, 0, 0.35 * _k), 3.6 * s, true)
		draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.9 * _k), 1.7 * s, true)
