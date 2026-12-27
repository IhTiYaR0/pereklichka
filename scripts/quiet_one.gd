extends Node3D
## Тихий. Приходит к тому, кто долго один и молчит, и забирает голос.
## Проходит сквозь стены, его не слышно, волна его не освещает.
## Думает только хост. Прогоняет голос друга, а в одиночной игре свой.

const FROM_LEVEL := 2         # в первую ночь выходит только на третьем имени
const ALONE := 7.0            # друг ближе этого: ты не один
const PATIENCE_DAY := 80.0    # сколько можно молчать
const PATIENCE_NIGHT := 50.0
const START := 21.0           # откуда выходит, м
const SPEED := 1.35
const REACH := 1.3
const FREEZE := 4.0           # сам заговорил: он замер, но не ушёл
const REST := 45.0            # после ухода не приходит столько
const MUTE := 60.0            # на сколько забирает голос

var main: Node
var target := 0               # номер игрока, 0 никто
var silence := {}             # номер игрока -> сколько секунд тишины
var _rest := 40.0
var _freeze := 0.0
var _send := 0.0
var _goal := Vector3.ZERO


func _ready() -> void:
	visible = false
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/quiet.gdshader")
	# Рост ребёнка, но шея и руки длиннее, чем надо
	_limb(Vector3(-0.09, 0, 0), Vector3(-0.08, 0.72, 0), 0.055, m)
	_limb(Vector3(0.09, 0, 0), Vector3(0.08, 0.72, 0), 0.055, m)
	_limb(Vector3(0, 0.68, 0), Vector3(0, 1.12, 0), 0.13, m)
	_limb(Vector3(0, 1.1, 0), Vector3(0, 1.36, 0), 0.035, m)
	_limb(Vector3(-0.17, 1.12, 0), Vector3(-0.24, 0.42, 0.02), 0.035, m)
	_limb(Vector3(0.17, 1.12, 0), Vector3(0.24, 0.42, 0.02), 0.035, m)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.14
	ball.height = 0.32
	head.mesh = ball
	head.material_override = m
	head.position.y = 1.5
	add_child(head)


func _limb(a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var node := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = a.distance_to(b) + r * 2.0
	c.radial_segments = 12
	node.mesh = c
	node.material_override = m
	add_child(node)
	node.position = (a + b) / 2.0
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())


## Кто-то сказал что-то вслух. Слова монстра сюда не попадают.
func heard(speaker: int, pos: Vector3, radius: float) -> void:
	for id in main.players:
		var p: Node3D = main.players[id]
		if not _reaches(p, pos, radius):
			continue
		silence[id] = 0.0
		if id != target:
			continue
		if speaker != id or main.players.size() == 1:
			_leave()
		else:
			_freeze = FREEZE


func _reaches(p: Node3D, pos: Vector3, radius: float) -> bool:
	if p.global_position.distance_to(pos) <= radius:
		return true
	return p.radio > 0 and main._speakers_of(p.radio).any(func(i): return pos.distance_to(main.world.Camp.SPEAKERS[i]) <= radius + 8.0)


func _physics_process(delta: float) -> void:
	if not main.playing:
		return
	if multiplayer.is_server():
		_think(delta)
	elif visible:
		global_position = global_position.lerp(_goal, minf(1.0, delta * 8.0))
	if visible:
		var me: Node3D = main.players.get(target)
		if me:
			var d := me.global_position - global_position
			rotation.y = atan2(-d.x, -d.z)


func _think(delta: float) -> void:
	_rest -= delta
	_freeze -= delta
	if main.is_over():
		if target != 0:
			_leave()
		return
	if target == 0:
		if main.level() >= FROM_LEVEL:
			_wait_for_silence(delta)
		return
	var p: Node3D = main.players.get(target)
	if not p or not p.is_active():
		_leave()
		return
	var way: Vector3 = (p.global_position - global_position) * Vector3(1, 0, 1)
	if _freeze <= 0.0:
		global_position += way.normalized() * minf(SPEED * delta, way.length())
	if way.length() < REACH:
		main.take_voice(target)
		_leave()
		return
	_send -= delta
	if _send <= 0.0:
		_send = 0.1
		main.sync_quiet.rpc(global_position)


func _wait_for_silence(delta: float) -> void:
	var patience := lerpf(PATIENCE_DAY, PATIENCE_NIGHT, main.night_factor()) * (0.5 if main.rule == "restless" else 1.0)
	var victim := 0
	for id in main.players:
		var p: Node3D = main.players[id]
		if not p.is_active() or p.is_mute():
			silence[id] = 0.0
			continue
		var friend: bool = main.players.values().any(func(o): return o != p and o.is_active() and o.global_position.distance_to(p.global_position) < ALONE)
		if not friend:
			silence[id] = silence.get(id, 0.0) + delta
		if silence.get(id, 0.0) > patience and (victim == 0 or silence[id] > silence[victim]):
			victim = id
	if victim != 0 and _rest <= 0.0:
		var p: Node3D = main.players[victim]
		# Выходит из-за спины
		var back := p.global_transform.basis.z.rotated(Vector3.UP, randf_range(-0.7, 0.7)) * Vector3(1, 0, 1)
		main.quiet_comes.rpc(victim, p.global_position * Vector3(1, 0, 1) + back.normalized() * START)


func _leave() -> void:
	_rest = REST
	silence[target] = 0.0
	main.quiet_comes.rpc(0, Vector3.ZERO)


## Пришло от хоста всем: к кому он идёт, 0 значит ушёл.
func appear(id: int, pos: Vector3) -> void:
	target = id
	visible = id != 0
	if id != 0:
		global_position = pos
		_goal = pos


func set_remote(pos: Vector3) -> void:
	_goal = pos
