extends Node
## Всё, что можно трогать: двери, вещи, записки. Узел есть всегда: /root/Main/Things.
## Порядок дверей и вещей у всех одинаков, поэтому по сети ходят только номера.
## Свободные вещи считает хост. Ту, что в руках, каждый показывает у того, кто несёт.

const Look = preload("res://scripts/look.gd")
const Door = preload("res://scripts/door.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Station = preload("res://scripts/station.gd")
const REACH := 2.7
const LAYER := 8

# вид: [размер, вес, звук, бьётся, как держать (сдвиг от глаз), название]
const KINDS := {
	"mug": [Vector3(0.085, 0.095, 0.085), 0.3, "clank", false, "кружка"], "bottle": [Vector3(0.074, 0.274, 0.074), 0.5, "glass", true, "бутылка"],
	"bucket": [Vector3(0.28, 0.29, 0.28), 1.4, "clank", false, "ведро"], "helmet": [Vector3(0.25, 0.074, 0.30), 0.5, "clank", false, "каска"],
	"brick": [Vector3(0.24, 0.062, 0.104), 2.6, "thud", false, "кирпич"], "stool": [Vector3(0.34, 0.45, 0.34), 2.2, "thud", false, "табурет"],
	"book": [Vector3(0.18, 0.043, 0.25), 0.6, "thud", false, "книга"], "wrench": [Vector3(0.06, 0.016, 0.41), 1.5, "clank", false, "ключ"],
	"box": [Vector3(0.40, 0.32, 0.36), 2.4, "thud", false, "ящик"], "pot": [Vector3(0.236, 0.194, 0.236), 1.3, "clank", false, "котелок"],
	"fuel": [Vector3(0.34, 0.42, 0.17), 4.5, "clank", false, "канистра"], "fuse": [Vector3(0.05, 0.14, 0.05), 0.4, "clank", false, "предохранитель"],
	"crank": [Vector3(0.06, 0.17, 0.36), 1.8, "clank", false, "рукоятка"], "reel": [Vector3(0.18, 0.024, 0.18), 0.4, "clank", false, "бобина"], "battery": [Vector3(0.41, 0.25, 0.21), 18.0, "thud", false, "аккумулятор"],
}
const DROPS := {"fuse": "mug", "crank": "wrench", "reel": "pot", "battery": "box"}      # падает так же, как похожая вещь
const ASK := {"bottle": "бутылку", "helmet": "каску", "mug": "кружку", "book": "книгу", "fuel": "канистру", "battery": "аккумулятор", "crank": "рукоятку", "reel": "бобину"}     # взять кого? что?
# Из чего сделано: цвет, шероховатость, металл, вид (см. worn.gdshader), износ
const STUFF := {
	"enamel": [Color(0.50, 0.49, 0.43), 0.28, 0.0, 0, 0.55], "rim": [Color(0.03, 0.05, 0.14), 0.3, 0.0, 0, 0.6], "tea": [Color(0.05, 0.02, 0.008), 0.08, 0.0, 4, 0.0],
	"bottle": [Color(0.012, 0.045, 0.020), 0.08, 0.0, 4, 0.5], "label": [Color(0.40, 0.33, 0.20), 0.85, 0.0, 2, 1.0], "zinc": [Color(0.36, 0.38, 0.39), 0.42, 0.45, 5, 1.0],
	"wood": [Color(0.24, 0.145, 0.072), 0.75, 0.0, 8, 1.0], "helmet": [Color(0.62, 0.21, 0.02), 0.42, 0.0, 3, 1.0], "rubber": [Color(0.022, 0.021, 0.021), 0.62, 0.0, 3, 0.7],
	"lens": [Color(0.55, 0.53, 0.46), 0.08, 0.0, 4, 0.4], "clay": [Color(0.32, 0.11, 0.06), 0.92, 0.0, 9, 1.0], "cover": [Color(0.13, 0.024, 0.020), 0.6, 0.0, 6, 1.0],
	"paper": [Color(0.50, 0.44, 0.31), 0.9, 0.0, 2, 1.0], "steel": [Color(0.32, 0.32, 0.33), 0.36, 0.55, 5, 0.9], "soot": [Color(0.040, 0.038, 0.037), 0.6, 0.3, 3, 1.0],
	"grey": [Color(0.066, 0.069, 0.072), 0.45, 0.2, 0, 0.45], "red": [Color(0.33, 0.028, 0.018), 0.42, 0.0, 0, 0.85], "rope": [Color(0.27, 0.20, 0.11), 0.9, 0.0, 9, 1.0], "yellow": [Color(0.55, 0.31, 0.02), 0.4, 0.0, 0, 0.6],
	"plate": [Color(0.150, 0.170, 0.160), 0.55, 0.1, 0, 0.35], "dark": [Color(0.045, 0.048, 0.050), 0.6, 0.1, 0, 0.2], "dial": [Color(0.52, 0.46, 0.32), 0.55, 0.0, 3, 0.8], "ink": [Color(0.015, 0.015, 0.015), 0.7, 0.0, 3, 0.0],
	"brass": [Color(0.40, 0.27, 0.09), 0.38, 0.6, 5, 0.8], "oilskin": [Color(0.21, 0.145, 0.040), 0.4, 0.0, 7, 1.0], "strip": [Color(0.42, 0.42, 0.39), 0.4, 0.0, 1, 1.0], "iron": [Color(0.12, 0.095, 0.08), 0.7, 0.3, 5, 1.2],
	"bakelite": [Color(0.035, 0.022, 0.016), 0.3, 0.0, 3, 0.5], "lampred": [Color(0.30, 0.02, 0.015), 0.15, 0.0, 4, 0.2], "lampgreen": [Color(0.03, 0.16, 0.05), 0.15, 0.0, 4, 0.2], "tape": [Color(0.09, 0.040, 0.022), 0.3, 0.0, 3, 0.0],
}
static var _models := {}


## Модели вещей из blender/make_items.py
static func model(kind: String) -> Mesh:
	if _models.is_empty():
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file("res://assets/items.glb", state) != OK:
			push_error("Нет моделей вещей: папка игры скопирована не целиком")
			return null
		var scene := doc.generate_scene(state)
		for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for i in m.mesh.get_surface_count():
				var stuff: Array = STUFF.get(m.mesh.surface_get_material(i).resource_name, STUFF.rubber)
				var mat := Look.worn(stuff[0], stuff[1], stuff[2], stuff[3], true, stuff[4])
				m.mesh.surface_set_material(i, mat)
			_models[str(m.name)] = m.mesh
		scene.free()
	return _models.get(kind)


var main: Node
var doors: Array[Dictionary] = []
var items: Array[RigidBody3D] = []
var notes: Array[Dictionary] = []
const HEAVY := ["battery"]      # одному еле поднять, вдвоём нормально
var helpers := {}             # кто кому помогает нести: помощник: несущий
var held := {}                # игрок: номер вещи
var read: Array[int] = []     # какие записки нашли, у всех одинаково
var _send := 0.0
var _slam := 0.0


func clear() -> void:
	doors.clear()
	items.clear()
	notes.clear()
	held.clear()
	helpers.clear()
	read.clear()


# --- Постройка ------------------------------------------------------------

## hinge: край проёма по середине стены, yaw: куда смотрит закрытая створка, swing: на сколько открывается, thick: толщина стены.
func add_door(hinge: Vector3, yaw: float, swing: float, wide: float, tall: float, open: bool, thick := 0.2) -> void:
	var d := Door.new()
	d.main = main
	d.yaw = yaw
	d.swing = swing
	d.wide = wide
	main.world.add_child(d)
	var base: Vector3 = hinge + Vector3.UP * main.world.base_y
	d.position = base + Vector3(0, 0, -signf(swing) * thick / 2.0).rotated(Vector3.UP, yaw)      # петля на той грани, куда открывается
	var shape := d.build(tall, thick, doors.size(), open)
	doors.append({"root": d, "shape": shape, "yaw": yaw, "swing": swing, "open": open, "mid": base + Vector3.RIGHT.rotated(Vector3.UP, yaw) * wide / 2.0, "locked": false})


func add_item(kind: String, at: Vector3, turn := 0.0) -> void:
	var k: Array = KINDS[kind]
	var b := RigidBody3D.new()
	b.mass = k[1]
	b.collision_layer = LAYER
	b.collision_mask = 1 | LAYER
	b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	b.freeze = true               # спит, пока не тронут
	b.contact_monitor = true
	b.max_contacts_reported = 2
	b.continuous_cd = true
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = k[0].max(Vector3.ONE * 0.035)
	shape.shape = bs
	b.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = model(kind)
	view.visibility_range_end = 45.0
	b.add_child(view)
	b.set_meta("item", items.size())
	b.set_meta("kind", kind)
	b.position = at + Vector3.UP * (main.world.base_y + k[0].y / 2.0)
	main.world.add_child(b)
	b.rotation.y = turn
	b.set_meta("home", b.global_transform)
	b.body_entered.connect(_bump.bind(items.size()))
	items.append(b)


func add_note(title: String, text: String, at: Vector3, turn := 0.0, sound := "") -> void:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.3, 0.12, 0.36)
	shape.shape = bs
	body.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = Look.prop("note", [[Vector3(0.21, 0.003, 0.29), Vector3.ZERO, "paper"], [Vector3(0.15, 0.001, 0.008), Vector3(0, 0.002, -0.08), "black"], [Vector3(0.16, 0.001, 0.006), Vector3(0, 0.002, -0.04), "black"], [Vector3(0.14, 0.001, 0.006), Vector3(-0.01, 0.002, -0.01), "black"], [Vector3(0.16, 0.001, 0.006), Vector3(0, 0.002, 0.02), "black"], [Vector3(0.1, 0.001, 0.006), Vector3(-0.03, 0.002, 0.05), "black"]])
	view.visibility_range_end = 30.0
	body.add_child(view)
	body.set_meta("note", notes.size())
	main.world.add_child(body)
	body.position = at + Vector3.UP * (main.world.base_y + 0.004)
	body.rotation.y = turn
	notes.append({"title": title, "text": text, "node": body, "sound": sound})
	if sound != "":
		view.mesh = model("reelbox")
		view.position.y = 0.0


