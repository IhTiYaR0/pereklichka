extends CanvasLayer
## Роли: у каждого своя вещь, и друзьям приходится говорить друг с другом. Узел есть всегда: /root/Main/Gear.
## Рация слышит диспетчера. Лампа светит, когда фонари погасли. Микрофон слышит сквозь стены.
## План показывает станцию. Кто чем владеет, решает хост.

const Sfx = preload("res://scripts/sfx.gd")
const Station = preload("res://scripts/station.gd")
const NAMES := {"radio": "Рация", "lamp": "Лампа", "mic": "Микрофон", "map": "План", "lamp2": "Лампа"}
const KEYS := {"radio": "вас слышит диспетчер", "lamp": "F: зажечь", "mic": "держать Q: слушать", "map": "держать Tab: смотреть", "lamp2": "F: зажечь"}
const SHARE := {1: [["radio", "lamp", "mic", "map"]], 2: [["radio", "map"], ["lamp", "mic"]], 3: [["radio", "map"], ["lamp"], ["mic"]], 4: [["radio"], ["lamp"], ["mic"], ["map"]], 5: [["radio"], ["lamp"], ["mic"], ["map"], ["lamp2"]]}
const PANEL_GAP := 5.0          # у щита темно и тесно, план не раскрыть

var main: Node
var owner_of := {}              # вещь: игрок
var lit := {}                   # игрок: горит ли лампа
const SPARK := 0.9              # мёртвый фонарь вспыхивает на миг
const SPARK_WAIT := 6.0
var sparks := {}                # игрок: сколько ещё горит вспышка
var _spark_wait := 0.0
var beam := {}                  # игрок: включён ли фонарь
var order: Array = []           # порядок рубильников, одинаковый у всех
var ghost := Vector3.INF        # лишняя точка на плане
var _lamps := {}
var _list: Label
var _map: Control
var _ear: Control
var _hiss: AudioStreamPlayer
var _pulse: AudioStreamPlayer
var _hear := 0.0                # насколько точно навёл микрофон, 0..1
var _what := ""


func _ready() -> void:
	layer = 2
	_list = Label.new()
	_list.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_list.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_list.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_list.add_theme_font_size_override("font_size", 15)
	_list.add_theme_color_override("font_outline_color", Color.BLACK)
	_list.add_theme_constant_override("outline_size", 5)
	_list.modulate = Color(1.0, 0.93, 0.78, 0.85)
	add_child(_list)
	_map = Control.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.visible = false
	_map.draw.connect(_draw_map)
	add_child(_map)
	_ear = Control.new()
	_ear.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ear.visible = false
	_ear.draw.connect(_draw_ear)
	add_child(_ear)
	_hiss = _sound("tape")
	_pulse = _sound("heart")


