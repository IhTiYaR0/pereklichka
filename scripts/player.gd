extends CharacterBody3D
## Игрок. Свой управляется с клавиатуры, чужие двигаются по данным из сети.

# Скорости как в жизни: быстрый шаг, бег, крадучись
const WALK := 2.1
const RUN := 4.7
const CROUCH := 1.15
const MOUSE := 0.0025
const TORCH := 13.0             # яркость налобного фонаря
const JUMP := 5.4              # толчок, м/с: выходит около 0,8 м
const JUMP_COST := 0.12        # сколько сил уходит
const JUMP_NOISE := 14.0       # приземление слышно дальше шага
const Body = preload("res://scripts/player_body.gd")
const Hands = preload("res://scripts/hands.gd")
# Куртки. Жёлтой нет: в жёлтом ходит монстр
const COLORS: Array[Color] = [Color(0.8, 0.14, 0.12), Color(0.16, 0.36, 0.75), Color(0.13, 0.38, 0.16), Color(1.0, 0.98, 0.92), Color(0.34, 0.19, 0.09), Color(0.42, 0.16, 0.6), Color(0.08, 0.5, 0.52), Color(0.9, 0.4, 0.62)]

var main: Node
var id := 1
var index := 0
var player_name := ""
var downed := false
var escaped := false
var grabbed := false       # в руках у монстра
var _grab_time := 0.0
var carried := false       # на плече у монстра
var bed := -1
var strikes := 0           # сколько раз укладывали
var mute_until := 0.0      # до этого времени голос у Тихого
var safe := 0.0            # после кровати он секунду-другую тебя не замечает
var radio := -1            # -1 не за пультом, 0 сидит, 1-5 в эфире
var _hold := 0.0           # сколько держит E за пультом
var _just_sat := false
var _answer := 0.0         # сколько уже говорит в пульт
var crouching := false
var stamina := 1.0
var revive_progress := 0.0
var hint := ""
var camera: Camera3D
var _body: Body
var _label: Label3D
var _last_pos := Vector3.ZERO  # чтобы понять, куда и как быстро он идёт
var _pace := Vector3.ZERO
var _shadow: Body              # своя тень
var _legs: Body                # свои ноги, если посмотреть вниз
var _glass: StandardMaterial3D
var _lean := Vector3.ZERO      # тело отстаёт от рывка и торможения
var _dip := 0.0                # присел после прыжка
var _dip_speed := 0.0
var _gait := 0.0               # 0 стоит, 1 идёт: насколько качает
var _was := Vector3.ZERO
var _was_phase := 0.0
var _air := 0.0                # сколько ещё показывать прыжок
var _fly := false              # сам в прыжке
var _torch: SpotLight3D
var _torch_level := 0.0
var _spill: OmniLight3D
var torch_on := true
var down_time := 0.0           # сколько уже лежит
var _cut := 0.0                # фонарь сам погас ещё на столько
var hands: Node3D
var _pitch := 0.0
var _eye := 1.65
var _tired := false
var _step_distance := 0.0
var _voice_timer := 0.0
var _voice_peak := 0.0
var _send_timer := 0.0
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_target := false


func is_local() -> bool:
	return id == multiplayer.get_unique_id()


func is_active() -> bool:
	return not downed and not escaped and not grabbed and not carried


func is_mute() -> bool:
	return main.clock < mute_until


func is_lost() -> bool:
	return downed and strikes >= main.max_strikes()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_build_body()
	if is_local():
		_body.visible = false
		_body.process_mode = Node.PROCESS_MODE_DISABLED
		_label.visible = false
		if main.mode == "story":
			_build_self()
		camera = Camera3D.new()
		camera.fov = 78
		camera.near = 0.02
		camera.far = 220
		camera.position.y = 1.65
		add_child(camera)
		camera.make_current()
	_build_torch()
	if camera:
		hands = Hands.new()
		hands.player = self
		hands.color = COLORS[index % COLORS.size()]
		camera.add_child(hands)