## Белая карточка на столе, просто вид.
func paper_at(at: Vector3) -> void:
	var v := MeshInstance3D.new()
	v.mesh = Look.prop("card", [[Vector3(0.24, 0.004, 0.10), Vector3.ZERO, "dial"], [Vector3(0.24, 0.10, 0.004), Vector3(0, 0.0, -0.03), "dial", Vector3(0.9, 0, 0)]])
	main.world.add_child(v)
	v.position = at


# --- Игрок смотрит и трогает ------------------------------------------------

## Подсказка и действие под прицелом. Возвращает true, если под рукой что-то есть.
func look(p: Node3D) -> void:
	var mine: int = held.get(p.id, -1)
	var hit := _ray(p)
	var door: int = hit.collider.get_meta("door", -1) if hit else -1
	if mine >= 0:
		if Input.is_action_just_pressed("throw") and main.controls_on:
			release(p, true)
			return
		if door < 0:                                 # дверь открывается и с вещью в руке
			p.hint = "ЛКМ: бросить %s   E: поставить" % _whom(items[mine].get_meta("kind"))
			if Input.is_action_just_pressed("use"):
				release(p, false)
			return
	if hit.is_empty():
		return
	var c: Object = hit.collider
	if door >= 0:
		if doors[door].locked:
			p.hint = "Заперто"
			if Input.is_action_just_pressed("use"):
				p.touch(doors[door].root)
				doors[door].root.locked_try()
			return
		p.hint = "E: закрыть дверь" if doors[door].open else "E: открыть дверь"
		if Input.is_action_just_pressed("use"):
			request_door.rpc_id(1, door, Input.is_action_pressed("run"))
	elif c.has_meta("item"):
		p.hint = "E: взять %s" % _whom(c.get_meta("kind"))
		if Input.is_action_just_pressed("use"):
			p.hands.reach()
			request_take.rpc_id(1, c.get_meta("item"))
	elif c.has_meta("note"):
		p.hint = "E: слушать плёнку" if notes[c.get_meta("note")].sound != "" else "E: прочитать"
		if Input.is_action_just_pressed("use"):
			p.hands.reach()
			request_read.rpc_id(1, c.get_meta("note"))
			main.ui.show_note(notes[c.get_meta("note")])