func _sound(name_: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = Sfx.get_sound(name_, true)
	a.bus = "Game"
	a.volume_db = -60.0
	add_child(a)
	return a


func clear() -> void:
	owner_of.clear()
	lit.clear()
	beam.clear()
	sparks.clear()
	_spark_wait = 0.0
	order.clear()
	_lamps.clear()
	ghost = Vector3.INF
	_map.visible = false
	_ear.visible = false
	_list.text = ""


func has(id: int, what: String) -> bool:
	return owner_of.get(what, 0) == id or what == "lamp" and owner_of.get("lamp2", 0) == id


func mine(what: String) -> bool:
	return has(multiplayer.get_unique_id(), what)


# --- Хост раздаёт ------------------------------------------------------------

func give_out() -> void:
	var ids: Array = main.players.keys()
	ids.sort()
	ids.shuffle()                               # каждую игру роли у разных
	var share: Array = SHARE[clampi(ids.size(), 1, 5)]
	var all := {}
	for i in share.size():
		for what in share[i]:
			all[what] = ids[i]
	var pick := range(1, 7)
	pick.shuffle()
	_set_all.rpc(all, pick.slice(0, 4))


@rpc("authority", "call_local", "reliable")
func _set_all(all: Dictionary, new_order: Array) -> void:
	owner_of = all
	order = new_order
	_refresh()


## Кто-то вышел: его вещи у того, кто ближе к нему стоял по списку.
func peer_left(id: int) -> void:
	lit.erase(id)
	beam.erase(id)
	if not multiplayer.is_server() or main.players.is_empty() or not owner_of.values().has(id):
		return
	var all := owner_of.duplicate()
	for what in all:
		if all[what] == id:
			var ids: Array = main.players.keys()
			ids.sort_custom(func(a, b): return all.values().count(a) < all.values().count(b))
			all[what] = ids[0]
	_set_all.rpc(all, order)


@rpc("any_peer", "call_local", "reliable")
func request_give(what: String, to: int) -> void:
	var from: int = main._sender()
	if not multiplayer.is_server() or owner_of.get(what, 0) != from or not main.players.has(to) or not main.players.has(from):
		return
	if main.players[from].global_position.distance_to(main.players[to].global_position) > 4.0:
		return
	var all := owner_of.duplicate()
	all[what] = to
	_set_all.rpc(all, order)
	_gave.rpc(what, from, to)


@rpc("authority", "call_local", "reliable")
func _gave(what: String, from: int, to: int) -> void:
	main.ui.flash("%s: теперь у %s" % [NAMES[what], main.names.get(to, "?")], 4.0)
	if main.players.has(from) and main.world:
		main.world.sound_at("rustle", main.players[from].global_position + Vector3.UP, -8.0, 14.0)


@rpc("any_peer", "call_local", "reliable")
func _switch(kind: String, on: bool) -> void:
	(lit if kind == "lamp" else beam)[main._sender()] = on


func _refresh() -> void:
	var text := ""
	for what in ["radio", "lamp", "lamp2", "mic", "map"]:
		if owner_of.get(what, 0) == multiplayer.get_unique_id():
			text += "%s   %s\n" % [NAMES[what], KEYS[what]]
	if text != "" and main.players.size() > 1:
		text += "G: отдать другу"
	_list.text = text


## Горит ли у кого-то лампа рядом: монстр видит её издалека.
func shines(id: int) -> bool:
	return lit.get(id, false) and has(id, "lamp") and not main.story.torches or sparks.get(id, 0.0) > 0.0


## Вспышка: видно всё на миг, но и тебя видно издалека.
@rpc("any_peer", "call_local", "reliable")
func _spark() -> void:
	var id: int = main._sender()
	if main.playing and main.players.has(id) and not main.story.torches:
		sparks[id] = SPARK
		main.world.sound_at("spark", main.players[id].global_position + Vector3.UP * 1.4, -9.0, 20.0, 1.3)


# --- Каждый кадр ---------------------------------------------------------------

func _process(delta: float) -> void:
	_spark_wait = maxf(0.0, _spark_wait - delta)
	for id in sparks.keys():
		sparks[id] -= delta
		if sparks[id] <= 0.0:
			sparks.erase(id)
	var p: Node3D = main.local_player() if main.playing and main.story.active else null
	_list.visible = p != null and not main.world.riding and not main.ui._book.visible
	var free: bool = p != null and p.is_active() and main.controls_on and not main.world.riding
	_map.visible = free and mine("map") and Input.is_action_pressed("plan")
	var near_panel: bool = p != null and main.story.step == main.story.Step.BREAKER and Vector2(p.global_position.x - main.world.spots["breaker"].x, p.global_position.z - main.world.spots["breaker"].z).length() < PANEL_GAP
	if _map.visible and near_panel:
		_map.visible = false
		p.hint = "У щита темно, план не прочесть. Отойди или пусть читает друг"
	if _map.visible:
		_map.queue_redraw()
	_ear.visible = free and mine("mic") and Input.is_action_pressed("listen")
	_listen(delta, p)
	if not p:
		return
	if free and Input.is_action_just_pressed("torch"):
		if main.story.torches:
			_switch.rpc("beam", p.torch_on)
		elif mine("lamp"):
			_switch.rpc("lamp", not lit.get(p.id, false))
			main.world.sound_at("click", p.global_position + Vector3.UP, -6.0, 12.0, 0.8)
		elif _spark_wait <= 0.0:
			_spark_wait = SPARK_WAIT
			_spark.rpc()
		else:
			main.world.sound_at("click", p.global_position + Vector3.UP, -12.0, 8.0, 1.4)
	if free and Input.is_action_just_pressed("give"):
		_give(p)
	_lamp_step(delta)


func _give(p: Node3D) -> void:
	var best: Node3D
	for o in main.players.values():
		if o != p and o.is_active() and p.global_position.distance_to(o.global_position) < 3.0 and (not best or p.global_position.distance_to(o.global_position) < p.global_position.distance_to(best.global_position)):
			best = o
	if not best:
		main.ui.flash("Рядом никого, отдать некому", 2.5)
		return
	for what in ["map", "mic", "lamp2", "lamp", "radio"]:
		if owner_of.get(what, 0) == p.id:
			request_give.rpc_id(1, what, best.id)
			return


## Керосиновая лампа: тёплый живой свет у того, кто её несёт. Видят все.
func _lamp_step(delta: float) -> void:
	for id in main.players:
		var on: bool = shines(id) and lit.get(id, false) and has(id, "lamp") and main.players[id].is_active()
		if on and not _lamps.has(id):
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.62, 0.28)
			l.omni_range = 11.0
			l.omni_attenuation = 1.0
			l.shadow_enabled = true
			l.shadow_blur = 1.6
			l.shadow_caster_mask = 0xFFFFF & ~4
			l.light_energy = 0.0
			main.world.add_child(l)
			_lamps[id] = l
		if not _lamps.has(id) or not is_instance_valid(_lamps[id]):
			continue
		var l: OmniLight3D = _lamps[id]
		var t := Time.get_ticks_msec() * 0.001
		var want := (2.6 + 0.35 * sin(t * 9.0) + 0.25 * sin(t * 23.0 + 1.0)) if on else 0.0
		l.light_energy = lerpf(l.light_energy, want, minf(1.0, delta * 7.0))
		l.visible = l.light_energy > 0.02
		var q: Node3D = main.players[id]
		l.global_position = q.global_transform * Vector3(0.3, 1.15, -0.45)