## Налобный фонарь. Горит, пока сюжет не погасит его у всех сразу.
func _build_torch() -> void:
	_torch = SpotLight3D.new()
	_torch.light_color = Color(1.0, 0.93, 0.8)
	_torch.light_energy = TORCH
	_torch.spot_range = 30.0
	_torch.spot_angle = 42.0
	_torch.spot_angle_attenuation = 0.45
	_torch.light_projector = _beam()
	_torch.spot_attenuation = 0.75
	_torch.shadow_enabled = is_local() or main.mode == "story"      # у друзей тоже: их фонари бросают тени
	_torch.distance_fade_enabled = not is_local()
	_torch.distance_fade_begin = 45.0
	_torch.distance_fade_shadow = 22.0
	_torch.shadow_blur = 1.2
	# Отсвет от того, что впереди: вокруг не бывает чёрной дыры, когда светит фонарь
	_spill = OmniLight3D.new()
	_spill.light_color = Color(1.0, 0.92, 0.80)
	_spill.omni_range = 6.5
	_spill.omni_attenuation = 0.8
	_spill.light_specular = 0.0
	_spill.light_volumetric_fog_energy = 0.0
	_torch.add_child(_spill)
	_spill.position = Vector3(0, 0.1, -0.5)
	_torch.light_size = 0.03
	_torch.shadow_caster_mask = 0xFFFFF & ~4         # своя тень свой фонарь не закрывает
	_torch.light_volumetric_fog_energy = 0.8
	if camera:
		camera.add_child(_torch)
		_torch.position = Vector3(-0.2, -0.2, -0.45)
		_torch.rotation = Vector3(0.05, -0.05, 0)
	else:
		add_child(_torch)
		_torch.position = Vector3(0, 1.7, -0.3)
		_torch.rotation.x = -0.12


## Пятно фонаря: яркий центр, кольца от отражателя, мягкий рваный край и пыль на стекле.
static var _beam_tex: ImageTexture
static func _beam() -> Texture2D:
	if not _beam_tex:
		var n := 256
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		var noise := FastNoiseLite.new()
		noise.seed = 4
		noise.frequency = 0.022
		for y in n:
			for x in n:
				var d := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5) / (n / 2.0)
				var r := d.length() * (1.0 + 0.035 * sin(d.angle() * 5.0 + 1.0))
				var v := 0.42 * exp(-r * r * 7.0) + 0.52 * smoothstep(0.98, 0.25, r) + 0.05 * exp(-pow((r - 0.55) * 12.0, 2.0)) + 0.06 * exp(-pow((r - 0.80) * 20.0, 2.0))
				v *= 1.0 - 0.22 * maxf(0.0, noise.get_noise_2d(x, y) * 1.8)
				v *= smoothstep(0.98, 0.86, r)
				img.set_pixel(x, y, Color(v, v * lerpf(1.0, 0.93, r), v * lerpf(1.0, 0.82, r)))
		_beam_tex = ImageTexture.create_from_image(img)
	return _beam_tex


## Фонарь в руке. Выключен: убран на пояс, рука свободна.
func torch_up() -> bool:
	if not main.story.active or not main.story.torches:
		return main.gear.sparks.has(id)
	return torch_on if is_local() else main.gear.beam.get(id, true)


func _torch_step(delta: float) -> void:
	if is_local() and Input.is_action_just_pressed("torch") and main.controls_on:
		torch_on = not torch_on
		main.world.sound_at("torch", global_position + Vector3.UP * 1.2, -10.0, 9.0, randf_range(0.97, 1.03))
	var on: bool = main.story.active and (main.story.torches and (torch_on if is_local() else main.gear.beam.get(id, true)) or main.gear.sparks.get(id, 0.0) > 0.0) and not downed and not main.world.riding
	_cut = maxf(0.0, _cut - delta)
	_torch_level = move_toward(_torch_level, 1.0 if on and _cut <= 0.0 else 0.0, delta * 9.0)
	_torch.visible = _torch_level > 0.01
	_spill.light_energy = (0.42 if is_local() else 0.05) * _torch_level * _room      # друга свой фонарь не засвечивает
	# Рядом с ним и перед самой темнотой луч дрожит
	_torch.light_energy = TORCH * _torch_level * (randf_range(0.25, 1.0) if main.story.active and main.story.step == main.story.Step.BREAK and main.story.time > 24.0 else 1.0) * (randf_range(0.35, 1.0) if not main.story.torches else 1.0)