func _ray(p: Node3D) -> Dictionary:
	var from: Vector3 = p.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - p.camera.global_transform.basis.z * REACH, 1 | LAYER)
	return main.world.get_world_3d().direct_space_state.intersect_ray(q)


func _whom(kind: String) -> String:
	return ASK.get(kind, KINDS[kind][4])


## Насколько замедляет ноша: 1 свободно, меньше тяжело.
func burden(id: int) -> float:
	if helpers.has(id):
		return 0.85
	if not holding(id) in HEAVY:
		return 1.0
	return 0.85 if helpers.values().has(id) or _grisha_helps(id) else 0.34


## Одному помогает Гриша, если он рядом.
func _grisha_helps(id: int) -> bool:
	var g = main.story.grisha
	return main.players.size() == 1 and is_instance_valid(g) and g.let_out and g.global_position.distance_to(main.players[id].global_position) < 4.0


## Рядом друг тащит тяжёлое: держи E, чтобы взяться с другой стороны.
func help(p: Node3D) -> bool:
	if helpers.has(p.id):
		var who = main.players.get(helpers[p.id])
		if not Input.is_action_pressed("use") or not who or not holding(who.id) in HEAVY or who.global_position.distance_to(p.global_position) > 2.6:
			request_help.rpc_id(1, 0)
		else:
			p.hint = "Несёте вдвоём. Держись рядом"
		return true
	if holding(p.id) != "":
		if holding(p.id) in HEAVY and burden(p.id) < 0.5:
			p.hint = "Тяжело одному. Пусть друг подойдёт и возьмётся (держать E)" if main.players.size() > 1 else "Тяжело одному. Подожди Гришу или тащи"
		return false
	for o in main.players.values():
		if o != p and o.is_active() and holding(o.id) in HEAVY and not helpers.values().has(o.id) and o.global_position.distance_to(p.global_position) < 2.0:
			p.hint = "Держи E: взяться за аккумулятор с другой стороны"
			if Input.is_action_just_pressed("use"):
				request_help.rpc_id(1, o.id)
			return true
	return false


