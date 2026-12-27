extends Node
## Дела руками. Смотришь на вещь, держишь E и двигаешь мышью: крутишь вентиль, тянешь рычаг, качаешь насос.
## Каждый шаг сюжета это цепочка из таких дел. Узел есть всегда: /root/Main/Work. Считает хост, видят все.

const Look = preload("res://scripts/look.gd")
const Things = preload("res://scripts/things.gd")
const Part = preload("res://scripts/work_part.gd")
const REACH := 2.4
const SEND := 0.07
const VERB := {
	Part.Kind.TURN: "Держи E и крути мышью", Part.Kind.PULL: "Держи E и тяни мышь на себя", Part.Kind.PUMP: "Держи E и качай мышью вверх-вниз",
	Part.Kind.CRANK: "Держи E и быстро крути мышью", Part.Kind.POUR: "Держи E: лить", Part.Kind.SLOT: "E: вставить", Part.Kind.SEARCH: "Держи E: обыскать", Part.Kind.TOUCH: "E:", Part.Kind.HOLD: "Держи E и не отпускай", Part.Kind.DIAL: "Держи E, мышь вправо: открыть, влево: закрыть",
}

var main: Node
var parts := {}                # имя: Part
var grab := ""                 # что держу я
var stages: Array = []         # цепочка этого шага: [[имена], [имена], ...]
var _move := 0.0               # накопленное движение мыши, ещё не отправленное
var _send := 0.0
var _dir := 0                  # куда шёл последний качок
var _run := 0.0
var _spin := 0.0               # как быстро крутят рукоятку
var _tick := 0.0
var _loot := ""                # в каком кармане нужная вещь
var _ended := false


func clear() -> void:
	parts.clear()
	stages.clear()
	grab = ""
	_loot = ""


## Собрать вещь. o: поля Part. fixed и moving: детали для Look.prop. size: размер зоны, в которую целишься.
func add(id: String, kind: int, at: Vector3, turn: float, size: Vector3, o: Dictionary, fixed := [], moving := [], pivot := Vector3.ZERO) -> Part:
	var p := Part.new()
	p.id = id
	p.kind = kind
	for k in o:
		p.set(k, o[k])
	main.world.add_child(p)
	p.position = at + Vector3.UP * main.world.base_y
	p.rotation.y = turn
	if fixed.size():
		var f := MeshInstance3D.new()
		f.mesh = Look.prop("work_" + id, fixed)
		f.visibility_range_end = 45.0
		p.add_child(f)
	var m := Node3D.new()
	p.add_child(m)
	m.position = pivot
	if moving.size():
		var v := MeshInstance3D.new()
		v.mesh = Look.prop("work_m_" + id, moving)
		v.visibility_range_end = 45.0
		m.add_child(v)
	p.mover = m
	var body := StaticBody3D.new()
	body.collision_layer = Things.LAYER
	body.collision_mask = 0
	body.set_meta("part", id)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	p.add_child(body)
	body.position = pivot
	p.shape = shape
	if p.need != "":
		p.put = MeshInstance3D.new()
		p.put.mesh = Things.model(p.need)
		p.put.visible = false
		if kind == Part.Kind.SLOT:
			p.add_child(p.put)
			p.put.position = pivot
	p.setup()
	parts[id] = p
	return p


# --- Цепочки шага ------------------------------------------------------------------

## Новый шаг. again: эти вещи снова в начале (генератор второй раз).
func start(chain: Array, again := []) -> void:
	stages = chain
	_ended = false
	for id in again:
		parts[id].reset()
	_refresh()
	if grab != "" and not now().has(grab):
		grab = ""


## Вещи, которые делят одно место, включаем по очереди.
func _refresh() -> void:
	var can := now()
	for id in parts:
		if parts[id].late:
			parts[id].shape.set_deferred("disabled", not can.has(id))


## Что можно делать прямо сейчас.
func now() -> Array:
	for s in stages:
		var left: Array = s.filter(func(id): return parts.has(id) and not parts[id].done)
		if left.size():
			for id in left.duplicate():                 # и то, что должен держать напарник
				var other: String = parts[id].pair
				if other != "" and parts.has(other) and not left.has(other):
					left.append(other)
			return left
	return []


func busy() -> bool:
	return not stages.is_empty() and not now().is_empty()


## Строка задания: что осталось на этом этапе.
func goal() -> String:
	var left := now()
	if left.is_empty():
		return ""
	var text := []
	for id in left:
		var t: String = parts[id].todo
		if parts[id].need != "" and not _someone_has(parts[id].need):
			t = NEED.get(parts[id].need, t)
		if not text.has(t):
			text.append(t)
	return "   •   ".join(text.slice(0, 2))


const NEED := {"fuel": "Найдите канистру: склад ГСМ или грузовик", "battery": "Найдите аккумулятор: гараж. Он тяжёлый, несите вдвоём", "crank": "Найдите пусковую рукоятку: мастерская", "fuse": "Найдите предохранители: гараж, лаборатория, проходная", "reel": "Найдите бобину № 41: лаборатория, полки с плёнками"}