func _build_body() -> void:
	_body = Body.new()
	_body.color = COLORS[index % COLORS.size()]
	add_child(_body)
	_label = Label3D.new()
	_label.text = player_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.shaded = true          # ночью имя тоже не видно
	_label.font_size = 40
	_label.position.y = 2.1
	add_child(_label)
	_last_pos = global_position
	if main.mode == "story" and not is_local():
		_glass = StandardMaterial3D.new()
		_glass.emission_enabled = true
		_glass.emission = Color(1.0, 0.88, 0.66)
		_body.give_lamp(_glass)


## Свои ноги и своя тень. Рук и головы у «ног» нет: руки рисует hands.gd, а из головы мы смотрим.
func _build_self() -> void:
	_shadow = Body.new()
	_shadow.color = _body.color
	add_child(_shadow)
	_shadow.own(true)
	_legs = Body.new()
	_legs.color = _body.color
	add_child(_legs)
	_legs.own(false)


## Качает как в жизни: вниз на каждом шаге, вбок на опорную ногу, отдача от рывка и приземления.
func _sway_step(delta: float) -> void:
	if not _legs:
		return
	var ok: bool = is_active() and not main.world.riding and main.story.step != main.story.Step.DOWN
	_legs.visible = ok
	_shadow.visible = ok
	if not ok:
		_gait = 0.0
		return
	var v := velocity * global_transform.basis
	var speed := Vector2(v.x, v.z).length()
	var air := not is_on_floor() and _fly
	for b: Body in [_legs, _shadow]:
		b.pitch = _pitch if b == _shadow else 0.0
		b.move(v if is_on_floor() or _fly else Vector3.ZERO, rotation.y, crouching, air, delta)
	# Смотришь вниз: голова уходит вперёд, а грудь и плечи остаются позади
	var bow := smoothstep(-0.35, -1.35, _pitch)
	_legs.under = Vector2(lerpf(0.24, 0.30, bow), lerpf(0.16, 0.33, bow))
	_legs.eye = _eye
	var p := _legs.phase()
	var run := smoothstep(2.6, 4.4, speed)
	_gait = lerpf(_gait, clampf(speed / WALK, 0.0, 1.0) if is_on_floor() else 0.0, 1.0 - exp(-7.0 * delta))
	var k: float = _gait * main.sway
	# Рывок и торможение: тело отстаёт
	var push := (v - _was) / maxf(delta, 0.001)
	_was = v
	_lean = _lean.lerp(Vector3(clampf(-v.x / RUN, -1, 1), 0, clampf(push.z * 0.06, -1, 1)), 1.0 - exp(-6.0 * delta))
	_dip_speed += (-_dip * 130.0 - _dip_speed * 15.0) * delta
	_dip += _dip_speed * delta
	var now := Time.get_ticks_msec() * 0.001
	var tired := 1.0 - stamina
	var breath := sin(now * lerpf(1.5, 4.2, tired)) * lerpf(0.0035, 0.011, tired) * (1.0 - 0.6 * _gait)
	var down := cos(TAU * 2.0 * (p - 0.05))
	var side := sin(TAU * p)
	camera.position.x = -side * lerpf(0.020, 0.026, run) * k
	camera.position.z = 0.0
	var eye := (1.0 if crouching else 1.65)
	_eye = lerpf(_eye, eye, 1.0 - exp(-8.0 * delta))
	camera.position.y = _eye - down * lerpf(0.021, 0.044, run) * k + breath * main.sway + _dip
	camera.rotation = Vector3(_pitch + (deg_to_rad(lerpf(0.30, 0.62, run)) * cos(TAU * 2.0 * (p - 0.12)) * k + _lean.z * 0.022 * main.sway + _dip * 0.25),
		deg_to_rad(lerpf(0.22, 0.40, run)) * cos(TAU * p) * k, deg_to_rad(lerpf(0.42, 0.75, run)) * side * k + _lean.x * 0.020 * main.sway)