@rpc("any_peer", "call_local", "reliable")
func request_help(who: int) -> void:
	if multiplayer.is_server() and main.playing and (who == 0 or main.players.has(who) and holding(who) in HEAVY):
		_helps.rpc(main._sender(), who)


@rpc("authority", "call_local", "reliable")
func _helps(id: int, who: int) -> void:
	if who == 0:
		helpers.erase(id)
	else:
		helpers[id] = who
		main.world.sound_at("rustle", main.players[who].global_position + Vector3.UP, -8.0, 14.0)


func holding(id: int) -> String:
	return items[held[id]].get_meta("kind") if held.has(id) else ""


## Где держит вещь: у себя перед глазами, у друга в правой кисти.
func _grip(p: Node3D) -> Transform3D:
	if p.camera:
		return p.camera.global_transform * p.hands.item_place(holding(p.id))
	return p.global_transform * main.local_player().hands.carried(holding(p.id), p.crouching)[1]


func release(p: Node3D, throw_it: bool) -> void:
	var t := _grip(p)
	var v := Vector3.ZERO
	if p.camera:
		var fwd: Vector3 = -p.camera.global_transform.basis.z
		var from: Vector3 = p.camera.global_position
		# Не проталкиваем вещь сквозь стену
		var q := PhysicsRayQueryParameters3D.create(from, t.origin, 1)
		var wall: Dictionary = main.world.get_world_3d().direct_space_state.intersect_ray(q)
		if wall:
			t.origin = wall.position + wall.normal * 0.2
		v = fwd * 11.5 + Vector3.UP * 1.6 + p.velocity * 0.6 if throw_it else fwd * 0.8
		p.hands.swing(throw_it)
	request_release.rpc_id(1, t, v)


