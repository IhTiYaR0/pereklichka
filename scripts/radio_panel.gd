extends Control
## Экран пульта: карта лагеря, на ней вспыхивают звуки. Чьи они, пульт не знает.

const SIZE := 500.0
const LIFE := 3.5             # сколько секунд виден звук
const MIC_RANGE := 52.0       # докуда слышат микрофоны на столбах, м
const BLUR := 2.5             # пульт старый, место показывает неточно

const INK := Color(0.55, 0.85, 0.6)
const DIM := Color(0.55, 0.85, 0.6, 0.35)
const HOT := Color(1.0, 0.85, 0.45)
const BAD := Color(1.0, 0.35, 0.3)

var main: Node
var _blips: Array[Dictionary] = []
var _lie := 5.0               # когда пульт соврёт, если такое правило ночи


func _init() -> void:
	custom_minimum_size = Vector2(SIZE + 330, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func hears(pos: Vector3, speakers: Array) -> bool:
	return speakers.any(func(s): return Vector2(s.x - pos.x, s.z - pos.z).length() < MIC_RANGE)


func add_sound(pos: Vector3, radius: float) -> void:
	if not hears(pos, main.world.Camp.SPEAKERS):
		return
	var shift := Vector2.from_angle(randf() * TAU) * randf() * BLUR
	_blips.append({"at": Vector2(pos.x, pos.z) + shift, "r": radius, "t": 0.0})


func clear() -> void:
	_blips.clear()


func _process(delta: float) -> void:
	if main.playing and main.rule == "liar" and is_visible_in_tree():
		_lie -= delta
		if _lie <= 0.0:
			_lie = randf_range(3.0, 8.0)
			var pole: Vector3 = main.world.Camp.SPEAKERS.pick_random()
			add_sound(pole + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)), [8.0, 17.0, 18.0].pick_random())
	for b in _blips:
		b.t += delta
	_blips = _blips.filter(func(b): return b.t < LIFE)
	if is_visible_in_tree():
		queue_redraw()


func _at(p: Vector2) -> Vector2:
	return (p / (main.world.HALF * 2.0) + Vector2.ONE * 0.5) * SIZE


func _draw() -> void:
	if not main.world:
		return
	var font := get_theme_default_font()
	var k: float = SIZE / (main.world.HALF * 2.0)
	var camp = main.world.Camp
	draw_rect(Rect2(0, 0, size.x, SIZE), Color(0.02, 0.05, 0.04, 0.93))
	draw_rect(Rect2(0, 0, SIZE, SIZE), DIM, false, 1.0)
	for line in camp.PATHS:
		draw_line(_at(line[0]), _at(line[1]), Color(INK, 0.13), 3.0)
	for n: String in camp.PLACES:
		var r: Rect2 = camp.PLACES[n]
		draw_rect(Rect2(_at(r.position), r.size * k), DIM, false, 1.0)
		draw_string(font, _at(Vector2(r.position.x, r.position.y)) + Vector2(0, -4), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.6))
	var me: Node3D = main.local_player()
	var ch: int = me.radio if me else -1
	for i in camp.SPEAKERS.size():
		var p := _at(Vector2(camp.SPEAKERS[i].x, camp.SPEAKERS[i].z))
		var broken: bool = main.is_broken(i)
		var live: bool = ch == i + 1 or ch == 5
		draw_arc(p, MIC_RANGE * k, 0, TAU, 64, Color(INK, 0.07), 1.0)
		var c: Color = BAD if broken else (HOT if live else INK)
		draw_circle(p, 11.0, Color(c, 0.9 if live else 0.25))
		draw_string(font, p + Vector2(-4, 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK if live else c)
	for b in _blips:
		var fade: float = 1.0 - b.t / LIFE
		var p := _at(b.at)
		draw_circle(p, 3.0, Color(HOT, fade))
		draw_arc(p, minf(b.t * 26.0, b.r * k), 0, TAU, 40, Color(HOT, fade * 0.8), 1.5)
	_draw_help(font, ch)


func _draw_help(font: Font, ch: int) -> void:
	var x := SIZE + 20.0
	var y := 34.0
	var lines := [["Радиорубка", INK, 22]]
	if ch == 0:
		lines.append(["Микрофон выключен. Ты слышишь только рубку", INK, 15])
	elif ch == 5:
		lines.append(["В эфире: все громкоговорители", HOT, 17])
	elif ch > 0:
		lines.append(["В эфире: громкоговоритель %d" % ch, BAD if main.is_broken(ch - 1) else HOT, 17])
	lines.append(["Говори вслух: тебя услышат у столба. Монстр тоже", INK, 15])
	lines.append(["1-4  выбрать громкоговоритель\n5  все сразу\n0  выключить", INK, 15])
	lines.append(["R  сигнал через %d секунд, если нужно отвлечь монстра и уйти самому" % int(main.SIGNAL_DELAY), INK, 15])
	if main.signal_left() > 0.0:
		lines.append(["Сигнал у столба %d через %d" % [main.signal_speaker + 1, ceili(main.signal_left())], HOT, 17])
	for i in 4:
		if main.is_broken(i):
			lines.append(["Столб %d сломан, ещё %d с" % [i + 1, ceili(main.broken_until[i] - main.clock)], BAD, 15])
	if main.ready_to_answer():
		lines.append(["Все следы найдены!\nДержи E и скажи: «Здесь»", HOT, 19])
	lines.append(["E  встать", INK, 15])
	for l in lines:
		draw_multiline_string(font, Vector2(x, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, 295, l[2], -1, l[1])
		y += font.get_multiline_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, 295, l[2]).y + 12.0
