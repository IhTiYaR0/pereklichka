extends Node3D
## Ползун. Боится света и любит спины: подкрадывается рывками, пока на него не светят.
## Посветили: замер, а потом удирает. Лампа рядом его не подпускает. Не увидели: прыгает, гасит фонарь и кричит на всю станцию.
## Сам не уносит, но на крик приходит тот, кто уносит. Решает хост, живёт в /root/Main/Fear.

const Body = preload("res://scripts/crawler_body.gd")
enum Act { HIDE, STALK, FROZEN, RUSH, FLEE }
const LIGHT := 15.0            # докуда достаёт луч, чтобы его остановить
const LAMP := 6.5              # ближе к керосиновой лампе не подойдёт

var main: Node
var act := Act.HIDE
var prey := 0
var _body: Body
var _time := 0.0
var _burst := 0.0
var _lit := 0.0
var _path := PackedVector2Array()
var _next := 0
var _again := 0.0
var _send := 0.0
var _to := Vector3.ZERO
var _yaw := 0.0
var _goal := Vector3.ZERO
var _click := 1.0
var _wait := 6.0
var _stuck := 0.0


func _ready() -> void:
	_body = Body.new()
	add_child(_body)
	visible = false


func sync(pos: Vector3, yaw: float, now: int, who: int) -> void:
	if pos.distance_to(global_position) > 5.0:
		global_position = pos
	_to = pos
	_yaw = yaw
	act = now as Act
	prey = who


func _physics_process(delta: float) -> void:
	if not main.playing or not main.story.active:
		return
	if multiplayer.is_server():
		_think(delta)
		_send -= delta
		if _send <= 0.0:
			_send = 0.06
			main.fear.crawler_at.rpc(global_position, _yaw, act, prey)
	else:
		global_position = global_position.lerp(_to, minf(1.0, delta * 14.0))
	visible = act != Act.HIDE
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, delta * 10.0))
	var v = main.players.get(prey)
	_body.watch = v.global_position + Vector3.UP * 1.5 if v else Vector3.INF
	_body.low = 1.0 if act == Act.STALK and _body.speed() < 0.4 else (0.55 if act == Act.FROZEN else 0.0)
	if visible:                                  # трещит суставами: по звуку можно понять, где он
		_click -= delta * (2.2 if _body.speed() > 1.0 else 1.0)
		if _click <= 0.0:
			_click = randf_range(0.7, 1.9)
			main.world.sound_at("chitter", global_position + Vector3.UP * 0.5, -5.0, 17.0, randf_range(0.85, 1.15))


func _think(delta: float) -> void:
	_time += delta
	var here: Array = main.players.values().filter(func(p): return p.is_active() and not main.story.in_cage(p))
	if act == Act.HIDE:
		_wait -= delta
		if _wait <= 0.0 and here.size() and not is_instance_valid(main.fear.phantom) and main.fear._rest <= 0.0:
			_wait = 5.0
			_come_out(here)
		return
	var v = main.players.get(prey)
	if act != Act.FLEE and (not v or not v.is_active() or main.story.in_cage(v) or _time > 60.0):
		_flee()
		return
	if act != Act.FLEE and _is_lit():
		if act != Act.FROZEN:
			act = Act.FROZEN
			main.fear.crawler_sound.rpc("hiss", global_position)
			_lit = 0.0
		_lit += delta
		if _lit > (1.5 if main.gear.sparks.is_empty() else 0.45):      # вспышка пугает сразу
			main.fear.crawler_sound.rpc("wail", global_position)
			_flee()
		return
	match act:
		Act.FROZEN:                              # отвели свет раньше времени: сразу бросается
			act = Act.RUSH if global_position.distance_to(v.global_position) < 11.0 else Act.STALK
			_burst = 0.0
		Act.STALK:
			_burst -= delta
			var gap := global_position.distance_to(v.global_position)
			if _burst > 0.0:
				_walk(v.global_position, 3.3, delta)
			elif _burst < -randf_range(0.7, 2.4):
				_burst = randf_range(0.5, 1.3)
			else:
				_face(v.global_position)
			if gap < 6.5 and _time > 7.0 and _sees(v):
				act = Act.RUSH
				main.fear.crawler_sound.rpc("chitter", global_position)
		Act.RUSH:
			_walk(v.global_position, 5.6, delta)
			if global_position.distance_to(v.global_position) < 1.35:
				main.fear.crawler_jump.rpc(v.id)
				main.fear.stir(v.id, 0.9)
				main.make_noise(global_position + Vector3.UP, 34.0, main.Kind.MONSTER)
				main.monster.hear(global_position, 60.0)
				_flee()
		Act.FLEE:
			_walk(_goal, 6.8, delta)
			var seen := here.any(func(p): return p.global_position.distance_to(global_position) < 13.0 and _sees(p))
			if _time > 2.0 and not seen or _time > 7.0:
				act = Act.HIDE
				# Чем больше людей, тем чаще выходит
				_wait = randf_range(38.0, 60.0) / (1.0 + 0.12 * (main.players.size() - 1))


