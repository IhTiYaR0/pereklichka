extends Node3D
## Одна железная дверь: створка на петлях, ручка, наличник, движение, звук.
## Узел стоит на петле и сам поворачивается. Твёрдая всегда, даже пока едет: игрока отодвигает, а зажать не может, ждёт.
## Когда открывать, решает things.gd у хоста. Как едет, каждый считает у себя.

const Look = preload("res://scripts/look.gd")
const LATCH := 0.17            # сначала нажимают ручку, потом створка трогается
const OPEN := 1.05
const SHUT := 0.95
const KICK := 0.27             # распахнуть плечом
const SLAM := 0.21
const LEAF := 0.045            # половина толщины
const BODY := 0.37             # половина ширины игрока

var main: Node
var yaw := 0.0
var swing := 1.7
var wide := 1.7
var handle: Node3D
var body: AnimatableBody3D
var _goal := 0.0               # 0 закрыта, 1 открыта
var _k := 0.0                  # где сейчас
var _from := 0.0
var _time := -1.0              # сколько уже едет, меньше нуля стоит
var _fast := false
var _after := 0.0              # дрожит, остановившись
var _press := 0.0
var _rattle := 0.0
var _creak: AudioStreamPlayer3D
var _held := 0.0               # сколько упирается в человека


func build(tall: float, thick: float, number: int, open: bool) -> CollisionShape3D:
	var s := signf(swing)                              # в эту сторону (−Z·s) открывается
	var z := LEAF * s                                  # створка утоплена в проём, петля на краю стены
	var w := wide - 0.05
	var x := 0.025 + w / 2.0
	var parts := [
		[Vector3(w, tall - 0.05, 0.05), Vector3(x, tall / 2.0, z), "paint"],
		[Vector3(w, 0.09, 0.064), Vector3(x, tall - 0.075, z), "paint"], [Vector3(0.09, tall - 0.06, 0.064), Vector3(0.07, tall / 2.0, z), "paint"], [Vector3(0.09, tall - 0.06, 0.064), Vector3(wide - 0.07, tall / 2.0, z), "paint"],
		[Vector3(w - 0.18, 0.08, 0.064), Vector3(x, 1.32, z), "paint"], [Vector3(w - 0.06, 0.34, 0.068), Vector3(x, 0.20, z), "iron"],            # отбойник снизу
		[Vector3(0.40, 0.32, 0.066), Vector3(x, 1.78, z), "iron"], [Vector3(0.32, 0.24, 0.074), Vector3(x, 1.78, z), "pane"],
		[Vector3(0.10, 0.27, 0.074), Vector3(wide - 0.115, 1.06, z), "iron"], [Vector3(0.012, 0.022, 0.078), Vector3(wide - 0.115, 0.975, z), "black"]]
	for side in [-1.0, 1.0]:                           # прутья на окошке, заклёпки
		for i in 3:
			parts.append([Vector3(0.012, 0.27, 0.012), Vector3(x - 0.09 + i * 0.09, 1.78, z + side * 0.043), "iron", Vector3.ZERO, "o"])
		for i in 7:
			parts.append([Vector3(0.011, 0.008, 0.008), Vector3(0.12 + (wide - 0.24) * i / 6.0, 0.34, z + side * 0.037), "tin", Vector3(PI / 2 * side, 0, 0), "o"])
	for y in [0.32, tall / 2.0, tall - 0.32]:          # петли
		parts.append([Vector3(0.017, 0.17, 0.017), Vector3(0, y, 0), "iron", Vector3.ZERO, "o"])
		parts.append([Vector3(0.13, 0.11, 0.008), Vector3(0.07, y, z - s * 0.036), "iron"])
	var view := MeshInstance3D.new()
	view.mesh = Look.prop("leaf%.2f_%.2f_%d" % [wide, tall, s], parts)
	view.visibility_range_end = 70.0
	add_child(view)
	handle = Node3D.new()
	add_child(handle)
	handle.position = Vector3(wide - 0.115, 1.10, z)
	var lever := MeshInstance3D.new()
	lever.mesh = Look.prop("lever_handle", [[Vector3(0.011, 0.17, 0.011), Vector3.ZERO, "tin", Vector3(PI / 2, 0, 0), "o"],
		[Vector3(0.010, 0.135, 0.012), Vector3(-0.062, 0, 0.083), "tin", Vector3(0, 0, PI / 2), "o"], [Vector3(0.010, 0.135, 0.012), Vector3(-0.062, 0, -0.083), "tin", Vector3(0, 0, PI / 2), "o"],
		[Vector3(0.026, 0.008, 0.026), Vector3(0, 0, 0.040), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.026, 0.008, 0.026), Vector3(0, 0, -0.040), "tin", Vector3(PI / 2, 0, 0), "o"]])
	lever.visibility_range_end = 30.0
	handle.add_child(lever)
	body = AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 1 | 8
	body.set_meta("door", number)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, tall - 0.03, LEAF * 1.7)
	shape.shape = bs
	shape.position = Vector3(x, tall / 2.0, z)
	body.add_child(shape)
	add_child(body)
	# Наличник по обе стороны стены стоит на месте, поэтому он не ребёнок створки
	var trim := []
	for side in [-1.0, 1.0]:
		var f: float = side * (thick / 2.0 + 0.012)
		trim.append([Vector3(0.10, tall + 0.10, 0.026), Vector3(-0.055, tall / 2.0 + 0.05, f), "iron"])
		trim.append([Vector3(0.10, tall + 0.10, 0.026), Vector3(wide + 0.055, tall / 2.0 + 0.05, f), "iron"])
		trim.append([Vector3(wide + 0.21, 0.10, 0.026), Vector3(wide / 2.0, tall + 0.05, f), "iron"])
	trim.append([Vector3(wide, 0.02, thick), Vector3(wide / 2.0, 0.01, 0), "iron"])                              # порог
	var frame := MeshInstance3D.new()
	frame.mesh = Look.prop("doorframe%.2f_%.2f_%.2f" % [wide, tall, thick], trim)
	frame.set_meta("air", true)
	get_parent().add_child(frame)
	frame.transform = Transform3D(Basis(Vector3.UP, yaw), position + Vector3(0, 0, s * thick / 2.0).rotated(Vector3.UP, yaw))
	_creak = AudioStreamPlayer3D.new()
	_creak.bus = "World"
	_creak.add_to_group("heard")
	_creak.unit_size = 3.2
	_creak.max_distance = 26.0
	add_child(_creak)
	_creak.position = Vector3(0.05, 1.4, 0)
	_k = 1.0 if open else 0.0
	_goal = _k
	rotation.y = yaw + swing * _k
	_path(open)
	return shape


