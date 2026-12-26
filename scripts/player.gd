extends CharacterBody3D
## Игрок. Свой управляется с клавиатуры, чужие двигаются по данным из сети.

const WALK := 3.2
const RUN := 5.6
const CROUCH := 1.5
const MOUSE := 0.0025
const JUMP := 5.4              # толчок, м/с: выходит около 0,8 м
const JUMP_COST := 0.12        # сколько сил уходит
const JUMP_NOISE := 14.0       # приземление слышно дальше шага
const Body = preload("res://scripts/player_body.gd")
# Куртки. Жёлтой нет: в жёлтом ходит монстр
const COLORS: Array[Color] = [Color(0.8, 0.14, 0.12), Color(0.16, 0.36, 0.75), Color(0.2, 0.5, 0.22), Color(1.0, 0.98, 0.92)]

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
var _air := 0.0                # сколько ещё показывать прыжок
var _fly := false              # сам в прыжке
var _pitch := 0.0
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
		_label.visible = false
		camera = Camera3D.new()
		camera.fov = 78
		camera.near = 0.05
		camera.far = 220
		camera.position.y = 1.65
		add_child(camera)
		camera.make_current()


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


## Чужого игрока показываем по тому, что с ним происходит. Своего тела не видно.
func _process(delta: float) -> void:
	if is_local() or escaped or delta <= 0.0:
		return
	var step := (global_position - _last_pos) / delta
	_last_pos = global_position
	if step.length() > 25.0:                     # перенесли, а не прошёл
		step = Vector3.ZERO
	_pace = _pace.lerp(step, minf(1.0, delta * 10.0))
	_air = 0.18 if absf(_pace.y) > 0.9 else _air - delta
	_label.position.y = 2.1
	if downed:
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
		var flat := Vector3(_pace.x, 0, _pace.z)
		var back := flat.dot(-global_transform.basis.z) < -0.4 * flat.length()
		_label.position.y = 1.6 if crouching else 2.1
		_body.move(flat.length() * (-1.0 if back else 1.0), crouching, _air > 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or escaped or grabbed or carried or radio >= 0 or not main.controls_on:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * MOUSE)
		_pitch = clampf(_pitch - event.relative.y * MOUSE, -1.45, 1.45)
		camera.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	safe = maxf(0.0, safe - delta)
	if not is_local():
		if _has_target:
			global_position = global_position.lerp(_target_pos, minf(1.0, delta * 14.0))
			rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 14.0))
		return
	if not main.playing:
		return
	if carried:
		_ride(delta)
	else:
		_move(delta)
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
	stamina = clampf(stamina + (-delta / 8.0 if running else delta / 8.0), 0.0, 1.0)
	if stamina <= 0.0:
		_tired = true
	elif stamina > 0.35:
		_tired = false
	var speed := RUN if running else (CROUCH if crouching else WALK)
	var move := transform.basis * Vector3(dir.x, 0, dir.y) * speed
	velocity.x = move_toward(velocity.x, move.x, 30.0 * delta)
	velocity.z = move_toward(velocity.z, move.z, 30.0 * delta)
	velocity.y -= 18.0 * delta
	if Input.is_action_just_pressed("jump") and is_on_floor() and is_active() and radio < 0 and main.controls_on and not crouching and not _tired:
		velocity.y = JUMP
		stamina = maxf(0.0, stamina - JUMP_COST)
		_fly = true
	var before := global_position
	move_and_slide()
	if _fly and is_on_floor():
		_fly = false
		_step_distance = 0.0
		camera.position.y -= 0.22          # присел от удара
		main.make_noise(global_position + Vector3.UP * 0.1, JUMP_NOISE * (1.6 if main.rule == "steps" else 1.0), main.Kind.STEP)
	var eye := 0.35 if downed else (1.0 if crouching else 1.65)
	camera.position.y = lerpf(camera.position.y, eye, minf(1.0, delta * 9.0))
	# Шаги: чем быстрее идёшь, тем дальше слышно. На корточках тихо.
	if is_on_floor():
		_step_distance += Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if _step_distance > (2.5 if running else 1.9):
		_step_distance = 0.0
		if not crouching:
			main.make_noise(global_position + Vector3.UP * 0.1, (17.0 if running else 8.0) * (1.6 if main.rule == "steps" else 1.0), main.Kind.STEP)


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


func set_remote_state(pos: Vector3, yaw: float, _new_pitch: float, crouch: bool) -> void:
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
