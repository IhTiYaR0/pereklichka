extends Node3D
## Лес и лагерь в стиле «Вечные сумерки», погода и звуковые волны.
## Лес строится из одного числа (seed), поэтому у всех игроков он одинаковый.

const Look = preload("res://scripts/look.gd")
const PlayerBody = preload("res://scripts/player_body.gd")
const Sfx = preload("res://scripts/sfx.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const RollCall = preload("res://scripts/roll_call.gd")

const HALF := 100.0                        # половина стороны карты, м
const SPAWN := Vector3(0, 0, 90)
const GATE := Vector3(0, 0, -HALF)
const GATE_WIDTH := 6.0
const CAR := Vector3(7.5, 0, 83)
const WAVE_SPEED := 13.0       # на станции с той же скоростью бежит и свет, см. pulses.gd
const MAX_WAVES := 32

# Цвета волн в порядке main.Kind: шаги, голос, монстр, предмет, ворота, громкоговоритель
const WAVE_COLORS: Array[Color] = [
	Color(0.25, 0.42, 0.75), Color(0.45, 0.72, 1.0), Color(1.0, 0.08, 0.05),
	Color(1.0, 0.7, 0.15), Color(0.2, 1.0, 0.4), Color(0.95, 0.85, 0.6), Color(0.55, 0.75, 0.8),
]

const DAY_FOG := Color(0.17, 0.225, 0.25)
const NIGHT_FOG := Color(0.002, 0.003, 0.005)

var Camp: GDScript = preload("res://scripts/camp.gd")      # план места
var spawn := SPAWN
var tree_far := 62.0
var base_y := 0.0             # дом на холме: всё, что строим, поднимаем на столько
var item_pos: Array[Vector3] = []          # где лежат вещи
var night := {}                            # кого ищем сейчас и что где лежит, см. roll_call.gd
var rounds: Array = []                     # все имена этой ночи
var rule := ""
var board := Vector3.ZERO
var console := Vector3.ZERO
var chair := Vector3.ZERO      # стул у пульта
var beds: Array[Vector3] = []
var _clips := {}                           # загруженные записи
var _speech := 0                           # номер объявления: новое обрывает старое
var monster_spawn := Vector3(-80, 0.1, -78)
var fog_scale := 1.0          # правило ночи может сгустить туман
var nav: NavGrid             # проходы для монстра
var _items: Array[Node3D] = []
var _gate: StaticBody3D
var _env: Environment
var _sun: DirectionalLight3D
var _waves: Array[Dictionary] = []
var _wave_mat: ShaderMaterial
var pulses: Node3D           # звук светом, см. pulses.gd. Есть только на станции
var wave_materials: Array[ShaderMaterial] = []   # все, кому нужны волны: слой и монстр
var _mist_mat: ShaderMaterial
var _mist: MeshInstance3D
var _film: ShaderMaterial
var _wind: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _night := 0.0
var _indoor := 0.0          # 1: мы в доме
var _nature := 15.0          # через сколько хрустнет ветка
var _lamps: Array[MeshInstance3D] = []
var _mask: Image             # тропинки и дома, см. camp.ground_mask


func build(world_seed: int, saved: Array = []) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	if rng.randf() < 0.5:
		monster_spawn.x = 80.0
	nav = NavGrid.new(HALF)
	_build_weather()
	_build_wave_layer()
	_build_ground_and_fence()
	_build_camp(world_seed, saved)
	_build_car()
	_build_trees(rng)
	_build_undergrowth(rng)
	_build_ambience()


# --- Погода --------------------------------------------------------------

func _build_weather() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.75, 0.8, 0.85)
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 1.6
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	_env.ssao_enabled = true
	_env.ssao_radius = 1.4
	_env.ssao_intensity = 2.6
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 0.88
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55, 30, 0)
	_sun.light_color = Color(0.6, 0.8, 1.0)
	_sun.light_angular_distance = 3.0        # солнце за тучами: тени мягкие
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 32.0
	add_child(_sun)
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.05
	var tex := NoiseTexture3D.new()
	tex.width = 48
	tex.height = 24
	tex.depth = 48
	tex.seamless = true
	tex.noise = noise
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = preload("res://shaders/mist.gdshader")
	_mist_mat.set_shader_parameter("noise_tex", tex)
	_mist = _screen_layer(_mist_mat, -1)
	# Плёнка под надписями: меню рисуется слоем выше
	var film := CanvasLayer.new()
	film.layer = 0
	add_child(film)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film = ShaderMaterial.new()
	_film.shader = preload("res://shaders/film.gdshader")
	rect.material = _film
	film.add_child(rect)
	set_night(0.0)


