extends Node3D
## Испуги. Всё это видит и слышит только сам игрок: волн и шума для монстра нет.

const Sfx = preload("res://scripts/sfx.gd")
const PlayerBody = preload("res://scripts/player_body.gd")
const MonsterBody = preload("res://scripts/monster_body.gd")
const CrawlerBody = preload("res://scripts/crawler_body.gd")

var main: Node
var _shake := 0.0
var _dark := 0.0              # насколько темнеют края: страх
var _heart: AudioStreamPlayer
var _chase: AudioStreamPlayer
var _figures: Array[Dictionary] = []
var _calm := 0.0              # чтобы удар от встречи не повторялся подряд


func _ready() -> void:
	_heart = _flat("heart")
	_chase = _flat("chase")


func _flat(name_: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = Sfx.get_sound(name_, true)
	a.bus = "Game"
	a.volume_db = -60.0
	add_child(a)
	return a


func hit(name_: String, volume := 2.0, pitch := 1.0) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = Sfx.get_sound(name_)
	a.bus = "Game"
	a.volume_db = volume
	a.pitch_scale = pitch
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


func shake(power: float) -> void:
	_shake = maxf(_shake, power)


## Лицо вплотную. Самый громкий испуг, поэтому редкий.
## what: beast, crawler или hollow (фантом в куртке цвета color).
func lunge(from := 7.0, what := "beast", color := Color.WHITE) -> void:
	var me = main.local_player()
	if not me or not me.camera:
		return
	var body: Node3D = {"beast": MonsterBody, "crawler": CrawlerBody, "hollow": PlayerBody}[what].new()
	if what == "hollow":
		body.color = color
	main.world.add_child(body)
	if what == "beast":
		main.world.wave_materials.append_array(body.wave_materials())
	else:
		if what == "hollow":
			body.put_on(CrawlerBody.hollow())
			body.show_pose("grabbed")
		var glow := OmniLight3D.new()                # чтобы было видно, кто это, и в полной темноте
		glow.light_color = Color(1.0, 0.86, 0.72)
		glow.omni_range = 3.5
		glow.light_energy = 0.45
		me.camera.add_child(glow)
		glow.position = Vector3(0.45, -0.35, 0.0)
		get_tree().create_timer(0.75).timeout.connect(glow.queue_free)
	var fwd: Vector3 = -me.camera.global_transform.basis.z * Vector3(1, 0, 1)
	fwd = fwd.normalized() if fwd.length() > 0.1 else -me.global_transform.basis.z
	var room := 0.0                                  # впереди стена: он выйдет оттуда, где есть место
	var best := fwd
	for i in 9:
		var d := fwd.rotated(Vector3.UP, (1 if i % 2 else -1) * ceilf(i / 2.0) * 0.75)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(me.camera.global_position, me.camera.global_position + d * 2.6, 1))
		var free: float = me.camera.global_position.distance_to(hit.position) if hit else 2.6
		if free > room + 0.3:
			room = free
			best = d
		if room > 2.2:
			break
	fwd = best
	from = minf(from, maxf(0.7, room - 0.5)) if room < 2.5 else from
	_figures.append({"node": body, "kind": "lunge", "time": 0.0, "from": from, "dir": fwd})
	if what == "beast":
		body.show_pose(MonsterBody.Pose.GRAB, 0.0)
		if body._anim:
			body._anim.seek(0.38, true)
			body._anim.pause()
	main.score.hush(14.0)
	hit("scream_%d" % (randi() % 3), 4.0)
	hit("sting", 0.0)
	shake(1.0)
	_dark = 1.0


## Кто-то в такой же куртке, как у тебя, стоит в тумане. Подойдёшь, и его нет.
func watcher(at: Vector3) -> void:
	var me = main.local_player()
	if not me:
		return
	var body := PlayerBody.new()
	body.color = me.COLORS[me.index % me.COLORS.size()]
	main.world.add_child(body)
	body.global_position = at
	_figures.append({"node": body, "kind": "watcher", "time": 0.0})


## Фигура в мире. still: человек в куртке игрока id (-1: в моей), flash: видна только в молнии, lit: чудовище при свете.
func figure(kind: String, at: Vector3, id: int, life: float) -> void:
	var me = main.local_player()
	if not me:
		return
	at.y = _floor(at)
	var body: Node3D
	if kind == "still":
		body = PlayerBody.new()
		var p = main.players.get(id, me)
		body.color = me.COLORS[p.index % me.COLORS.size()]
		main.world.add_child(body)
		if id > 0 and p != me:                       # подписан именем друга, который сейчас в другом месте
			var l := Label3D.new()
			l.text = p.player_name
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.shaded = true
			l.font_size = 40
			body.add_child(l)
			l.position.y = 2.1
	else:
		body = MonsterBody.new()
		main.world.add_child(body)
		body.visible = kind != "flash"
	body.global_position = at
	_figures.append({"node": body, "kind": kind, "time": 0.0, "life": life})


