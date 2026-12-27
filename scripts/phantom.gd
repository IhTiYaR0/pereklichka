extends Node3D
## Фантом: копия живого игрока. Та же куртка, имя, рост, фонарь, его привычка двигаться и его настоящие фразы.
## Подходит, зовёт за собой. Выдают его мелочи: шагов не слышно, на плане его нет, а в микрофоне вместо сердца гул.
## Решает хост.

const Body = preload("res://scripts/player_body.gd")
const Crawler = preload("res://scripts/crawler_body.gd")
enum Act { COME, STAND, LEAD, LEAVE }

var main: Node
var who := 1                    # кого копирует
var victim := 1                 # кого обманывает
var act := Act.COME
var time := 0.0
var _body: Body
var _label: Label3D
var _beam: SpotLight3D
var _glass: StandardMaterial3D
var _yaw := 0.0
var _pitch := 0.0
var _last := Vector3.ZERO
var _pace := Vector3.ZERO
var _to := Vector3.ZERO
var _path := PackedVector2Array()
var _next := 0
var _again := 0.0
var _send := 0.0
var _say := 2.5
var _said := 0
var _goal := Vector3.INF
var _seen := 0.0
var _sending := false
var _over := false


## Место за спиной или за углом, откуда жертва его ещё не видит.
static func birthplace(m: Node, v: Node3D) -> Vector3:
	var fwd: Vector3 = (-v.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
	for i in 24:
		var at: Vector3 = v.global_position + fwd.rotated(Vector3.UP, randf_range(1.2, 5.0)) * randf_range(11.0, 19.0)
		at.y = m.world.height(at.x, at.z) + 0.05
		if not m.world.nav.is_free(at):
			continue
		var ray := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 1.6, at + Vector3.UP * 1.4, 1)
		var hidden: bool = not m.world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		var path: PackedVector2Array = m.world.nav.find_path(at, v.global_position)
		if path.size() > 2 and path.size() < 90 and (hidden or fwd.dot((at - v.global_position).normalized()) < -0.1):
			return at
	return Vector3.INF


func _ready() -> void:
	var p: Node3D = main.players[who]
	_body = Body.new()
	_body.color = p.COLORS[p.index % p.COLORS.size()]
	add_child(_body)
	_body.put_on(Crawler.hollow())
	_body.hollow.visible = false
	_glass = StandardMaterial3D.new()
	_glass.emission_enabled = true
	_glass.emission = Color(1.0, 0.88, 0.66)
	_body.give_lamp(_glass)
	_label = Label3D.new()
	_label.text = p.player_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.shaded = true
	_label.font_size = 40
	_label.position.y = 2.1
	add_child(_label)
	_beam = SpotLight3D.new()
	_beam.light_color = p._torch.light_color
	_beam.spot_range = 24.0
	_beam.spot_angle = p._torch.spot_angle
	_beam.light_projector = p._torch.light_projector
	_beam.shadow_enabled = true
	_beam.light_energy = 0.0
	add_child(_beam)
	_last = global_position
	_to = global_position


func sync(pos: Vector3, yaw: float, pitch: float) -> void:
	_to = pos
	_yaw = yaw
	_pitch = pitch


func _physics_process(delta: float) -> void:
	if not main.playing or _over:
		return
	time += delta
	if multiplayer.is_server():
		_think(delta)
		_send -= delta
		if _send <= 0.0:
			_send = 0.08
			main.fear.phantom_at.rpc(global_position, _yaw, _pitch)
	else:
		global_position = global_position.lerp(_to, minf(1.0, delta * 11.0))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, delta * 8.0))
	var v := (global_position - _last) / maxf(delta, 0.001)
	_last = global_position
	_pace = _pace.lerp(v if v.length() < 12.0 else Vector3.ZERO, minf(1.0, delta * 10.0))
	# Издали это друг. Вплотную видно, что лица нет
	var me = main.local_player()
	if me and me.camera and me.is_active():
		_body.hollow.visible = me.global_position.distance_to(global_position) < 4.3
	_body.pitch = _pitch
	_body.move(_pace * global_transform.basis, rotation.y, false, false, delta)
	var on: bool = main.story.torches
	_glass.emission_energy_multiplier = 3.0 if on else 0.0
	_beam.light_energy = 13.0 if on else 0.0
	if _body._arm_lamp > 0.5:
		_beam.global_transform = _body.lamp.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.098, -0.13))