## Плёнка на весь экран внутри мира. order: волны рисуются поверх тумана.
func _screen_layer(mat: ShaderMaterial, order: int) -> MeshInstance3D:
	mat.render_priority = order
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var layer := MeshInstance3D.new()
	layer.mesh = quad
	layer.material_override = mat
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	add_child(layer)
	return layer


func set_night(f: float) -> void:
	_night = f
	var fog := DAY_FOG.lerp(NIGHT_FOG, f)
	_env.background_color = fog
	_env.fog_light_color = fog
	_env.fog_density = lerpf(0.085, 0.10, f) * fog_scale * lerpf(1.0, 0.7, _indoor)
	_env.ambient_light_energy = lerpf(0.3, 0.012, f)
	_sun.light_energy = lerpf(0.5, 0.0, f)
	_sun.visible = f < 0.99
	_mist_mat.set_shader_parameter("fog_color", fog)
	_mist_mat.set_shader_parameter("amount", 0.3 * fog_scale * lerpf(1.0, 0.1, _indoor))
	_mist.visible = f < 0.99
	_film.set_shader_parameter("edge", lerpf(0.5, 0.4, f))
	_film.set_shader_parameter("grain", lerpf(0.03, 0.02, f))
	if _wind:                    # ветер к ночи стихает, остаётся гул
		_wind.volume_db = lerpf(-15.0, -25.0, f)
		_hum.volume_db = lerpf(-40.0, -17.0, f)
	# Днём волны почти не видны, ночью это единственное "зрение"
	for m in wave_materials:
		m.set_shader_parameter("strength", lerpf(0.12, 1.0, f) if m == _wave_mat else f)


# --- Звуковые волны ------------------------------------------------------

func _build_wave_layer() -> void:
	_wave_mat = ShaderMaterial.new()
	_wave_mat.shader = preload("res://shaders/waves.gdshader")
	wave_materials.append(_wave_mat)
	_screen_layer(_wave_mat, 1)


func add_wave(pos: Vector3, radius: float, kind: int) -> void:
	if _waves.size() >= MAX_WAVES:
		_waves.pop_front()
	_waves.append({"pos": pos, "r": 0.0, "max": radius, "color": WAVE_COLORS[kind], "kind": kind})
	if pulses:
		pulses.add(pos, radius, kind)
	var sound := _wave_sound(pos, radius, kind)
	if not sound:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = sound
	a.bus = "Game"
	a.max_distance = radius * 1.5
	a.unit_size = minf(radius * 0.2, 5.0)
	a.max_db = -6.0          # даже вплотную не оглушает
	a.pitch_scale = randf_range(0.95, 1.05) * (0.72 if kind == 2 and radius < 25.0 else 1.0)
	add_child(a)
	a.global_position = pos
	_hear(a)
	a.finished.connect(a.queue_free)
	a.play()


## Чем звучит волна: номера как в main.Kind.
func _wave_sound(pos: Vector3, radius: float, kind: int) -> AudioStreamWAV:
	match kind:
		0: return Sfx.pick(step_kind(pos), 8)
		2: return Sfx.get_sound("growl") if radius >= 25.0 else Sfx.pick(step_kind(pos), 8)
		3: return Sfx.get_sound("beep")
		4: return Sfx.get_sound("gate")
	return null