## Какая нога ступила, такой и звук. true: только что был шаг.
func _stepped() -> bool:
	var p := _legs.phase() * 2.0
	var hit := int(p) != int(_was_phase * 2.0) and _gait > 0.3
	_was_phase = _legs.phase()
	return hit


var _touch: Node3D             # дверь, за ручку которой взялся
var _touch_time := 0.0
var _room := 1.0               # сколько места перед фонарём


func touch(door: Node3D) -> void:
	_touch = door
	_touch_time = 0.55
	if hands:
		hands.grab(door)


## Фонарь не должен светить изнутри стены: упёрлись, отводим назад.
func _pull_torch() -> void:
	var want := Vector3(-0.2, -0.2, -0.45)
	var from := camera.global_position
	var to := camera.global_transform * (want * 1.35)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	var k := clampf(from.distance_to(hit.position) / from.distance_to(to) - 0.12, 0.05, 1.0) if hit else 1.0
	_torch.position = want * k
	_room = lerpf(0.35, 1.0, k)
	_spill.position = Vector3(0, 0.1, -0.5) * k * k


## Чужие тела: мягко расходимся, а не проходим друг сквозь друга.
func _part_ways(delta: float) -> void:
	var others: Array = main.players.values().filter(func(o): return o != self and (o.is_active() or o.downed and o.bed < 0))
	if main.story.active and is_instance_valid(main.story.grisha) and main.story.grisha.visible:
		others.append(main.story.grisha)
	for o in others:
		var d: Vector3 = global_position - o.global_position
		if absf(d.y) > 1.5:
			continue
		d.y = 0.0
		var gap := d.length()
		if gap < 0.62:
			var away := d / gap if gap > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, id % 7)
			move_and_collide(away * minf(0.62 - gap, delta * 3.2))


## Чужого игрока показываем по тому, что с ним происходит. Своего тела не видно.
func _process(delta: float) -> void:
	_torch_step(delta)
	if is_local() and delta > 0.0 and main.playing:
		_sway_step(delta)
	if is_local() or escaped or delta <= 0.0:
		return
	if _glass:
		_body.lamp.visible = not main.world.riding and torch_up()
		_glass.emission_energy_multiplier = 3.0 * _torch_level
		var kind: String = main.things.holding(id) if main.story.active else ""
		_body.reach = global_transform * main.local_player().hands.carried(kind, crouching)[0] if kind != "" else Vector3.INF
		_touch_time -= delta
		if _touch_time > 0.0 and is_instance_valid(_touch):
			_body.reach = _touch.grip()
		if _body._arm_lamp > 0.5:                # луч идёт из того фонаря, что в руке
			_torch.global_transform = _body.lamp.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.098, -0.13))
	var step := (global_position - _last_pos) / delta
	_last_pos = global_position
	if step.length() > 25.0:                     # перенесли, а не прошёл
		step = Vector3.ZERO
	_pace = _pace.lerp(step, minf(1.0, delta * 10.0))
	_air = 0.18 if absf(_pace.y) > 0.9 else _air - delta
	_label.position.y = 2.1
	if main.story.active and main.world.riding:      # едет в машине
		_label.position.y = 1.15
		_body.ride_seat(main.world.seat(index))
		_body.show_pose("sit")
	elif downed:
		_label.position.y = 1.0
		if bed >= 0:
			_body.lay(main.world.beds[bed], main.world.bed_head(bed))
		else:
			_body.lay(global_position, -global_transform.basis.z)
		_body.show_pose("lie")
	elif carried:                                # перегнулся через плечо монстра
		_label.position.y = 1.7
		_body.ride(main.monster.global_transform)
		_body.show_pose("carried")
	elif grabbed:
		_body.stand()
		_body.show_pose("grabbed")
	elif radio >= 0:
		_label.position.y = 1.6
		_body.sit(main.world.chair)
		_body.show_pose("sit")
	else:
		_body.stand()
		_label.position.y = 1.6 if crouching else 2.1
		_body.pitch = _pitch
		_body.move(_pace * global_transform.basis, rotation.y, crouching, _air > 0.0, delta)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or escaped or grabbed or carried or radio >= 0 or not main.controls_on:
		return
	if event is InputEventMouseMotion and main.work.grab != "":        # рука на вещи: мышь двигает её, а не взгляд
		main.work.drag(event.relative)
	elif event is InputEventMouseMotion:
		rotate_y(-event.relative.x * MOUSE)
		_pitch = clampf(_pitch - event.relative.y * MOUSE, -1.45, 1.45)
		camera.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	if camera and main.playing and main.mode == "story":
		_pull_torch()
	safe = maxf(0.0, safe - delta)
	down_time = down_time + delta if downed else 0.0
	if not is_local():
		if _has_target:
			global_position = global_position.lerp(_target_pos, minf(1.0, delta * 14.0))
			rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 14.0))
		return
	if not main.playing:
		return
	if main.story.active and main.world.riding:
		_sit_in_van()
	elif main.story.active and main.story.step == main.story.Step.DOWN:
		_sink(delta)
	elif carried:
		_ride(delta)
	else:
		_move(delta)
		if main.story.active:
			main.story.edge(self)
	if grabbed:
		_stare(delta)
	_speak(delta)
	_interact(delta)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = 0.05
		main.sync_player.rpc(main.next_seq(), global_position, rotation.y, _pitch, crouching)


