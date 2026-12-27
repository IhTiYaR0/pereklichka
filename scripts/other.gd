extends Node
## Та сторона: куда попадает тот, кого поймали. Серая пустая станция, друзей не видно, но слышно их шаги.
## Можно стучать и хлопать дверями: друзья услышат, а чудовище пойдёт на стук. Так и пойманный помогает.
## Один вернётся сам: надо дойти до своей койки. Узел: /root/Main/Other.

const Sfx = preload("res://scripts/sfx.gd")
const PlayerBody = preload("res://scripts/player_body.gd")
const Crawler = preload("res://scripts/crawler_body.gd")
const SPEED := 2.5
const ALONE_AFTER := 45.0       # столько ждём друзей, потом можно вернуться самому

var main: Node
var on := false
var body: CharacterBody3D
var time := 0.0
var hint := ""
var _cam: Camera3D
var _hum: AudioStreamPlayer
var _light: OmniLight3D
var _mark: OmniLight3D
var _shade: PlayerBody          # тот, кто здесь живёт
var _shade_step := 0.0
var _knock := 0.0
var _start := Vector3.ZERO
var _step := 0.0
var _back := 0.0


func _ready() -> void:
	_hum = AudioStreamPlayer.new()
	_hum.stream = Sfx.get_sound("other", true)
	_hum.bus = "Game"
	_hum.volume_db = -14.0
	add_child(_hum)


func clear() -> void:
	on = false
	_hum.stop()
	body = null
	_shade = null
	hint = ""


## Меня поймали. from: где это случилось.
func enter(from: Vector3) -> void:
	if on or not main.story.active:
		return
	on = true
	time = 0.0
	_back = 0.0
	var me: Node3D = main.local_player()
	if from.distance_to(me.global_position) < 14.0:       # слишком близко к койке: начнём подальше
		for spot in ["generator", "breaker", "music"]:
			var at: Vector3 = main.world.spots[spot]
			var q := Vector3(at.x, 0, at.z) + Vector3(0, 0, -2.0)
			if main.world.nav.is_free(q) and q.distance_to(me.global_position) > 14.0:
				from = q
				break
	_start = _free(from)
	body = CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.7
	shape.position.y = 0.86
	body.add_child(shape)
	_cam = Camera3D.new()
	_cam.fov = me.camera.fov
	_cam.position.y = 1.6
	_cam.cull_mask = me.camera.cull_mask & ~2
	body.add_child(_cam)
	_light = OmniLight3D.new()                     # серая мгла вокруг: видно на несколько шагов
	_light.light_color = Color(0.75, 0.80, 0.85)
	_light.omni_range = 15.0
	_light.light_energy = 1.9
	_light.position.y = 2.0
	body.add_child(_light)
	main.world.add_child(body)
	body.global_position = _start
	_cam.make_current()
	_mark = OmniLight3D.new()                      # своя койка светится издалека
	_mark.light_color = Color(1.0, 0.75, 0.45)
	_mark.omni_range = 9.0
	_mark.light_energy = 3.0
	main.world.add_child(_mark)
	_mark.global_position = me.global_position + Vector3.UP * 1.3
	_shade = PlayerBody.new()
	_shade.color = me.COLORS[me.index % me.COLORS.size()]
	main.world.add_child(_shade)
	_shade.put_on(Crawler.hollow())
	_place_shade()
	_film(1.0)
	_hum.play()


func _free(at: Vector3) -> Vector3:
	var path: PackedVector2Array = main.world.nav.find_path(at, at)
	var q := Vector3(path[0].x, 0, path[0].y) if path.size() else at
	q.y = main.world.height(q.x, q.z) + 0.15
	return q


func _place_shade() -> void:
	for i in 20:
		var a := randf() * TAU
		var at := body.global_position + Vector3(cos(a), 0, sin(a)) * 17.0
		if absf(at.x) < 44.0 and at.z < 48.0 and at.z > -54.0 and main.world.nav.is_free(at):
			at.y = main.world.height(at.x, at.z)
			_shade.global_position = at
			return


## Разбудили или дошёл сам.
func leave() -> void:
	if not on:
		return
	on = false
	hint = ""
	_hum.stop()
	_film(0.0)
	for n in [body, _mark, _shade]:
		if is_instance_valid(n):
			n.queue_free()
	body = null
	_shade = null
	var me = main.local_player()
	if me and me.camera:
		me.camera.make_current()
	for p in main.players.values():
		if not p.is_local() and not p.escaped:
			p.visible = true
	if main.story.scares:
		main.story.scares.hit("breath", -3.0)
		main.story.scares._dark = 0.8


func _film(k: float) -> void:
	if main.world and main.world._film:
		main.world._film.set_shader_parameter("other", k)