func _someone_has(kind: String) -> bool:
	return main.players.keys().any(func(id): return main.things.holding(id) == kind)


## Куда идти мне: к вещи, которой не хватает, или к самому делу.
func target() -> Vector3:
	var me: Node3D = main.local_player()
	var best := Vector3.INF
	for id in now():
		var p: Part = parts[id]
		var at := p.global_position
		if p.need != "" and main.things.holding(me.id if me else 0) != p.need:
			var item := _nearest(p.need, me)
			if item == Vector3.INF:
				continue
			at = item
		if best == Vector3.INF or me and me.global_position.distance_to(at) < me.global_position.distance_to(best):
			best = at
	return best


func _nearest(kind: String, me: Node3D) -> Vector3:
	var best := Vector3.INF
	for b in main.things.items:
		if b.get_meta("kind") == kind and b.visible and (best == Vector3.INF or me and me.global_position.distance_to(b.global_position) < me.global_position.distance_to(best)):
			best = b.global_position
	return best


# --- Я работаю -----------------------------------------------------------------------

## Подсказка и начало дела. Зовёт player.gd. true: занято, остальное не смотреть.
func look(p: Node3D, delta: float) -> bool:
	if grab != "":
		_hold(p, delta)
		return true
	if parts.is_empty():
		return false
	var hit: Dictionary = main.things._ray(p)
	if hit.is_empty() or not hit.collider.has_meta("part"):
		return false
	var part: Part = parts.get(hit.collider.get_meta("part"))
	if not part or part.done:
		return false
	if not now().has(part.id):
		if stages.any(func(s): return s.has(part.id)):
			p.hint = "Рано. Сначала: %s" % goal().to_lower()
			return true
		return false
	if part.need != "" and main.things.holding(p.id) != part.need:
		p.hint = "%s: нужна вещь. %s" % [_title(part.label), NEED.get(part.need, "")]
		return false
	p.hint = "%s %s" % [VERB[part.kind], part.label] if part.kind in [Part.Kind.SLOT, Part.Kind.TOUCH] else "%s: %s" % [_title(part.label), _verb(part)]
	if Input.is_action_just_pressed("use") and main.controls_on:
		if part.kind in [Part.Kind.SLOT, Part.Kind.TOUCH]:
			p.touch(part)
			request_drive.rpc_id(1, part.id, 1.0)
		else:
			grab = part.id
			_move = 0.0
			_send = 0.0
			_dir = 0
			_run = 0.0
			_spin = 0.0
	return true


func _verb(part: Part) -> String:
	return part.verb if part.verb != "" else VERB[part.kind].substr(0, 1).to_lower() + VERB[part.kind].substr(1)