## Сказать карте проходов, где теперь стоит створка.
func _path(open: bool) -> void:
	var tip := global_position + Vector3.RIGHT.rotated(Vector3.UP, yaw + swing) * wide
	main.world.nav.leaf(body.get_meta("door"), open, Vector2(global_position.x, global_position.z), Vector2(tip.x, tip.z))


func moving() -> bool:
	return _time >= 0.0


func go(open: bool, fast: bool) -> void:
	_goal = 1.0 if open else 0.0
	_path(open)
	_from = _k
	_fast = fast
	_time = 0.0
	_after = 0.0
	_held = 0.0
	if main.monster and not body.get_collision_exceptions().has(main.monster):
		body.add_collision_exception_with(main.monster)
		main.monster.add_collision_exception_with(body)
	if fast:
		_say("bash_%d" % (randi() % 2) if open else "whoosh", 0.0 if open else -8.0, 60.0)
	else:
		if absf(_k - _goal) > 0.9 and open:            # из закрытой: щёлкнул язычок замка
			_press = 1.0
			_say("latch_%d" % (randi() % 3), -5.0, 22.0)
		_creak.stream = load("res://scripts/sfx.gd").get_sound("door_creak_%d" % (randi() % 4))
		_creak.pitch_scale = randf_range(0.92, 1.08)
		_creak.volume_db = -3.0
		get_tree().create_timer(LATCH if open else 0.05).timeout.connect(func():
			if is_inside_tree() and moving():
				_creak.play())
	set_physics_process(true)


## Заперта: дёрнули ручку, створка стукнула в замке.
func locked_try() -> void:
	_press = 1.0
	_rattle = 1.0
	_say("locked_%d" % (randi() % 2), -3.0, 22.0)
	set_physics_process(true)


func grip() -> Vector3:
	return handle.global_position


func _say(what: String, volume: float, far: float) -> void:
	main.world.sound_at("door_" + what, handle.global_position, volume, far, randf_range(0.97, 1.03))