## Кто-то быстро перебежал впереди.
func runner(a: Vector3, b: Vector3) -> void:
	var body := PlayerBody.new()
	body.color = Color(0.10, 0.09, 0.08)
	main.world.add_child(body)
	a.y = _floor(a)
	b.y = _floor(b)
	body.global_position = a
	_figures.append({"node": body, "kind": "runner", "time": 0.0, "a": a, "b": b, "step": 0.0})


## Далеко идёт и поёт. Подойдёшь ближе, уйдёт в туман.
func parade(a: Vector3, b: Vector3) -> void:
	var body := MonsterBody.new()
	main.world.add_child(body)
	a.y = main.world.height(a.x, a.z)
	body.global_position = a
	var song := AudioStreamPlayer3D.new()
	song.stream = Sfx.get_sound("song", true)
	song.bus = "Game"
	song.max_distance = 95.0
	song.unit_size = 16.0
	song.volume_db = 2.0
	body.add_child(song)
	song.position.y = 1.9
	song.play()
	_figures.append({"node": body, "kind": "parade", "time": 0.0, "a": a, "b": b})


## Ползёт из a в b по полу, крыше или потолку. up: где у него верх. wait: сидит и ждёт, пока не заметят.
func crawl(a: Vector3, b: Vector3, up: Vector3, wait: float, speed: float) -> void:
	var body := CrawlerBody.new()
	main.world.add_child(body)
	var fwd := (b - a).normalized()
	body.global_transform = Transform3D(Basis(fwd.cross(up).normalized(), up, -fwd).orthonormalized(), a)
	_figures.append({"node": body, "kind": "crawl", "time": 0.0, "a": a, "b": b, "wait": wait, "speed": speed, "go": 0.0, "sound": 0.0})