## Чем звучит шаг здесь.
func step_kind(pos: Vector3) -> String:
	return "step_wood" if _is_indoors(pos) else "step_leaf"


func _is_indoors(pos: Vector3) -> bool:
	return not Camp.place_at(pos) in ["Лес", "Площадь", "Детская площадка", "Озеро"]


# --- Звуки природы: волн не дают, монстра не выдают ------------------------

func _build_ambience() -> void:
	_wind = _loop("wind")
	_hum = _loop("night")
	var g: Rect2 = Camp.PLACES["Генератор"]
	_loop_at("generator", Vector3(g.position.x + 1.7, 1.0, g.position.y + 1.1), -14.0, 26.0)
	_loop_at("water", Vector3(51, 0.3, 66), -12.0, 34.0)
	for s in Camp.SPEAKERS:
		_loop_at("hum", s + Vector3.UP * 5.0, -20.0, 16.0)
	set_night(0.0)


func _loop(name_: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = Sfx.get_sound(name_, true)
	a.bus = "Game"
	a.volume_db = -40.0
	add_child(a)
	a.play()
	return a


func _loop_at(name_: String, pos: Vector3, volume: float, far: float) -> void:
	var a := _player_at(Sfx.get_sound(name_, true), pos, volume, far)
	a.play(randf() * 4.0)


## Эхо комнаты и стены между звуком и игроком: acoustics.gd.
func _hear(a: AudioStreamPlayer3D) -> void:
	var m = get("main")
	if m and m.acoustics:
		m.acoustics.hear(a)


func _player_at(stream: AudioStream, pos: Vector3, volume: float, far: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = stream
	a.bus = "Game"
	a.volume_db = volume
	a.max_db = volume
	a.unit_size = 5.0
	a.max_distance = far
	add_child(a)
	a.position = pos
	_hear(a)
	return a


## В домах туман жиже, иначе не разглядеть даже стену напротив.
func _indoor_step(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var want := 1.0 if _is_indoors(cam.global_position) else 0.0
	if want != _indoor:
		_indoor = move_toward(_indoor, want, delta * 1.5)
		set_night(_night)


## Иногда вдали хрустнет ветка или скрипнут качели. Слышно, но не видно.
func _nature_step(delta: float) -> void:
	_nature -= delta
	var cam := get_viewport().get_camera_3d()
	if _nature > 0.0 or not cam:
		return
	_nature = randf_range(14.0, 38.0)
	var swing := Vector3(30, 1.5, 22.5)
	var a: AudioStreamPlayer3D
	if cam.global_position.distance_to(swing) < 34.0 or randf() < 0.12:
		a = _player_at(Sfx.pick("creak", 2), swing, -14.0, 55.0)
	else:
		var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(14.0, 26.0)
		a = _player_at(Sfx.pick("crack", 3), cam.global_position + side, -13.0, 45.0)
	a.pitch_scale = randf_range(0.8, 1.15)
	a.finished.connect(a.queue_free)
	a.play()


## Говорит во все громкоговорители. clips: [[файл, текст], ...], on_text показывает текст.
func announce(clips: Array, on_text: Callable) -> void:
	_speech += 1
	var number := _speech
	for clip in clips:
		if number != _speech or not is_inside_tree():
			return
		var length := 4.0
		for i in Camp.SPEAKERS.size():
			length = speak_at(i, clip[0])
		on_text.call(clip[1], length)
		await get_tree().create_timer(length).timeout


## Проигрывает запись у одного столба и пускает от него волну. Возвращает длину, с.
func speak_at(i: int, clip: String) -> float:
	var at: Vector3 = Camp.SPEAKERS[i] + Vector3.UP * 5.2
	add_wave(at, 42.0, 5)
	var path := "res://assets/voice/%s.wav" % clip
	if not _clips.has(path) and FileAccess.file_exists(path):
		_clips[path] = AudioStreamWAV.load_from_file(path)
	if not _clips.has(path):
		return 4.0
	var a := AudioStreamPlayer3D.new()
	a.stream = _clips[path]
	a.bus = "Game"
	a.max_distance = 140.0
	a.unit_size = 11.0
	a.max_db = -5.0
	a.attenuation_filter_cutoff_hz = 2200         # издалека глухо
	add_child(a)
	a.global_position = at
	a.finished.connect(a.queue_free)
	a.play()
	return a.stream.get_length()


func _process(delta: float) -> void:
	_nature_step(delta)
	_indoor_step(delta)
	var data: Array[Vector4] = []
	var colors: Array[Vector4] = []
	for w in _waves:
		w.r += WAVE_SPEED * delta
	_waves = _waves.filter(func(w): return w.r < w.max)
	for w in _waves:
		var c: Color = w.color
		data.append(Vector4(w.pos.x, w.pos.y, w.pos.z, w.r))
		colors.append(Vector4(c.r, c.g, c.b, 1.0 - w.r / w.max))
	var count := 0 if pulses else data.size()       # на станции волн нет, там звук просто освещает
	data.resize(MAX_WAVES)
	colors.resize(MAX_WAVES)
	for m in wave_materials:
		m.set_shader_parameter("wave_count", count)
		m.set_shader_parameter("waves", data)
		m.set_shader_parameter("wave_colors", colors)


# --- Постройка мира ------------------------------------------------------

func _mat(color: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


## Коробка со столкновением. skin из look.gd, пустой: одна преграда, без вида.
func _box(parent: Node3D, size: Vector3, pos: Vector3, skin: String, solid := true, moving := false) -> Node3D:
	var mesh := MeshInstance3D.new()
	if skin != "":
		var bm := BoxMesh.new()
		bm.size = size
		mesh.mesh = bm
		mesh.material_override = Look.skin(skin, moving)
	var node: Node3D = mesh
	if solid:
		node = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		shape.shape = bs
		node.add_child(shape)
		node.add_child(mesh)
		# Всё, во что монстр упрётся телом, для него не проход
		if pos.y - size.y / 2.0 < 2.7 and pos.y + size.y / 2.0 > 0.1:
			nav.block_rect(Rect2(pos.x - size.x / 2.0, pos.z - size.z / 2.0, size.x, size.z))
	parent.add_child(node)
	node.position = pos + Vector3.UP * base_y
	return node


## Сделать предмет твёрдым по его форме. exact: по каждой доске, иначе коробкой. Мелочь и то, что лежит на полу, пропускаем.
func solidify(m: MeshInstance3D, exact := true, block := true) -> void:
	if not m.mesh:
		return
	var box := m.transform * m.get_aabb()
	var ground := base_y if base_y != 0.0 else height(box.get_center().x, box.get_center().z)
	var low := box.position.y - ground
	var high := box.end.y - ground
	if high < 0.30 or low > 2.4 or box.size[box.size.max_axis_index()] < 0.24:
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	if exact:
		if not _solid.has(m.mesh):
			_solid[m.mesh] = m.mesh.create_trimesh_shape()
			_solid[m.mesh].backface_collision = true
		shape.shape = _solid[m.mesh]
	else:
		var bs := BoxShape3D.new()
		bs.size = m.mesh.get_aabb().size.max(Vector3.ONE * 0.04)
		shape.shape = bs
		shape.position = m.mesh.get_aabb().get_center()
	body.add_child(shape)
	m.add_child(body)
	if block and low < 1.6:
		nav.block_turned(m.transform, m.mesh.get_aabb())


static var _solid := {}


## Высота земли в точке.
func height(_x: float, _z: float) -> float:
	return 0.0


func _build_ground_and_fence() -> void:
	_mask = Camp.ground_mask(512, HALF)
	var ground := _box(self, Vector3(300, 1, 300), Vector3(0, -0.5, 0), "wood")
	(ground.get_child(1) as MeshInstance3D).material_override = Look.ground(ImageTexture.create_from_image(_mask), HALF * 2.0)
	var side := HALF * 2.0
	_box(self, Vector3(side, 4, 0.4), Vector3(0, 2, HALF), "wood")
	_box(self, Vector3(0.4, 4, side), Vector3(-HALF, 2, 0), "wood")
	_box(self, Vector3(0.4, 4, side), Vector3(HALF, 2, 0), "wood")
	for y in [0.9, 3.1]:                             # перекладины изнутри
		_box(self, Vector3(side, 0.18, 0.12), Vector3(0, y, HALF - 0.25), "floor", false)
		_box(self, Vector3(0.12, 0.18, side), Vector3(-HALF + 0.25, y, 0), "floor", false)
		_box(self, Vector3(0.12, 0.18, side), Vector3(HALF - 0.25, y, 0), "floor", false)
	var part := HALF - GATE_WIDTH / 2.0
	for s in [-1.0, 1.0]:
		var x: float = s * (GATE_WIDTH + part) / 2.0
		_box(self, Vector3(part, 4, 0.4), Vector3(x, 2, -HALF), "wood")
		for y in [0.9, 3.1]:
			_box(self, Vector3(part, 0.18, 0.12), Vector3(x, y, -HALF + 0.25), "floor", false)
		_box(self, Vector3(0.8, 6, 0.8), Vector3(s * (GATE_WIDTH / 2.0 + 0.4), 3, -HALF), "bark")
	_box(self, Vector3(GATE_WIDTH + 2.4, 0.9, 0.12), GATE + Vector3(0, 5.3, 0.1), "wood", false)
	var title := Label3D.new()
	title.text = "ПАЙНВУД"
	title.shaded = true
	title.font_size = 96
	title.pixel_size = 0.0065
	title.modulate = Color(0.8, 0.78, 0.66)
	add_child(title)
	title.position = GATE + Vector3(0, 5.3, 0.18)
	_gate = _box(self, Vector3(GATE_WIDTH, 4, 0.3), GATE + Vector3(0, 2, 0), "iron", true, true)


## Лампочка пульта: горит красным, чтобы его было видно в темноте вблизи.
func add_lamp(pos: Vector3) -> void:
	var lamp := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.025
	ball.height = 0.05
	lamp.mesh = ball
	lamp.material_override = _mat(Color(1.0, 0.12, 0.06), 2.5)
	add_child(lamp)
	lamp.position = pos
	_lamps.append(lamp)


func open_gate() -> void:
	create_tween().tween_property(_gate, "position:y", -2.5, 3.0)


## Лагерь стоит всегда одинаково, а следы каждую ночь в других местах.
func _build_camp(world_seed: int, saved: Array) -> void:
	var camp = Camp.new()
	camp.build(self)
	board = camp.board
	console = camp.console
	chair = Vector3(console.x, 0, console.z - 1.0)
	beds = camp.beds
	item_pos = camp.item_spots
	var plan := RollCall.make_night(world_seed, camp.item_places, saved)
	rounds = plan.rounds
	rule = plan.rule
	night = rounds[0]
	for pos in item_pos:
		_make_item().position = pos


## Вещи ребёнка: свёрнутая одежда, тетрадь и кружка.
func _make_item() -> Node3D:
	var item := MeshInstance3D.new()
	item.mesh = Look.prop("things", [
		[Vector3(0.36, 0.05, 0.27), Vector3(0, -0.095, 0), "wool"], [Vector3(0.34, 0.05, 0.25), Vector3(0.01, -0.045, 0.0), "wool", Vector3(0, 0.12, 0)],
		[Vector3(0.18, 0.012, 0.24), Vector3(-0.05, -0.012, 0.0), "cover", Vector3(0, 0.4, 0)], [Vector3(0.17, 0.016, 0.23), Vector3(-0.05, 0.002, 0.0), "paper", Vector3(0, 0.4, 0)],
		[Vector3(0.18, 0.006, 0.24), Vector3(-0.05, 0.013, 0.0), "cover", Vector3(0, 0.43, 0)], [Vector3(0.1, 0.004, 0.06), Vector3(-0.05, 0.018, 0.0), "paper", Vector3(0, 0.43, 0)],
		[Vector3(0.07, 0.085, 0.07), Vector3(0.12, 0.022, -0.05), "tin", Vector3(0, 0.6, 0)], [Vector3(0.05, 0.002, 0.05), Vector3(0.12, 0.066, -0.05), "black", Vector3(0, 0.6, 0)]])
	item.visibility_range_end = Camp.SEEN
	item.rotation.y = 0.35
	add_child(item)
	_items.append(item)
	return item


## Лишний: стоит среди своих, пока идёт волна, и пропадает.
func show_extra(pos: Vector3, look_to: Vector3, color: Color) -> void:
	var body := PlayerBody.new()
	body.color = color
	add_child(body)
	body.show_pose("idle")
	body.name = "Extra"
	body.global_position = Vector3(pos.x, 0, pos.z)
	body.rotation.y = atan2(pos.x - look_to.x, pos.z - look_to.z)
	get_tree().create_timer(1.5).timeout.connect(body.queue_free)


## Следующее имя: на тех же местах теперь лежат другие вещи.
func set_round(r: int) -> void:
	night = rounds[r]
	for item in _items:
		item.visible = true


## Куда смотрит изголовье: к стене, у которой стоит кровать.
func bed_head(i: int) -> Vector3:
	return Vector3.FORWARD if beds[i].z < Camp.PLACES["Спальня"].get_center().y else Vector3.BACK


## Место в проходе рядом с кроватью.
func bedside(bed: Vector3) -> Vector3:
	var r: Rect2 = Camp.PLACES["Спальня"]
	return Vector3(bed.x, 0.1, r.get_center().y)


func remove_item(i: int) -> void:
	_items[i].visible = false


func _build_car() -> void:
	# Старая машина у начала тропы: вы приехали не первыми
	_box(self, Vector3(1.9, 1.4, 4.5), CAR + Vector3.UP * 0.7, "")
	var car := MeshInstance3D.new()
	car.mesh = Look.model("car")
	add_child(car)
	car.position = CAR


func _build_trees(rng: RandomNumberGenerator) -> void:
	var kinds := {"pine_a": [], "pine_b": [], "pine_c": [], "dead": []}
	var body := StaticBody3D.new()
	add_child(body)
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.35
	trunk_shape.height = 4.0
	var step := 5.0
	var cells := int(HALF * 2.0 / step)
	for gx in cells:
		for gz in cells:
			var pos := Vector3(
				-HALF + (gx + rng.randf_range(0.15, 0.85)) * step, 0,
				-HALF + (gz + rng.randf_range(0.15, 0.85)) * step)
			var size := rng.randf_range(0.85, 1.2)
			var turn := rng.randf() * TAU
			var pick := rng.randf()
			if rng.randf() > 0.88 or _is_reserved(pos):
				continue
			pos.y = height(pos.x, pos.z)
			if _too_steep(pos):
				continue
			var kind := "dead" if pick < 0.16 else ("pine_a" if pick < 0.44 else ("pine_b" if pick < 0.72 else "pine_c"))
			var tilt := Basis(Vector3(cos(turn), 0, sin(turn)), (size - 1.0) * 0.2)
			kinds[kind].append(Transform3D(tilt * Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), pos))
			var shape := CollisionShape3D.new()
			shape.shape = trunk_shape
			body.add_child(shape)
			shape.position = pos + Vector3.UP * 2.0
			nav.block_circle(Vector2(pos.x, pos.z), trunk_shape.radius)
	for kind: String in kinds:
		_scatter(kind, kinds[kind], tree_far, true)       # дальше не достаёт даже волна от крика


## Всё, сквозь что можно пройти: молодые ели, папоротник, трава, камни.
func _build_undergrowth(rng: RandomNumberGenerator) -> void:
	_grow(rng, "sapling_a", 420, 0.7, 1.4, 45.0, true)
	_grow(rng, "sapling_b", 260, 0.8, 1.2, 50.0, true)
	_grow(rng, "rock_a", 260, 0.4, 1.3, 40.0, true)
	_grow(rng, "rock_b", 220, 0.3, 1.0, 40.0, true)
	_grow(rng, "fern", 5200, 0.7, 1.5, 26.0, false)
	_grow(rng, "grass", 30000, 0.6, 1.25, 20.0, false)


func _grow(rng: RandomNumberGenerator, kind: String, count: int, small: float, big: float, far: float, shadow: bool) -> void:
	var spots: Array = []
	var patches := FastNoiseLite.new()      # растёт пятнами, а не ровным ковром
	patches.seed = kind.hash()
	patches.frequency = 0.07
	var data := _mask.get_data()
	var n := _mask.get_width()
	var k := n / (HALF * 2.0)
	var on_path := 150 if kind == "grass" else 25          # трава заползает на край тропы
	for i in count:
		var pos := Vector3(rng.randf_range(-HALF, HALF), 0, rng.randf_range(-HALF, HALF))
		var size := rng.randf_range(small, big)
		var turn := rng.randf() * TAU
		if count > 500 and patches.get_noise_2d(pos.x, pos.z) < rng.randf_range(-0.35, 0.15):
			continue
		var at := (mini(int((pos.z + HALF) * k), n - 1) * n + mini(int((pos.x + HALF) * k), n - 1)) * 2
		if data[at] > on_path or data[at + 1] > 0 or _is_indoors(pos):
			continue
		if pos.distance_to(SPAWN) < 3.0 or pos.distance_to(CAR) < 2.6:
			continue
		pos.y = height(pos.x, pos.z)
		spots.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), pos))
	_scatter(kind, spots, far, shadow)