func _think(delta: float) -> void:
	var v = main.players.get(victim)
	if not v or not v.is_active() or not main.players.has(who):
		main.fear.phantom_end.rpc(0)
		return
	var gap: float = global_position.distance_to(v.global_position)
	var s = main.players[who]
	# Настоящий вышел прямо на копию: она не остаётся
	if s != v and s.global_position.distance_to(global_position) < 7.0 or time > 75.0:
		main.fear.phantom_end.rpc(0)
		return
	_say -= delta
	if _say <= 0.0 and gap < 24.0:
		_say = randf_range(6.0, 9.5)
		_said += 1
		main.fear.phantom_speak.rpc()
	# Держит голову как тот, кого копирует: повторяет его взгляд с опозданием
	_pitch = lerpf(_pitch, clampf(s._pitch, -0.6, 0.5) if act != Act.LEAD else 0.0, minf(1.0, delta * 1.5))
	match act:
		Act.COME:
			_walk(v.global_position, 2.1, delta)
			if gap < 6.0:
				act = Act.STAND
				time = maxf(time, 0.0)
				_seen = 0.0
		Act.STAND:
			_yaw = atan2(global_position.x - v.global_position.x, global_position.z - v.global_position.z)
			_seen += delta
			if _seen > 5.0:
				act = Act.LEAD
				_goal = _lure(v)
		Act.LEAD:                              # отходит и оглядывается: иди сюда
			if gap < 9.0:
				_walk(_goal, 1.9, delta)
			else:
				_yaw = atan2(global_position.x - v.global_position.x, global_position.z - v.global_position.z)
				_seen += delta
				if _seen > 26.0:
					main.fear.phantom_end.rpc(0)
	if gap < 2.3 and act != Act.COME or gap < 1.6:
		main.fear.phantom_end.rpc(victim)


## Уводит от остальных: туда, где дальше всего от людей.
func _lure(v: Node3D) -> Vector3:
	var best: Vector3 = global_position
	var far := -1.0
	for i in 14:
		var a := i * TAU / 14.0
		var at: Vector3 = v.global_position + Vector3(cos(a), 0, sin(a)) * 24.0
		if absf(at.x) > 44.0 or at.z > 48.0 or at.z < -54.0 or not main.world.nav.is_free(at):
			continue
		var d := 99.0
		for p in main.players.values():
			if p != v:
				d = minf(d, p.global_position.distance_to(at))
		if d > far:
			far = d
			best = at
	return best


func _walk(at: Vector3, speed: float, delta: float) -> void:
	_again -= delta
	if _again <= 0.0:
		_again = 0.5
		_path = main.world.nav.find_path(global_position, at)
		_next = 0
	var here := Vector2(global_position.x, global_position.z)
	while _next < _path.size() - 1 and here.distance_to(_path[_next]) < 0.7:
		_next += 1
	if _path.is_empty():
		return
	var d := _path[_next] - here
	if d.length() > 0.12:
		var step := d.normalized() * minf(speed * delta, d.length())
		global_position += Vector3(step.x, 0, step.y)
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.y), minf(1.0, delta * 5.0))
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.2, global_position + Vector3.DOWN * 2.5, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	global_position.y = lerpf(global_position.y, hit.position.y if hit else main.world.height(global_position.x, global_position.z), minf(1.0, delta * 12.0))
	for i in main.things.doors.size():
		var door: Dictionary = main.things.doors[i]
		if not door.open and not door.locked and Vector2(door.mid.x - global_position.x, door.mid.z - global_position.z).length() < 1.3:
			main.things._door.rpc(i, true, false)


# --- Голос ------------------------------------------------------------------------------

## Работает у того, чей голос берём: шлёт свою недавнюю чистую фразу.
func send_phrase() -> void:
	if _sending:
		return
	var phrase: Array = main.good_phrase()
	if phrase.is_empty():
		return
	_sending = true
	var home := self
	for data in phrase:
		if not is_instance_valid(home) or _over:
			return
		main.fear.phantom_voice.rpc(data)
		await get_tree().create_timer(main.Codec.FRAME_TIME).timeout
	if is_instance_valid(home):
		_sending = false


func hear(data: PackedByteArray) -> void:
	var out = main._voice_of(main.PHANTOM_VOICE)
	out.speaker_at = global_position + Vector3.UP * 1.6
	out.move_to(out.speaker_at)
	out.receive(-1, data, 26.0, 0)


# --- Развязка ---------------------------------------------------------------------------

func finish(caught: int) -> void:
	if _over:
		return
	_over = true
	var sc: Node3D = main.story.scares
	if caught == multiplayer.get_unique_id():
		sc.lunge(1.7, "hollow", _body.color)
	elif caught != 0:
		main.world.sound_at("scream_%d" % (randi() % 3), global_position + Vector3.UP * 1.6, 4.0, 60.0)
	else:                                      # медленно уходит в пол
		main.world.sound_at("under", global_position, -4.0, 26.0)
	if multiplayer.is_server():
		main.fear._rest = randf_range(30.0, 42.0)
		if caught != 0:
			main.fear.stir(caught, 0.8)
			main.make_noise(global_position + Vector3.UP, 34.0, main.Kind.MONSTER)
	_beam.visible = false
	_label.visible = false
	if caught != 0:
		queue_free()
		return
	var t := create_tween()
	t.tween_property(_body, "position:y", -2.2, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)