func _move(delta: float) -> void:
	var dir := Vector2.ZERO
	if is_active() and radio < 0 and main.controls_on:
		dir = Input.get_vector("left", "right", "forward", "back")
	crouching = is_active() and Input.is_action_pressed("crouch")
	var running := Input.is_action_pressed("run") and not crouching and not _tired and dir != Vector2.ZERO
	stamina = clampf(stamina + (-delta / 12.0 if running else delta / 9.0), 0.0, 1.0)
	if stamina <= 0.0:
		_tired = true
	elif stamina > 0.35:
		_tired = false
	var burden: float = main.things.burden(id) if main.story.active else 1.0
	running = running and burden > 0.9
	var speed := (RUN if running else (CROUCH if crouching else WALK)) * burden
	var move := transform.basis * Vector3(dir.x, 0, dir.y) * speed
	# Разгоняется и тормозит не мгновенно, в воздухе почти не управляется
	var grip := 2.5 if not is_on_floor() else (13.0 if dir == Vector2.ZERO else 10.0)
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(move.x, move.z), grip * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	velocity.y -= 18.0 * delta
	if Input.is_action_just_pressed("jump") and is_on_floor() and is_active() and radio < 0 and main.controls_on and not crouching and not _tired:
		velocity.y = JUMP
		stamina = maxf(0.0, stamina - JUMP_COST)
		_fly = true
	var before := global_position
	move_and_slide()
	_part_ways(delta)
	if _fly and is_on_floor():
		_fly = false
		_step_distance = 0.0
		if _legs:
			_dip_speed = -1.6                # колени пружинят от удара
		else:
			camera.position.y -= 0.22
		main.make_noise(global_position + Vector3.UP * 0.1, JUMP_NOISE * (1.6 if main.rule == "steps" else 1.0), main.Kind.STEP)
	var eye := 0.35 if downed else (1.0 if crouching else 1.65)
	if not _legs or downed:
		camera.position.y = lerpf(camera.position.y, eye, minf(1.0, delta * 9.0))
	# Шаги: чем быстрее идёшь, тем дальше слышно. На корточках тихо.
	if is_on_floor():
		_step_distance += Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if _stepped() if _legs else _step_distance > (2.5 if running else 1.9):
		_step_distance = 0.0
		if not crouching:
			main.make_noise(global_position + Vector3.UP * 0.1, (17.0 if running else 8.0) * (1.6 if main.rule == "steps" else 1.0), main.Kind.STEP)