# --- Микрофон --------------------------------------------------------------------

## Что можно услышать: [место, как звучит, насколько громко].
func _sources() -> Array:
	var list := []
	var m: Node3D = main.monster
	if m and m.visible:
		list.append([m.global_position + Vector3.UP * 1.8, "heart", 60.0])
	for f in main.story.voices_around():
		list.append(f)
	return list


func _listen(delta: float, p: Node3D) -> void:
	var best := 0.0
	if _ear.visible and p.camera:
		var fwd: Vector3 = -p.camera.global_transform.basis.z
		for s in _sources():
			var to: Vector3 = s[0] - p.camera.global_position
			var aim := clampf((fwd.dot(to.normalized()) - 0.72) / 0.27, 0.0, 1.0)
			var v := aim * clampf(1.0 - to.length() / s[2], 0.0, 1.0)
			if v > best:
				best = v
				_what = s[1]
	_hear = lerpf(_hear, best, minf(1.0, delta * 8.0))
	_loud(_hiss, -26.0 if _ear.visible else -60.0, delta)
	if _pulse.stream != Sfx.get_sound(_what if _what != "" else "heart", true):
		_pulse.stream = Sfx.get_sound(_what, true)
	_loud(_pulse, lerpf(-30.0, 2.0, _hear) if _ear.visible and _hear > 0.03 else -60.0, delta)
	if _ear.visible:
		_ear.queue_redraw()


func _loud(a: AudioStreamPlayer, want: float, delta: float) -> void:
	a.volume_db = move_toward(a.volume_db, want, delta * 90.0)
	if a.volume_db > -50.0 and not a.playing:
		a.play()
	elif a.volume_db <= -58.0 and a.playing:
		a.stop()