func _physics_process(delta: float) -> void:
	if not on:
		return
	var me = main.local_player()
	if not main.playing or not me or not me.downed or not is_instance_valid(body):
		leave()
		return
	time += delta
	_knock -= delta
	hint = ""
	for p in main.players.values():               # живых отсюда не видно
		if p != me:
			p.visible = false
	body.rotation.y = me.rotation.y
	_cam.rotation.x = me._pitch
	var dir := Input.get_vector("left", "right", "forward", "back") if main.controls_on else Vector2.ZERO
	var want := body.global_transform.basis * Vector3(dir.x, 0, dir.y) * SPEED
	body.velocity.x = move_toward(body.velocity.x, want.x, delta * 9.0)
	body.velocity.z = move_toward(body.velocity.z, want.z, delta * 9.0)
	body.velocity.y -= 18.0 * delta
	var before := body.global_position
	body.move_and_slide()
	if body.global_position.y < -6.0:
		body.global_position = _start
	_step += Vector2(body.global_position.x - before.x, body.global_position.z - before.z).length()
	if _step > 1.7:
		_step = 0.0
		main.world.sound_at(Sfx.any(main.world.step_kind(body.global_position), 8), body.global_position, -12.0, 10.0, 0.6)
	_mark.light_energy = 3.0 + sin(time * 2.2)
	_haunt()
	_walk_shade(delta)
	# Своя койка
	var gap := Vector2(body.global_position.x - me.global_position.x, body.global_position.z - me.global_position.z).length()
	if main.can_wake_alone(me) and gap < 2.6:
		hint = "Держи E: проснуться"
		_back = _back + delta if Input.is_action_pressed("use") else 0.0
		me.revive_progress = clampf(_back / 1.5, 0.0, 1.0)
		if _back > 1.5:
			_back = 0.0
			me.revive_progress = 0.0
			main.request_wake.rpc_id(1)
	else:
		_back = 0.0
		me.revive_progress = 0.0
	if hint == "":
		hint = "Найди себя" if main.can_wake_alone(me) else "Друзья тебя не видят, но слышат стук (E). На стук идёт и чудовище"


## Стукнуть или хлопнуть дверью.
func _haunt() -> void:
	var best := -1
	var near := 2.3
	for i in main.things.doors.size():
		var d: Dictionary = main.things.doors[i]
		var gap := Vector2(d.mid.x - body.global_position.x, d.mid.z - body.global_position.z).length()
		if gap < near:                               # запертые здесь не держат
			near = gap
			best = i
	if best >= 0:
		hint = "Заперто" if main.things.doors[best].locked else ("E: закрыть дверь" if main.things.doors[best].open else "E: открыть дверь")
	if Input.is_action_just_pressed("use") and main.controls_on and _knock <= 0.0 and _back <= 0.0:
		_knock = 1.6
		request_haunt.rpc_id(1, best, body.global_position)


@rpc("any_peer", "call_local", "reliable")
func request_haunt(door: int, at: Vector3) -> void:
	var p = main.players.get(main._sender())
	if not multiplayer.is_server() or not main.playing or not main.story.active or not p or not p.downed or not at.is_finite() or absf(at.x) > 80.0 or absf(at.z) > 80.0:
		return
	if door >= 0 and door < main.things.doors.size() and not main.things.doors[door].locked:
		main.things._door.rpc(door, not main.things.doors[door].open, false)      # спокойно, но друзья увидят, что дверь открылась сама
	else:
		_heard.rpc(at + Vector3.UP * 1.2)
	main.monster.hear(at, 30.0)


@rpc("authority", "call_local", "reliable")
func _heard(at: Vector3) -> void:
	if main.playing and main.world:
		main.world.sound_at("knock_%d" % (randi() % 2), at, 3.0, 42.0, 0.9)


## Ходит за тобой, пока не догонит. Догнал: ты снова в начале.
func _walk_shade(delta: float) -> void:
	if not is_instance_valid(_shade):
		return
	var to := body.global_position - _shade.global_position
	to.y = 0.0
	var seen: bool = (-_cam.global_transform.basis.z).dot(-to.normalized()) > 0.8
	var speed := 0.0 if time < 6.0 else (0.75 if seen else 1.75)
	var path: PackedVector2Array = main.world.nav.find_path(_shade.global_position, body.global_position) if Engine.get_physics_frames() % 20 == 0 else PackedVector2Array()
	if path.size() > 1:
		_shade.set_meta("next", path[mini(2, path.size() - 1)])
	var next: Vector2 = _shade.get_meta("next", Vector2(body.global_position.x, body.global_position.z))
	var d := next - Vector2(_shade.global_position.x, _shade.global_position.z)
	if d.length() > 0.1:
		_shade.global_position += Vector3(d.x, 0, d.y).normalized() * minf(speed * delta, d.length())
	_shade.global_position.y = lerpf(_shade.global_position.y, main.story.scares._floor(_shade.global_position), minf(1.0, delta * 8.0))
	var yaw := atan2(-to.x, -to.z)
	_shade.move(Vector3(0, 0, -speed), yaw, false, false, delta)
	_shade.rotation.y = yaw
	_shade_step += delta * speed
	if _shade_step > 0.8:
		_shade_step = 0.0
		main.world.sound_at(Sfx.any(main.world.step_kind(_shade.global_position), 8), _shade.global_position, -4.0, 16.0, 0.7)
	if to.length() < 1.2:
		main.story.scares.hit("sting", 0.0)
		main.story.scares.hit("shriek", -4.0)
		main.story.scares._dark = 1.0
		body.global_position = _start
		time = 0.0
		_place_shade()