## В машине: сидит на своём месте и смотрит вокруг.
func _sit_in_van() -> void:
	global_position = main.world.seat(index)
	velocity = Vector3.ZERO
	camera.position.y = 0.74 + 0.006 * sin(Time.get_ticks_msec() * 0.011)


## Лифт едет вниз вместе с игроком.
func _sink(_delta: float) -> void:
	var floor_y: float = main.world.cage.global_position.y + 0.06
	velocity = Vector3.ZERO
	global_position.y = floor_y
	camera.position.y = lerpf(camera.position.y, 1.65, 0.1)


## Камеру рывком поворачивает к лицу монстра и трясёт.
func _stare(delta: float) -> void:
	_grab_time += delta
	var d: Vector3 = main.monster.head_position() - camera.global_position
	var k := minf(1.0, delta * 11.0)
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), k)
	_pitch = lerpf(_pitch, atan2(d.y, Vector2(d.x, d.z).length()), k)
	var shake := 0.03 * smoothstep(0.3, 0.7, _grab_time)
	camera.rotation = Vector3(_pitch + randf_range(-shake, shake), 0, randf_range(-shake, shake))


## Едет на плече у монстра и видит то, что остаётся позади.
func _ride(delta: float) -> void:
	var m: Node3D = main.monster
	global_position = m.global_transform * Vector3(0.45, 1.25, 0.25)
	velocity = Vector3.ZERO
	rotation.y = lerp_angle(rotation.y, m.rotation.y + PI, minf(1.0, delta * 6.0))
	_grab_time += delta
	camera.position.y = lerpf(camera.position.y, 0.4, minf(1.0, delta * 6.0))
	camera.rotation = Vector3(-0.35 + sin(_grab_time * 9.0) * 0.04, 0, 0.5 + sin(_grab_time * 4.5) * 0.07)


func set_carried(value: bool) -> void:
	carried = value
	grabbed = false
	if not value:
		safe = 3.0
		global_position.y = 0.1
		if camera:
			camera.rotation = Vector3(_pitch, 0, 0)


func set_grabbed() -> void:
	grabbed = true
	_grab_time = 0.0


func _speak(delta: float) -> void:
	if escaped or carried or is_mute():
		_voice_peak = 0.0
		return
	_voice_peak = maxf(_voice_peak, main.mic.loudness)
	_voice_timer -= delta
	if _voice_timer <= 0.0 and _voice_peak > 0.03:
		if radio > 0 and main._speakers_of(radio).size():     # рубка глухая: слышно только у столбов
			main.speaker_noise(radio, _voice_peak)
		else:
			var reach: float = main.voice_radius(_voice_peak)
			if downed:               # в подушку: слышно только рядом
				reach = minf(reach, 6.0)
			main.make_noise(global_position + Vector3.UP * 1.5, reach, main.Kind.VOICE)
		_voice_timer = 0.35
		_voice_peak = 0.0


func _interact(delta: float) -> void:
	hint = ""
	if radio >= 0:
		if is_active():
			_at_console(delta)
		else:
			main.set_radio.rpc(-1)
		return
	if main.other.on:                       # на той стороне подсказки свои
		hint = main.other.hint
		return
	if main.can_wake_alone(self):
		_try_wake(delta)
		return
	var reviving := false
	if is_active():
		for other in main.players.values():
			if other != self and other.downed and not other.is_lost() and _near(other.global_position):
				hint = "Держи E, чтобы разбудить: %s" % other.player_name
				if Input.is_action_pressed("use"):
					reviving = true
					revive_progress += delta / main.REVIVE_TIME
					if revive_progress >= 1.0:
						revive_progress = 0.0
						main.request_revive.rpc_id(1, other.id)
				break
		if hint == "":
			if main.story.active and main.things.help(self):
				reviving = true
			elif main.story.active and main.work.look(self, delta):
				reviving = true
			elif main.story.active:
				main.story.search(self, delta)
				reviving = revive_progress > 0.0
				if hint == "":
					main.fear.look(self)
				if hint == "":
					main.things.look(self)
			else:
				_search(delta)
	if not reviving:
		revive_progress = 0.0