## Вылезает из темноты за спиной у того, кто дальше от света и от своих.
func _come_out(here: Array) -> void:
	here.sort_custom(func(a, b): return main.fear._lonely(a) > main.fear._lonely(b))
	for v in here:
		if _near_lamp(v.global_position) or v.safe > 0.0:
			continue
		var at: Vector3 = main.fear.Phantom.birthplace(main, v)
		if at == Vector3.INF:
			continue
		prey = v.id
		global_position = at
		_face(v.global_position)
		rotation.y = _yaw
		act = Act.STALK
		_time = 0.0
		_burst = 0.0
		_path.clear()
		_again = 0.0
		return


func _flee() -> void:
	act = Act.FLEE
	_time = 0.0
	_again = 0.0
	var best := -1.0
	for i in 12:
		var a := i * TAU / 12.0
		var at := global_position + Vector3(cos(a), 0, sin(a)) * 22.0
		if absf(at.x) > 44.0 or at.z > 48.0 or at.z < -54.0 or not main.world.nav.is_free(at):
			continue
		var far := 99.0
		for p in main.players.values():
			far = minf(far, p.global_position.distance_to(at))
		if far > best:
			best = far
			_goal = at


func _near_lamp(at: Vector3) -> bool:
	return main.players.values().any(func(p): return p.is_active() and main.gear.lit.get(p.id, false) and main.gear.shines(p.id) and not main.gear.sparks.has(p.id) and p.global_position.distance_to(at) < LAMP)


## Светит ли на него хоть кто-нибудь.
func _is_lit() -> bool:
	if _near_lamp(global_position):
		return true
	var mid := global_position + Vector3.UP * 0.6
	for p in main.players.values():
		if not p.is_active() or not p._torch.visible or p._torch_level < 0.5:
			continue
		var eye: Vector3 = p.global_position + Vector3.UP * (0.95 if p.crouching else 1.6)
		var to := mid - eye
		var look := Basis(Vector3.UP, p.rotation.y) * Basis(Vector3.RIGHT, p._pitch) * Vector3.FORWARD
		if to.length() < LIGHT and look.dot(to.normalized()) > 0.90 and _clear(eye, mid):
			return true
	return false


func _sees(p: Node3D) -> bool:
	return _clear(p.global_position + Vector3.UP * 1.3, global_position + Vector3.UP * 0.6)


func _clear(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _face(at: Vector3) -> void:
	_yaw = atan2(global_position.x - at.x, global_position.z - at.z)


func _walk(at: Vector3, speed: float, delta: float) -> void:
	_again -= delta
	if _again <= 0.0:
		_again = 0.4
		_path = main.world.nav.find_path(global_position, at)
		_next = 0
	var here := Vector2(global_position.x, global_position.z)
	while _next < _path.size() - 1 and here.distance_to(_path[_next]) < 0.7:
		_next += 1
	if _path.is_empty():
		return
	var d := _path[_next] - here
	if d.length() > 0.1:
		var step := d.normalized() * minf(speed * delta, d.length())
		global_position += Vector3(step.x, 0, step.y)
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.y), minf(1.0, delta * 9.0))
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, global_position + Vector3.DOWN * 2.5, 1))
	global_position.y = lerpf(global_position.y, hit.position.y if hit else main.world.height(global_position.x, global_position.z), minf(1.0, delta * 12.0))
	for i in main.things.doors.size():
		var door: Dictionary = main.things.doors[i]
		if not door.open and Vector2(door.mid.x - global_position.x, door.mid.z - global_position.z).length() < 1.4:
			if door.locked:
				_flee()
			else:
				main.things._door.rpc(i, true, true)
			return
