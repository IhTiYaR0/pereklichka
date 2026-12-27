extends CharacterBody3D
## Монстр. Думает только на сервере: ночью почти слепой, но отлично слышит.

const Body = preload("res://scripts/monster_body.gd")

enum State { WANDER, HUNT, CHASE, RETREAT, GRAB, CARRY, TUCK, LEAVE }

const CATCH_DISTANCE := 1.5
const EDGE := 95.0            # дальше к забору не ходит
const LISTEN_TIME := 0.5     # замер и наклонил голову, прежде чем бежать на звук
const GRAB_TIME := 1.2
const GRAB_HIT := 0.95       # на этой секунде жертва падает
const GRAB_DISTANCE := 1.75  # чтобы лицо оказалось прямо перед игроком
const CARRY_SPEED := 4.8
const CHASE_LONG := 9.0      # дольше не гонится, выдыхается
const CALM := 40.0           # передышка после погони или захвата
const LAKE := Vector3(66, 0, 62)
const CARRY_LONG := 16.0     # дольше не несёт: если никто не видит, уже в спальне
const DROP_SHOUT := 36.0     # крик друга такой силы рядом заставит бросить
const HEARING := 1.3          # во сколько раз дальше радиуса волны он слышит

var main: Node
var state := State.WANDER
var goal := Vector3.ZERO
var _timer := 0.0             # сколько ещё держать текущее состояние
var _prey: Node3D
var _step := 0.0
var _growl := 0.0
var _send := 0.0
var _stuck := 0.0
var _pace := 0.0              # настоящая скорость, чтобы ноги не скользили
var _dodge := 0.0
var _dodge_side := 1.0
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_target := false
var _listen := 0.0
var _path := PackedVector2Array()
var _path_goal := Vector3.INF
var _path_time := 0.0
var _hit_done := false
var _bed := 0
var _chase := 0.0             # сколько уже гонится
var _calm := 0.0
var _talk := 0.0              # стоит и «зовёт»
var _mimic_in := randf_range(45.0, 70.0)
var _gone := false
var _body: Node3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 2.6
	shape.shape = capsule
	shape.position.y = 1.3
	add_child(shape)
	_body = Body.new()
	add_child(_body)
	main.world.wave_materials.append_array(_body.wave_materials())
	goal = global_position


func head_position() -> Vector3:
	return global_position + Vector3.UP * Body.HEAD_HEIGHT - global_transform.basis.z * 0.55


func hear(pos: Vector3, radius: float) -> void:
	if state == State.CARRY:
		if radius >= DROP_SHOUT and global_position.distance_to(pos) < 11.0:
			main.carry_player(_prey.id, false)     # бросил и повернулся к тому, кто кричал
			state = State.HUNT
			goal = Vector3(pos.x, 0, pos.z)
			_timer = 8.0
		return
	if state == State.CHASE or state == State.RETREAT or state == State.GRAB or state == State.TUCK or state == State.LEAVE:
		return
	if global_position.distance_to(pos) <= radius * HEARING * (1.35 if main.rule == "keen" else 1.0) * (1.0 + 0.1 * main.round):
		if state == State.WANDER:
			_listen = LISTEN_TIME
		state = State.HUNT
		goal = Vector3(pos.x, 0, pos.z)
		_timer = maxf(14.0, _flat_distance(goal) / 2.5)      # издалека идти дольше


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		if _has_target:
			global_position = global_position.lerp(_target_pos, minf(1.0, delta * 12.0))
			rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 12.0))
		return
	if not main.playing:
		return
	_think(delta)
	_walk(delta)
	_send -= delta
	if _send <= 0.0:
		_send = 0.05
		main.sync_monster.rpc(main.next_seq(), global_position, rotation.y, _body.pose, _pace)