## Один в кровати: держать E и молчать. Любой звук, и приходится начинать заново.
func _try_wake(delta: float) -> void:
	hint = "Держи E и молчи, чтобы встать"
	if not Input.is_action_pressed("use"):
		revive_progress = 0.0
	elif main.mic.loudness > 0.05:
		revive_progress = 0.0
		hint = "Тише! Он услышит"
	else:
		revive_progress += delta / main.WAKE_TIME
		if revive_progress >= 1.0:
			revive_progress = 0.0
			main.request_wake.rpc_id(1)


## Доска, вещи и пульт в рубке.
func _search(delta: float) -> void:
	var w: Node3D = main.world
	var use := Input.is_action_just_pressed("use")
	if global_position.distance_to(w.console * Vector3(1, 0, 1)) < main.ANSWER_REACH:
		if main.operator():
			hint = "Пульт занят: %s" % main.operator().player_name
		else:
			hint = "E: сесть за пульт"
			if use:
				_just_sat = true
				_hold = 0.0
				main.set_radio.rpc(0)
		return
	if main.called and _near(w.board * Vector3(1, 0, 1)):
		hint = "E: прочитать список отряда"
		if use:
			main.request_board.rpc_id(1)
			if main.board_read:
				main.ui.flash("%s, %s. %s" % [main.missing().name, main.missing().age, w.night.home], 6.0)
		return
	for i in w.item_pos.size():
		if not main.found.has(i) and _near(w.item_pos[i] * Vector3(1, 0, 1)):
			hint = "E: осмотреть вещь" if main.called else "Чья-то вещь"
			if use and main.called:
				if w.night.things[i].step > 0:
					main.request_take.rpc_id(1, i)
				else:
					main.ui.flash(w.night.things[i].text, 5.0)
			return


## За пультом: выбор столба, отложенный сигнал, ответ на перекличку.
func _at_console(delta: float) -> void:
	for ch in 6:
		if Input.is_action_just_pressed("ch%d" % ch):
			main.set_radio.rpc(ch)
	if Input.is_action_just_pressed("signal"):
		if radio >= 1 and radio <= 4:
			main.request_signal.rpc_id(1, radio - 1)
		else:
			main.ui.flash("Сначала выбери один громкоговоритель, 1-4", 3.0)
	if Input.is_action_pressed("use"):
		_hold += delta
		if main.ready_to_answer() and _hold > 0.3 and main.mic.loudness > 0.15 and not is_mute():
			_answer += delta
			if _answer > 0.35:
				_answer = -2.0          # если не засчиталось, можно повторить
				main.request_answer.rpc_id(1)
	elif _hold > 0.0 or Input.is_action_just_released("use"):
		if not _just_sat and _hold < 0.35:
			main.set_radio.rpc(-1)
		_just_sat = false
		_hold = 0.0


func _near(pos: Vector3) -> bool:
	return global_position.distance_to(pos) < main.REACH


func set_remote_state(pos: Vector3, yaw: float, new_pitch: float, crouch: bool) -> void:
	_pitch = new_pitch
	if pos.distance_to(global_position) > 8.0:      # перенесли, а не перешёл
		global_position = pos
	_target_pos = pos
	_target_yaw = yaw
	_has_target = true
	crouching = crouch


func set_downed(value: bool, new_bed := -1) -> void:
	downed = value
	grabbed = false
	carried = false
	if value:
		strikes += 1
		if new_bed >= 0:
			bed = new_bed
			global_position = main.world.beds[bed]
			_target_pos = global_position
	else:
		safe = 5.0
		if bed >= 0:
			global_position = main.world.bedside(main.world.beds[bed])
			_target_pos = global_position
		bed = -1
	if camera:
		camera.rotation = Vector3(_pitch, 0, 0)


func set_escaped() -> void:
	escaped = true
	_body.visible = false
	_label.visible = false