func _too_steep(_pos: Vector3) -> bool:
	return false


func _is_reserved(pos: Vector3) -> bool:
	if pos.distance_to(SPAWN) < 6.0 or pos.distance_to(GATE) < 8.0 or pos.distance_to(monster_spawn) < 2.5 or pos.distance_to(CAR) < 4.0:
		return true
	return Camp.is_reserved(pos)


## Много одинаковых моделей. Режем на квадраты, чтобы не рисовать то, чего не видно.
func _scatter(kind: String, spots: Array, far: float, shadow: bool) -> void:
	const CELL := 20.0
	const GRASS := Color(0.52, 0.58, 0.72)        # в сумерках трава не желтеет
	var cells := {}
	for t: Transform3D in spots:
		var key := Vector2i((Vector2(t.origin.x, t.origin.z) / CELL).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	var mesh := Look.model(kind)
	for key: Vector2i in cells:
		var center := Vector3((key.x + 0.5) * CELL, 0, (key.y + 0.5) * CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = cells[key].size()
		for i in mm.instance_count:
			var t: Transform3D = cells[key][i]
			t.origin -= center
			mm.set_instance_transform(i, t)
			# Чуть разный оттенок у каждого, чтобы не было видно копий
			var k := fposmod(t.origin.x * 7.31 + t.origin.z * 3.17, 1.0)
			var tone := Color(0.78 + 0.3 * k, 0.8 + 0.24 * k, 0.78 + 0.2 * fposmod(k * 5.0, 1.0))
			mm.set_instance_color(i, tone * GRASS if kind in ["grass", "fern"] else tone)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = center
		node.visibility_range_end = far + CELL * 0.7
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