# --- Сеть -------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_door(i: int, fast: bool) -> void:
	var p = main.players.get(main._sender())
	if multiplayer.is_server() and main.playing and p and p.is_active() and i >= 0 and i < doors.size() and not doors[i].locked and p.global_position.distance_to(doors[i].mid) < 5.0:
		_door.rpc(i, not doors[i].open, fast, p.id)


## who: кто открыл, его рука тянется к ручке. 0: сама.
@rpc("authority", "call_local", "reliable")
func _door(i: int, open: bool, fast: bool, who := 0) -> void:
	if i >= doors.size() or not main.playing:
		return
	var d: Dictionary = doors[i]
	d.open = open
	d.root.go(open, fast)
	if main.players.has(who):
		main.players[who].touch(d.root)
	if multiplayer.is_server():
		main.make_noise(d.mid + Vector3.UP * 1.4, 24.0 if fast else 7.0, main.Kind.IMPACT)


@rpc("any_peer", "call_local", "reliable")
func request_take(i: int) -> void:
	var id: int = main._sender()
	var p = main.players.get(id)
	if not multiplayer.is_server() or not main.playing or not p or not p.is_active() or held.has(id) or held.values().has(i) or i < 0 or i >= items.size() or not items[i].visible:
		return
	if p.global_position.distance_to(items[i].global_position) < 4.5:
		_taken.rpc(i, id)


@rpc("authority", "call_local", "reliable")
func _taken(i: int, id: int) -> void:
	if i >= items.size():
		return
	held[id] = i
	items[i].freeze = true
	items[i].collision_layer = 0
	(items[i].get_child(1) as MeshInstance3D).layers = 2 if id == multiplayer.get_unique_id() else 1
	main.world.sound_at("rustle", items[i].global_position, -14.0, 10.0)


@rpc("any_peer", "call_local", "reliable")
func request_release(at: Transform3D, v: Vector3) -> void:
	var id: int = main._sender()
	var p = main.players.get(id)
	if multiplayer.is_server() and held.has(id) and p and at.origin.distance_to(p.global_position) < 4.0:
		_released.rpc(id, at, v.limit_length(16.0))


@rpc("authority", "call_local", "reliable")
func _released(id: int, at: Transform3D, v: Vector3) -> void:
	if not held.has(id):
		return
	var b := items[held[id]]
	held.erase(id)
	b.global_transform = at.orthonormalized()
	b.collision_layer = LAYER
	(b.get_child(1) as MeshInstance3D).layers = 1
	(b.get_child(1) as MeshInstance3D).visible = true
	b.freeze = not multiplayer.is_server()            # летает у хоста, остальные смотрят
	b.linear_velocity = v
	b.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-6, 6)) if v.length() > 3.0 else Vector3.ZERO
	b.sleeping = false
	b.set_meta("fast", v.length())


@rpc("authority", "unreliable")
func _moved(data: Array) -> void:
	for m in data:
		if m[0] < items.size() and not held.values().has(m[0]):
			items[m[0]].global_transform = items[m[0]].global_transform.interpolate_with(m[1], 0.6)


## Удар: громкость зависит от скорости. Монстр идёт проверить, что упало.
func _bump(_what: Node, i: int) -> void:
	if not multiplayer.is_server() or not main.playing or i >= items.size():
		return
	var b := items[i]
	# Сразу после удара скорость уже другая, поэтому берём и ту, что была до него
	var hard := maxf(b.linear_velocity.length(), b.get_meta("fast", 0.0))
	if hard < 1.6 or b.freeze or Time.get_ticks_msec() - int(b.get_meta("last", 0)) < 160:
		return
	b.set_meta("last", Time.get_ticks_msec())
	b.set_meta("fast", 0.0)
	var k: Array = KINDS[b.get_meta("kind")]
	_hit.rpc(i, b.global_position, clampf(hard / 10.0, 0.1, 1.0), k[3] and hard > 4.5)