func _title(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _hold(p: Node3D, delta: float) -> void:
	var part: Part = parts.get(grab)
	if not part or part.done or not now().has(grab) or not Input.is_action_pressed("use") or not main.controls_on or not p.is_active() or p.global_position.distance_to(part.global_position) > REACH + 1.4:
		grab = ""
		p.revive_progress = 0.0
		return
	p.hands.grab(part)
	p.hint = _title(_verb(part))
	if part.kind == Part.Kind.DIAL:
		p.hint += "\nДавление видно на манометре" if alone() else "\nДавление видно только у лифта. Спроси друга"
	if part.pair != "" and parts[part.pair].value < 0.45:
		p.hint = "%s: нет давления. Кто-то должен качать насос" % _title(part.label) if part.pair == "primer" else "Не идёт: напарник должен держать %s" % parts[part.pair].label
	p.revive_progress = maxf(part.value, 0.001) if part.kind != Part.Kind.DIAL else 0.0
	if part.kind == Part.Kind.POUR:
		_move += delta / (part.amount * main.story.speed)
	elif part.kind == Part.Kind.HOLD:
		_move += delta * 2.5
	elif part.kind == Part.Kind.SEARCH:
		_move += delta / (part.amount * main.story.speed)
	elif part.kind == Part.Kind.CRANK:                 # раскрутить: чуть замедлился, и всё падает
		_spin = lerpf(_spin, _run / maxf(delta, 0.001), minf(1.0, delta * 5.0))
		_run = 0.0
		_move += delta * (clampf(_spin / 2600.0, 0.0, 1.0) * 0.42 - 0.13) / main.story.speed
	_send -= delta
	if _send <= 0.0 and absf(_move) > 0.0005:
		_send = SEND
		request_drive.rpc_id(1, grab, clampf(_move, -0.2, 0.34))
		_move = 0.0


## Мышь, пока держу вещь: взгляд стоит, рука работает. Зовёт player.gd.
func drag(by: Vector2) -> void:
	var part: Part = parts.get(grab)
	if not part:
		return
	match part.kind:
		Part.Kind.TURN:
			_move += by.length() / (780.0 * part.amount)
		Part.Kind.PULL:
			_move += maxf(0.0, by.y) / 420.0
		Part.Kind.CRANK:
			_run += by.length()
		Part.Kind.DIAL:
			_move += by.x / 1500.0
		Part.Kind.PUMP:                                # засчитывается полный ход вниз и полный вверх
			var d := int(signf(by.y))
			if d != 0:
				if d != _dir:
					_dir = d
					_run = 0.0
				_run += absf(by.y)
				if _run > 110.0:
					_run = -9999.0
					_move += 0.5 / part.amount


## Одному: насос держит дольше, тормоз сам встаёт на защёлку, манометр есть и у задвижки.
func alone() -> bool:
	return main.players.size() == 1


func _is_pair(id: String) -> bool:
	return parts.values().any(func(p): return p.pair == id and not p.done) and now().has(id)


## Хост, каждый кадр: что брошено, падает. Давление держится на месте, значит, готово.
func tick(delta: float) -> void:
	_fall += delta
	if _fall < 0.2:
		return
	var by := _fall
	_fall = 0.0
	for id in now():
		var part: Part = parts[id]
		if part.leak > 0.0 and part.value > 0.0:
			_level.rpc(id, maxf(0.0, part.value - part.leak * by * ((0.05 if part.kind == Part.Kind.HOLD else 0.4) if alone() else 1.0)))
		elif part.kind == Part.Kind.DIAL:
			var ok: bool = absf(part.value - part.aim) < 0.045
			_steady = _steady + by if ok and absf(part.value - _was_dial) < 0.004 else 0.0
			_was_dial = part.value
			if _steady > 2.0:
				_steady = 0.0
				_finish(id, 0)
				return


var _fall := 0.0
var _steady := 0.0
var _was_dial := 0.0


@rpc("authority", "call_local", "unreliable_ordered")
func _level(id: String, v: float) -> void:
	if parts.has(id):
		parts[id].value = v


# --- Хост ---------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_drive(id: String, by: float) -> void:
	var p = main.players.get(main._sender())
	if not multiplayer.is_server() or not main.story.active or not p or not p.is_active() or not parts.has(id) or not now().has(id) or not is_finite(by):
		return
	var part: Part = parts[id]
	if p.global_position.distance_to(part.global_position) > REACH + 2.4 or part.need != "" and main.things.holding(p.id) != part.need:
		return
	if part.pair != "" and parts[part.pair].value < 0.45:
		by = minf(by, 0.0) - 0.02                    # напарник отпустил: не идёт и сползает назад
	var v := clampf(part.value + clampf(by, -0.3, 1.0), 0.0, 1.0)
	_moved.rpc(id, v, p.id)
	if part.kind == Part.Kind.DIAL or part.leak > 0.0 and _is_pair(id):
		return                                       # эти не кончаются: их держат или настраивают
	if v >= 0.999 and id.begins_with("knife"):      # рубильник проверяет щит: верный или нет
		main.story.knife(int(id.right(1)), p)
	elif v >= 0.999:
		_finish(id, p.id)


@rpc("authority", "call_local", "reliable")
func _moved(id: String, v: float, who: int) -> void:
	if not parts.has(id) or not main.playing:
		return
	var part: Part = parts[id]
	var step := int(v * part.amount * 2.0) != int(part.value * part.amount * 2.0)
	part.value = v
	if main.players.has(who):
		main.players[who].touch(part)
	if part.kind == Part.Kind.PUMP:
		part.stroke()
		step = true
	_tick -= 1.0
	if step or part.kind in [Part.Kind.POUR, Part.Kind.SEARCH] and _tick <= 0.0:
		_tick = 9.0
		main.world.sound_at(part.sound, part.global_position, -6.0, 26.0, randf_range(0.94, 1.06))
		if multiplayer.is_server() and part.noise > 0.0:
			main.make_noise(part.global_position, part.noise, main.Kind.IMPACT)


func _finish(id: String, who: int) -> void:
	var part: Part = parts[id]
	if part.need != "" and main.things.held.has(who):
		main.things.use_up.rpc(main.things.held[who])
	_finished.rpc(id, who)
	main.story.part_done(id, who)
	for q in parts.values():                         # напарника больше держать не надо
		if q.id == part.pair:
			_finished.rpc(q.id, 0)
	if not _ended and now().is_empty() and stages.size():
		_ended = true
		main.story.chain_done()


@rpc("authority", "call_local", "reliable")
func _finished(id: String, who: int) -> void:
	if not parts.has(id) or not main.playing:
		return
	parts[id].finish()
	_refresh()
	if parts[id].shows != "":
		parts[parts[id].shows].mover.visible = true
	if grab == id:
		grab = ""
		if main.local_player():
			main.local_player().revive_progress = 0.0
	main.world.sound_at("work_done" if parts[id].kind != Part.Kind.SEARCH else "rustle", parts[id].global_position, -4.0, 24.0)
	main.story.part_seen(id, who)


## Всё на этом этапе разом: когда остальное уже не нужно (ключ нашёлся).
@rpc("authority", "call_local", "reliable")
func skip(ids: Array) -> void:
	for id in ids:
		if parts.has(id) and not parts[id].done:
			parts[id].finish()
	_refresh()