func _think(delta: float) -> void:
	_timer -= delta
	_calm -= delta
	_chase = _chase + delta if state == State.CHASE else 0.0
	if state in [State.WANDER, State.HUNT, State.CHASE]:
		var seen := _find_visible()
		if seen:
			_prey = seen
			state = State.CHASE
			_timer = 2.5          # столько помнит жертву, потеряв из виду
	match state:
		State.CHASE:
			if _timer <= 0.0 or not is_instance_valid(_prey) or not _prey.is_active():
				state = State.WANDER
				_timer = 0.0
				_calm = CALM * (1.0 - 0.25 * main.round)
				return
			if _chase > CHASE_LONG and global_position.distance_to(_prey.global_position) > 2.6:
				_prey.safe = 5.0          # упустил: стоит, слушает и уходит
				state = State.WANDER
				_timer = 3.0
				goal = global_position
				_calm = CALM * (1.0 - 0.25 * main.round)
				return
			goal = _prey.global_position
			if global_position.distance_to(goal) < CATCH_DISTANCE:
				_start_grab()
		State.GRAB:
			if _timer <= GRAB_TIME - GRAB_HIT and not _hit_done:
				_hit_done = true
				if _has_prey() and _prey.grabbed:
					main.carry_player(_prey.id, true)
			if _timer <= 0.0:
				if _has_prey() and _prey.carried:
					state = State.CARRY
					_timer = CARRY_LONG
					_bed = main.free_bed()
					goal = main.world.bedside(main.world.beds[_bed])
				else:
					_go_away()
		State.CARRY:
			if not _has_prey() or not _prey.carried:
				_go_away()
			elif _arrived() or _timer <= 0.0 and not _is_seen():
				if not _arrived():
					global_position = main.world.bedside(main.world.beds[_bed])
				main.catch_player(_prey.id, _bed)
				state = State.TUCK
				_timer = 5.0           # поправляет одеяло
		State.TUCK:
			if _timer <= 0.0:
				_go_away()
		State.LEAVE:
			if not _gone and _flat_distance(LAKE) < 2.0:
				_gone = true
				main.monster_gone.rpc()
		State.HUNT, State.RETREAT:
			if _timer <= 0.0 or _arrived():
				if state == State.HUNT and _timer > 0.0:
					main.check_speaker(goal)
				state = State.WANDER
				_timer = 3.0      # постоит и послушает
				goal = global_position
		State.WANDER:
			_try_mimic(delta)
			if _timer <= 0.0 and _talk <= 0.0:
				goal = _wander_point()
				_timer = randf_range(10.0, 16.0)


func _has_prey() -> bool:
	return is_instance_valid(_prey) and main.players.has(_prey.id)


func _go_away() -> void:
	var away := global_transform.basis.z * 35.0
	goal = _inside(global_position + away.rotated(Vector3.UP, randf_range(-0.8, 0.8)))
	state = State.RETREAT
	_timer = 10.0
	_calm = CALM * (1.0 - 0.25 * main.round)


## Видит ли его кто-нибудь из свободных игроков.
func _is_seen() -> bool:
	return main.players.values().any(func(p): return p.is_active() and p.global_position.distance_to(global_position) < 35.0)


## Зовёт ближайшего игрока голосом кого-то другого.
func _try_mimic(delta: float) -> void:
	_talk -= delta
	if main.level() >= 1:          # в самом начале ещё не зовёт
		_mimic_in -= delta
	if _mimic_in > 0.0:
		return
	_mimic_in = randf_range(5.0, 9.0)            # не вышло, попробуем чуть позже
	var near: Node3D = null
	for p in main.players.values():
		if p.is_active() and (not near or p.global_position.distance_to(global_position) < near.global_position.distance_to(global_position)):
			near = p
	if not near:
		return
	var d: float = near.global_position.distance_to(global_position)
	if d < 9.0 or d > 34.0:
		return
	var others: Array = main.players.values().filter(func(p): return p != near)
	var taken := others.filter(func(p): return p.downed)      # лучше всего голос того, кого унёс
	var voice: Node = taken.pick_random() if taken.size() else (others.pick_random() if others.size() else near)
	main.mimic(voice.id)
	_talk = 3.0
	goal = global_position
	_mimic_in = randf_range(30.0, 55.0)


func _start_grab() -> void:
	state = State.GRAB
	_timer = GRAB_TIME
	_hit_done = false
	velocity = Vector3.ZERO
	var dir: Vector3 = (_prey.global_position - global_position) * Vector3(1, 0, 1)
	dir = dir.normalized() if dir.length() > 0.05 else -global_transform.basis.z
	rotation.y = atan2(-dir.x, -dir.z)
	var spot: Vector3 = _prey.global_position - dir * GRAB_DISTANCE
	move_and_collide((spot - global_position) * Vector3(1, 0, 1))
	main.grab_player(_prey.id)
	main.make_noise(global_position + Vector3.UP * 2.0, 30.0, main.Kind.MONSTER)


func _find_visible() -> Node3D:
	var sight := lerpf(10.0, 4.5, main.night_factor())
	var best: Node3D = null
	for p in main.players.values():
		if not p.is_active() or p.safe > 0.0:
			continue
		var d := global_position.distance_to(p.global_position)
		var far := sight * 0.6 if p.crouching else sight
		if main.gear.shines(p.id):                  # огонь в темноте видно издалека
			far = maxf(far, 13.0)
		if d > far:
			continue
		var ray := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 2.0, p.global_position + Vector3.UP * 0.9, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			best = p
			sight = d
	return best