func _draw_ear() -> void:
	var c := _ear.size / 2.0
	var font := ThemeDB.fallback_font
	_ear.draw_arc(c, 120.0, 0.0, TAU, 64, Color(0.6, 0.75, 0.7, 0.25), 2.0, true)
	for i in 21:                                    # полоски громкости
		var a := PI + PI * i / 20.0
		var k := clampf(_hear * 21.0 - absf(i - 10.0) * 0.7, 0.0, 1.0) + 0.12 * absf(sin(Time.get_ticks_msec() * 0.011 + i * 1.7))
		var d := Vector2(cos(a), sin(a))
		_ear.draw_line(c + d * 128.0, c + d * (134.0 + 46.0 * k), Color(1.0, 0.75, 0.4) if k > 0.5 else Color(0.6, 0.75, 0.7, 0.7), 5.0, true)
	_ear.draw_string(font, c + Vector2(-60, 165), "Слышно: %d%%" % roundi(_hear * 100.0), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color(0.85, 0.9, 0.85, 0.8))


# --- План --------------------------------------------------------------------------

func _draw_map() -> void:
	var size := _map.size
	var k := minf(size.x / 150.0, size.y / 132.0)
	var c := size / 2.0 + Vector2(0, 3.0 * k)
	var at := func(p: Vector3) -> Vector2: return c + Vector2(p.x, p.z) * k
	var ink := Color(0.16, 0.13, 0.10)
	var font := ThemeDB.fallback_font
	var paper := Rect2(c - Vector2(60, 63) * k, Vector2(120, 122) * k)
	_map.draw_rect(paper.grow(6), Color(0, 0, 0, 0.5))
	_map.draw_rect(paper, Color(0.76, 0.70, 0.55))
	for i in 7:                                     # сгибы бумаги
		var x := paper.position.x + paper.size.x * i / 6.0
		_map.draw_line(Vector2(x, paper.position.y), Vector2(x, paper.end.y), Color(0.5, 0.43, 0.3, 0.25), 2.0)
	_map.draw_rect(Rect2(at.call(Vector3(-47, 0, -57)), Vector2(94, 108) * k), ink, false, 2.0)
	for n: String in Station.PLACES:
		var r: Rect2 = Station.PLACES[n]
		var q := Rect2(at.call(Vector3(r.position.x, 0, r.position.y)), r.size * k)
		_map.draw_rect(q, Color(0.60, 0.53, 0.38, 0.7))
		_map.draw_rect(q, ink, false, 2.0)
		if n != "Коридор":
			_map.draw_string(font, q.position + Vector2(3, 13 + 2 * k * 0.0), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 12 if r.size.x < 9.0 else 16, ink)
	_map.draw_string(font, at.call(Vector3(-5, 0, 55)), "Ворота", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	var target: Vector3 = main.story.target()
	if target != Vector3.INF:
		var t: Vector2 = at.call(target)
		_map.draw_arc(t, 9.0 + 2.0 * sin(Time.get_ticks_msec() * 0.005), 0, TAU, 24, Color(0.65, 0.1, 0.06), 3.0, true)
	for q in main.players.values():
		var pos: Vector2 = at.call(q.global_position)
		_map.draw_circle(pos, 6.0, q.COLORS[q.index % q.COLORS.size()].darkened(0.15))
		_map.draw_arc(pos, 6.0, 0, TAU, 20, ink, 1.5, true)
		_map.draw_string(font, pos + Vector2(9, 5), q.player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	if ghost != Vector3.INF:
		_map.draw_circle(at.call(ghost), 6.0, ink)
	if main.story.step == main.story.Step.BREAKER:
		var s := "ЩИТ КОТЕЛЬНОЙ. ВКЛЮЧАТЬ ПО ПОРЯДКУ:   " + "  ".join(order.map(func(i): return str(i)))
		_map.draw_string(font, Vector2(paper.position.x + 16, paper.end.y - 16), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.6, 0.08, 0.05))
	else:
		_map.draw_string(font, Vector2(paper.position.x + 16, paper.end.y - 16), "ПЛАН СТАНЦИИ «СКВАЖИНА»", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