func _floor(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.6, at + Vector3.DOWN * 3.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else main.world.height(at.x, at.z)


func _process(delta: float) -> void:
	var me = main.local_player()
	if not me or not me.camera or not main.playing:
		return
	_step_figures(delta, me)
	_step_dread(delta, me)
	_shake = move_toward(_shake, 0.0, delta * 1.3)
	me.camera.h_offset = randf_range(-1, 1) * 0.07 * _shake
	me.camera.v_offset = randf_range(-1, 1) * 0.07 * _shake
	_dark = move_toward(_dark, 0.0, delta * 0.35)
	if main.world._film:
		main.world._film.set_shader_parameter("dread", _dark)


func _step_figures(delta: float, me: Node3D) -> void:
	for f in _figures.duplicate():
		f.time += delta
		var node: Node3D = f.node
		if f.kind == "lunge":
			var k := clampf(f.time / 0.32, 0.0, 1.0)
			var d := lerpf(f.from, 0.62 if node is MonsterBody else 0.40, k * k)          # отсюда до лица
			var eye: Vector3 = me.camera.global_position
			node.global_position = Vector3(eye.x, eye.y - 2.02, eye.z) + f.dir * d
			node.rotation.y = atan2(f.dir.x, f.dir.z)
			node.global_position += eye + f.dir * d - _face(node)      # лицо точно напротив глаз
			me._pitch = lerpf(me._pitch, 0.0, minf(1.0, delta * 14.0))
			me.camera.rotation.x = me._pitch
			for m in node.wave_materials():           # светится сам, даже в полной темноте
				m.set_shader_parameter("glow", 1.0 if node is MonsterBody else 0.05)
			me.rotation.y = lerp_angle(me.rotation.y, atan2(-f.dir.x, -f.dir.z), minf(1.0, delta * 14.0))
			if f.time > 0.75:
				_drop(f)
		elif f.kind == "crawl":
			var way: Vector3 = f.b - f.a
			var look: Vector3 = (-me.camera.global_transform.basis.z).normalized()
			node.watch = me.camera.global_position
			node.low = 1.0 if f.go <= 0.0 else 0.0
			f.seen = f.get("seen", 0.0) + (delta if look.dot((node.global_position - me.camera.global_position).normalized()) > 0.93 else 0.0)
			if f.seen > 0.7 or f.time > f.wait:
				if f.go <= 0.0 and f.wait > 0.0:
					main.world.sound_at("chitter", node.global_position, 2.0, 30.0)
				f.go += delta * f.speed
				f.sound -= delta
				if f.sound <= 0.0:
					f.sound = 0.3
					main.world.sound_at("scurry", node.global_position, 3.0, 26.0, 0.8)
			node.global_position = f.a + way.normalized() * minf(f.go, way.length())
			if f.go >= way.length():
				_drop(f)
		elif f.kind == "runner":
			var way: Vector3 = f.b - f.a
			var k: float = f.time * 6.4 / maxf(way.length(), 0.1)
			node.global_position = f.a.lerp(f.b, k)
			node.rotation.y = atan2(-way.x, -way.z)
			node.move(Vector3(0, 0, -6.0), node.rotation.y, false, false, delta)
			node.rotation.y = atan2(-way.x, -way.z)
			f.step -= delta
			if f.step <= 0.0:
				f.step = 0.27
				main.world.sound_at(Sfx.any(main.world.step_kind(node.global_position), 8), node.global_position, 2.0, 34.0, 1.1)
			if k >= 1.0:
				_drop(f)
		elif f.kind == "parade":
			var way: Vector3 = f.b - f.a
			var gone: bool = me.global_position.distance_to(node.global_position) < 24.0 or main.story.step >= main.story.Step.BREAK
			f.off = f.get("off", 0.0) + (delta * 2.4 if gone else 0.0)
			node.global_position = f.a.lerp(f.b, minf(1.0, f.time * 1.3 / way.length())) + Vector3(f.off, 0, 0)
			node.global_position.y = main.world.height(node.global_position.x, node.global_position.z)
			node.rotation.y = atan2(-way.x, -way.z) if not gone else -PI / 2.0
			node.show_pose(MonsterBody.Pose.WALK, 1.3)
			if f.off > 26.0 or f.time * 1.3 > way.length():
				f.off += delta * 3.0
				if f.off > 30.0:
					_drop(f)
		elif f.kind in ["still", "flash", "lit"]:
			var to: Vector3 = me.global_position - node.global_position
			node.rotation.y = atan2(-to.x, -to.z)
			if f.kind == "flash":
				node.visible = main.world.weather.flash > 0.04
			var look: Vector3 = -me.camera.global_transform.basis.z
			f.seen = f.get("seen", 0.0) + (delta if look.dot(-to.normalized()) > 0.9 else 0.0)
			if f.time > f.life or f.kind == "still" and f.life > 3.0 and (to.length() < 4.5 or f.seen > 1.8):
				if f.kind == "still" and f.life > 3.0 and f.seen > 0.2:
					hit("breath", -8.0)
					_dark = maxf(_dark, 0.5)
				_drop(f)
		else:
			var to: Vector3 = me.global_position - node.global_position
			node.rotation.y = atan2(-to.x, -to.z)
			var look: Vector3 = -me.camera.global_transform.basis.z
			f.seen = f.get("seen", 0.0) + (delta if look.dot(-to.normalized()) > 0.93 and to.length() < 26.0 else 0.0)
			if to.length() < 6.5 or f.seen > 2.2 or f.time > 45.0:
				if f.seen > 0.1:
					hit("breath", -9.0)
					_dark = maxf(_dark, 0.45)
				_drop(f)


## Где сейчас лицо монстра: по кости головы, в любой позе.
func _face(body: Node3D) -> Vector3:
	if body.has_method("face"):
		return body.face()
	var bones := body.find_children("*", "Skeleton3D", true, false)
	if bones.is_empty():
		return body.global_position + Vector3.UP * 2.0
	var sk: Skeleton3D = bones[0]
	var head := sk.get_bone_count() - 1                 # у второй копии модели имена костей другие, порядок тот же
	var at := sk.get_bone_global_pose(head)
	return sk.global_transform * (at.origin + at.basis.y.normalized() * 0.13)


func _drop(f: Dictionary) -> void:
	if f.kind == "lunge":
		for m in f.node.wave_materials():
			main.world.wave_materials.erase(m)
	f.node.queue_free()
	_figures.erase(f)


## Сердце и гул погони: чем ближе он, тем громче.
func _step_dread(delta: float, me: Node3D) -> void:
	_calm -= delta
	var m: Node3D = main.monster
	var near := 0.0
	var hunt := false
	if m and m.visible:
		var d := m.global_position.distance_to(me.global_position)
		near = clampf(1.0 - (d - 4.0) / 20.0, 0.0, 1.0)
		hunt = m._body.pose == MonsterBody.Pose.RUN and d < 24.0
		if hunt and d < 13.0 and _calm <= 0.0 and me.is_active():
			_calm = 28.0
			hit("sting", -1.0)
			shake(0.35)
			_dark = maxf(_dark, 0.7)
	_volume(_heart, lerpf(-34.0, -5.0, near) if near > 0.02 else -60.0, delta)
	_heart.pitch_scale = lerpf(0.9, 1.55, near)
	_volume(_chase, -8.0 if hunt else -60.0, delta)


func _volume(a: AudioStreamPlayer, want: float, delta: float) -> void:
	a.volume_db = move_toward(a.volume_db, want, delta * (60.0 if want > a.volume_db else 18.0))
	if a.volume_db > -45.0 and not a.playing:
		a.play()
	elif a.volume_db <= -50.0 and a.playing:
		a.stop()