## Доля пути по времени. Спокойно: тяжело трогается, плавно доходит. Рывком: летит и бьётся.
func _curve(t: float) -> float:
	if _fast:
		var u := clampf(t / (KICK if _goal > 0.5 else SLAM), 0.0, 1.0)
		return 1.0 - pow(1.0 - u, 1.6) if _goal > 0.5 else pow(u, 1.5)
	if _goal > 0.5:
		var u := clampf((t - LATCH) / OPEN, 0.0, 1.0)
		var go_ := u * u * (3.0 - 2.0 * u)
		return lerpf(pow(go_, 1.25), 1.0 - pow(1.0 - u, 2.4), 0.45 * u)
	var u := clampf(t / SHUT, 0.0, 1.0)
	return 0.62 * u * u * (3.0 - 2.0 * u) + 0.38 * pow(u, 2.2)              # к раме подходит с ходу, щёлкает


func _physics_process(delta: float) -> void:
	_press = move_toward(_press, 0.0, delta * 2.6)
	_rattle = move_toward(_rattle, 0.0, delta * 2.8)
	handle.rotation.z = 0.62 * sin(clampf(_press * 1.25, 0.0, 1.0) * PI) if _press > 0.0 else 0.0
	var shake := 0.0
	if _time >= 0.0:
		_time += delta
		var next := lerpf(_from, _goal, _curve(_time))
		if absf(next - _k) > 0.0 and _hits_someone(next):
			_time -= delta                             # подождёт, пока отойдёт
			_held += delta
			_creak.stream_paused = true
			if _held > 0.25:
				_from = _k
				_time = LATCH if _goal > 0.5 and not _fast else 0.0
		else:
			_held = 0.0
			_creak.stream_paused = false
			_k = next
			if _curve(_time) >= 1.0:
				_stop()
	elif _after > 0.0:                                 # отскок от упора или дрожь в раме
		_after = maxf(0.0, _after - delta)
		var t := 0.7 - _after
		shake = (0.050 if _fast else 0.010) * exp(-7.0 * t) * absf(sin(t * (15.0 if _goal > 0.5 else 34.0))) * (-1.0 if _goal > 0.5 else 0.25)
	elif _press <= 0.0 and _rattle <= 0.0:
		if main.monster and is_instance_valid(main.monster):
			body.remove_collision_exception_with(main.monster)
			main.monster.remove_collision_exception_with(body)
		set_physics_process(false)
	if _rattle > 0.0:
		shake += 0.006 * _rattle * sin(_rattle * 60.0) * signf(swing) / absf(swing)
	rotation.y = yaw + swing * (_k + shake)


func _stop() -> void:
	_time = -1.0
	_k = _goal
	_after = 0.7
	_creak.stop()
	if _goal > 0.5:
		if _fast:
			_say("stop", 1.0, 40.0)
		else:
			_say("stop", -13.0, 16.0)
	else:
		_say("slam_%d" % (randi() % 2) if _fast else "shut_%d" % (randi() % 3), 1.0 if _fast else -4.0, 70.0 if _fast else 28.0)
		_press = 0.45


## Створка на пути у моего игрока: плавно отодвигаем. Некуда: дверь ждёт.
func _hits_someone(next: float) -> bool:
	var p: Node3D = main.other.body if main.other.on else main.local_player()
	if not is_instance_valid(p) or not main.other.on and not p.is_active():
		return false
	var turn := Transform3D(Basis(Vector3.UP, yaw + swing * next), global_position)
	var way := -signf((next - _k) * swing)             # куда едет створка по своему Z
	var at := turn.affine_inverse() * p.global_position
	if at.y > 2.6 or at.y < -1.6 or at.x < -0.15:
		return false
	var past := maxf(0.0, at.x - (wide - 0.025))       # за краем створки остаётся только угол
	if past >= BODY:
		return false
	var reach := LEAF * 0.85 + sqrt(BODY * BODY - past * past)
	var z := (at.z - LEAF * signf(swing)) * way
	if z < -0.12 or z >= reach:
		return false
	p.move_and_collide(turn.basis * Vector3(0, 0, way * (reach - z + 0.005)))
	at = turn.affine_inverse() * p.global_position
	return (at.z - LEAF * signf(swing)) * way < reach - 0.05