@rpc("authority", "call_local", "reliable")
func _hit(i: int, at: Vector3, power: float, broken: bool) -> void:
	if i >= items.size() or not main.playing:
		return
	var name_: String = "glass" if broken else Sfx.any("drop_" + DROPS.get(items[i].get_meta("kind"), items[i].get_meta("kind")), 2)
	main.world.sound_at(name_, at, lerpf(-14.0, 2.0, power), 60.0, randf_range(0.93, 1.07))
	if broken:
		items[i].visible = false
		items[i].freeze = true
		items[i].collision_layer = 0
	if multiplayer.is_server():
		main.make_noise(at, lerpf(8.0, 30.0, power) + (6.0 if broken else 0.0), main.Kind.IMPACT)


@rpc("any_peer", "call_local", "reliable")
func request_read(i: int) -> void:
	if multiplayer.is_server() and i >= 0 and i < notes.size() and not read.has(i):
		_read.rpc(i)


@rpc("authority", "call_local", "reliable")
func _read(i: int) -> void:
	if not read.has(i):
		read.append(i)
		main.world.sound_at("paper", notes[i].node.global_position, -8.0, 14.0)
		if notes[i].sound != "":
			main.story.play_line(notes[i].sound, notes[i].node.global_position, "Запись")
		main.ui.journal_news()


@rpc("authority", "call_local", "reliable")
func lightning(where: Vector3, late: float, soft: bool) -> void:
	if main.playing and main.story.active and main.world.weather:
		main.world.weather.strike(where, late, soft)


## Вещь потратили: топливо залито.
@rpc("authority", "call_local", "reliable")
func use_up(i: int) -> void:
	for id in held.keys():
		if held[id] == i:
			held.erase(id)
	items[i].visible = false
	items[i].freeze = true
	items[i].collision_layer = 0


## Игрок вышел: то, что нёс, падает там, где он стоял.
func peer_left(id: int) -> void:
	helpers.erase(id)
	if multiplayer.is_server() and held.has(id):
		_released.rpc(id, items[held[id]].global_transform, Vector3.ZERO)


func find(kind: String) -> int:
	for i in items.size():
		if items[i].get_meta("kind") == kind and items[i].visible:
			return i
	return -1


func _physics_process(delta: float) -> void:
	if not main.playing or items.is_empty():
		return
	for id in held.keys():
		var p = main.players.get(id)
		if not p or not p.is_active() or main.world.riding:
			if multiplayer.is_server():
				_released.rpc(id, items[held[id]].global_transform, Vector3.ZERO)
			continue
		items[held[id]].global_transform = _grip(p)
		(items[held[id]].get_child(1) as MeshInstance3D).visible = p.camera == null      # свою вещь рисует hands.gd прямо в ладони
	if not multiplayer.is_server():
		return
	for b in items:
		if not b.freeze:
			b.set_meta("fast", maxf(b.linear_velocity.length(), b.get_meta("fast", 0.0) - 14.0 * delta))      # помним скорость до удара
	_send -= delta
	if _send <= 0.0:
		_send = 0.06
		var data := []
		for i in items.size():
			if not items[i].freeze and not items[i].sleeping:
				var at := items[i].global_position
				var ground: float = main.world.height(at.x, at.z)
				if at.y < ground - 0.04 and Vector2(at.x - Station.LIFT.x, at.z - Station.LIFT.z).length() > 4.0:      # ушла под землю: сразу кладём сверху
					items[i].linear_velocity = Vector3.ZERO
					items[i].angular_velocity = Vector3.ZERO
					items[i].global_position.y = ground + 0.12
				elif at.y < ground - 3.0:                       # упала в шахту: возвращаем на место
					items[i].linear_velocity = Vector3.ZERO
					items[i].global_transform = items[i].get_meta("home")
				data.append([i, items[i].global_transform])
		if data.size() and main.players.size() > 1:
			_moved.rpc(data.slice(0, 12))
	# Монстр двери не открывает, он их вышибает
	_slam -= delta
	var m = main.monster
	if _slam <= 0.0 and m.visible and m.is_physics_processing():
		for i in doors.size():
			if not doors[i].open and not doors[i].locked and Vector2(doors[i].mid.x - m.global_position.x, doors[i].mid.z - m.global_position.z).length() < 1.9:
				_slam = 0.5
				_door.rpc(i, true, true)