## Бродит вокруг случайного игрока, но не прямо к нему.
func _wander_point() -> Vector3:
	var alive: Array = main.players.values().filter(func(p): return p.is_active())
	var center := Vector3.ZERO
	if not alive.is_empty():
		center = alive.pick_random().global_position
	var far := randf_range(45.0, 75.0) if _calm > 0.0 else randf_range(18.0, 48.0)
	if main.players.size() == 1:           # одному достаётся всё его внимание, поэтому ходит дальше
		far = randf_range(60.0, 95.0) if _calm > 0.0 else randf_range(30.0, 65.0)
	return _inside(center + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * far)


func _inside(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -EDGE, EDGE), 0, clampf(p.z, -EDGE, EDGE))


func _arrived() -> bool:
	if _flat_distance(goal) < 1.2:
		return true
	# Цель за стеной: ближе уже не подойти
	return _path_goal == goal and not _path.is_empty() and _flat_distance(Vector3(_path[-1].x, 0, _path[-1].y)) < 0.7


func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Куда шагнуть сейчас, чтобы обойти стены и пройти в дверь.
func _next_point(delta: float) -> Vector3:
	_path_time -= delta
	# Стены не двигаются, поэтому ищем заново, только когда сдвинулась цель или застряли
	if _path_time <= 0.0 and _path_goal.distance_to(goal) > 0.8:
		_path_time = 0.35
		_path_goal = goal
		_path = main.world.nav.find_path(global_position, goal)
	while _path.size() > 1 and _flat_distance(Vector3(_path[0].x, 0, _path[0].y)) < 0.55:
		_path.remove_at(0)
	if _path.is_empty() or _flat_distance(goal) < 0.9:
		return goal
	return Vector3(_path[0].x, 0, _path[0].y)


func _walk(delta: float) -> void:
	_listen -= delta
	if state == State.GRAB:
		_pace = 0.0
		_body.show_pose(Body.Pose.GRAB, 0.0)
		return
	var night: float = main.night_factor()
	var speed := 0.0
	match state:
		State.WANDER: speed = 1.5
		State.HUNT: speed = lerpf(2.6, 3.6, night)
		State.CHASE: speed = lerpf(3.4, 4.15, night)
		State.RETREAT: speed = 5.0
		State.LEAVE: speed = 0.0 if _gone else 1.7
		State.CARRY: speed = CARRY_SPEED
	var point := _next_point(delta)
	var dir := Vector3(point.x - global_position.x, 0, point.z - global_position.z)
	if _flat_distance(goal) < 0.6 or _path.size() <= 1 and dir.length() < 0.3 or (_listen > 0.0 and state == State.HUNT):
		dir = Vector3.ZERO
	dir = dir.normalized()
	# Упёрся в дерево: немного обходим сбоку
	_dodge -= delta
	if _dodge > 0.0:
		dir = dir.rotated(Vector3.UP, _dodge_side * 1.2)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y -= 18.0 * delta
	var before := global_position
	move_and_slide()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 8.0))
		_stuck = _stuck + delta if moved < speed * delta * 0.4 else 0.0
		if _stuck > 0.25:
			_stuck = 0.0
			_dodge = 0.7
			_dodge_side = -_dodge_side
			_path_goal = Vector3.INF
	_pace = lerpf(_pace, moved / delta, minf(1.0, delta * 8.0))
	if _listen > 0.0 and state == State.HUNT:
		_body.show_pose(Body.Pose.LISTEN, 0.0)
	elif _talk > 0.0 and state == State.WANDER:
		_body.show_pose(Body.Pose.LISTEN, 0.0)
	elif _pace < 0.4:
		_body.show_pose(Body.Pose.IDLE, 0.0)
	else:
		_body.show_pose(Body.Pose.WALK if state == State.WANDER or state == State.LEAVE else Body.Pose.RUN, _pace)
	# Его шаги и рык тоже видны волнами
	_step += moved
	if _step > 2.4:
		_step = 0.0
		main.make_noise(global_position + Vector3.UP * 0.1, 12.0 if state == State.WANDER else 18.0, main.Kind.MONSTER)
	_growl -= delta
	if state == State.CHASE and _growl <= 0.0:
		_growl = 3.0
		main.make_noise(global_position + Vector3.UP * 2.0, 30.0, main.Kind.MONSTER)


## Последняя ночь: он услышал своё имя и идёт обратно к озеру.
func leave_forever() -> void:
	state = State.LEAVE
	_prey = null
	_talk = 0.0
	goal = LAKE


func sink() -> void:
	create_tween().tween_property(_body, "position:y", -3.2, 6.0)


func set_remote_state(pos: Vector3, yaw: float, pose: int, pace: float) -> void:
	_body.show_pose(pose, pace)
	_target_pos = pos
	_target_yaw = yaw
	_has_target = true
