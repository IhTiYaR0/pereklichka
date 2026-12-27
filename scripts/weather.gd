extends Node3D
## Гроза над станцией: тучи, дождь, молнии, объёмный туман, пыль в лучах, пар.
## Живёт внутри мира станции (station_world.gd). Молнии назначает хост, см. things.gd.

const Sfx = preload("res://scripts/sfx.gd")
const Look = preload("res://scripts/look.gd")
const AREA := Vector3(150, 40, 150)

var world: Node3D
var env: Environment
var flash := 0.0
var _sky: ShaderMaterial
var _haze: ShaderMaterial
var _rain: GPUParticles3D
var _dust: GPUParticles3D
var _drops: ShaderMaterial
var _wet_mats: Array[ShaderMaterial] = []      # капли, пелена, струи: всем им нужен отсвет неба
var _veil: GPUParticles3D                      # пелена дождя вдали
var _splash_mat: StandardMaterial3D
var _steam: Array[GPUParticles3D] = []
var _rain_sound: AudioStreamPlayer
var _drip: AudioStreamPlayer
var _pulses: Array = []          # вспышки молнии: [когда, сила]
var _clock := 0.0
var _next := 14.0                # до следующей молнии, считает хост
var _bolt := Vector3(0, 0.4, -1)
var _drift := 0.0
var _deep := 0.0                 # 1: глаза под крышей. world._indoor считает помещением и двор


func _exit_tree() -> void:
	Look.soak(false)


func build(noise: Texture3D) -> void:
	Look.soak(true)
	env = world._env
	_sky = ShaderMaterial.new()
	_sky.shader = preload("res://shaders/clouds.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_sky_affect = 0.45
	# Плёночная передача света: яркое не выгорает в белое пятно
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.5
	env.adjustment_contrast = 1.17
	env.adjustment_saturation = 0.94
	# Объёмный туман: лампы и фонари режут его лучами
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.66, 0.73, 0.80)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 60.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.12
	env.volumetric_fog_sky_affect = 1.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.92
	# Свет расплывается, лужи отражают
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssr_enabled = true
	env.ssr_max_steps = 40
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 1.5
	_haze = ShaderMaterial.new()
	_haze.shader = preload("res://shaders/haze.gdshader")
	_haze.set_shader_parameter("noise_tex", noise)
	_haze.set_shader_parameter("roofs", Look._roofs())
	var vol := FogVolume.new()
	vol.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	vol.size = Vector3(220, 14, 220)
	vol.material = _haze
	add_child(vol)
	vol.position.y = 4.0
	# Крыши и земля, сквозь которые дождь не проходит
	var roof := GPUParticlesCollisionHeightField3D.new()
	roof.size = AREA
	roof.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	roof.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(roof)
	roof.position = Vector3(0, 15, 0)
	_build_rain()
	_build_dust()
	for s in [[Vector3(41.0, 36.5, 6.5), 4.0, 26], [Vector3(-42.6, 0.4, -1.5), 0.9, 10], [Vector3(-3.4, 0.2, -38.0), 1.3, 14], [Vector3(3.2, 0.2, -44.0), 1.2, 12], [Vector3(36.0, 0.4, 12.0), 1.0, 10], [Vector3(-36.0, 2.7, 6.0), 0.5, 8]]:
		_add_steam(s[0], s[1], s[2])
	_rain_sound = world._loop("downpour")
	_drip = world._loop("drip")


func _mote(size: Vector2, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	q.material = mat
	return q


func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## Клуб пара: рваный, с дырами, а не ровный шар.
func _puff() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.028
	noise.fractal_octaves = 4
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0, y - n / 2.0).length() / (n / 2.0)
			var v := clampf(noise.get_noise_2d(x, y) * 1.7 + 0.55 - d * 0.75, 0.0, 1.0) * smoothstep(1.0, 0.55, d)
			img.set_pixel(x, y, Color(1, 1, 1, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_rain() -> void:
	_drops = _rain_mat(1.0, 0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(12, 3.5, 12)
	m.direction = Vector3(0.10, -1, 0.05)
	m.spread = 1.5
	m.initial_velocity_min = 15.0
	m.initial_velocity_max = 19.0
	m.gravity = Vector3.ZERO
	m.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_rain = GPUParticles3D.new()
	_rain.amount = 6500
	_rain.lifetime = 0.85
	_rain.preprocess = 0.8
	_rain.local_coords = false
	_rain.process_material = m
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_rain.draw_pass_1 = _mote(Vector2(0.02, 0.5), _drops)
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-18, -18, -18), Vector3(36, 30, 36))
	add_child(_rain)
	_build_splashes(m)
	_build_veil()


func _rain_mat(strength: float, many: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rain.gdshader")
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("many", many)
	_wet_mats.append(m)
	return m


func _outside(at: Vector3) -> bool:
	return world.Camp.place_at(at) in ["Двор станции", "Лес"]


## Пелена: дождь в десяти и больше метрах, по многу штрихов на карточке. Горит вокруг фонарей.
func _build_veil() -> void:
	var mat := _rain_mat(0.17, 40)
	mat.set_shader_parameter("near_from", 6.0)
	mat.set_shader_parameter("near_to", 11.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_height = 5.0
	m.emission_ring_radius = 34.0
	m.emission_ring_inner_radius = 8.0
	m.spread = 0.5
	m.initial_velocity_min = 14.0
	m.initial_velocity_max = 17.0
	m.gravity = Vector3.ZERO
	m.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_veil = GPUParticles3D.new()
	_veil.amount = 700
	_veil.lifetime = 1.0
	_veil.preprocess = 1.0
	_veil.local_coords = false
	_veil.process_material = m
	_veil.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_veil.draw_pass_1 = _mote(Vector2(3.4, 4.2), mat)
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.visibility_aabb = AABB(Vector3(-38, -24, -38), Vector3(76, 40, 76))
	add_child(_veil)


## Вода с карниза: ряд струек от a до b и брызги под ними. fall: высота падения.
func eave(a: Vector3, b: Vector3, fall: float) -> void:
	var long := a.distance_to(b)
	for low in [false, true]:
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(long / 2.0, 0.0, 0.03)
		var p := GPUParticles3D.new()
		p.process_material = m
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_range_end = 34.0
		if low:
			m.gravity = Vector3.ZERO
			m.scale_min = 0.6
			m.scale_max = 1.4
			p.amount = int(long * 7.0)
			p.lifetime = 0.28
			p.draw_pass_1 = _splash_quad
		else:
			m.gravity = Vector3(0, -9.8, 0)
			m.direction = Vector3.DOWN
			m.spread = 1.0
			m.initial_velocity_min = 0.2
			m.initial_velocity_max = 0.9
			p.lifetime = sqrt(2.0 * fall / 9.8) * 0.96
			p.amount = int(long * 9.0 * p.lifetime) + 1
			p.preprocess = 1.0
			p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
			if not _eave_quad:
				var mat := _rain_mat(1.0, 0)
				mat.set_shader_parameter("thick", 0.0045)
				_eave_quad = _mote(Vector2(0.02, 0.26), mat)
			p.draw_pass_1 = _eave_quad
		p.visibility_aabb = AABB(Vector3(-long / 2.0 - 0.5, -fall - 0.5, -0.6), Vector3(long + 1.0, fall + 1.5, 1.2))
		add_child(p)
		p.position = (a + b) / 2.0 - Vector3(0, fall if low else 0.0, 0)
		p.rotation.y = -atan2(b.z - a.z, b.x - a.x)


var _eave_quad: QuadMesh
var _splash_quad: QuadMesh


## Капля разбилась: крошечный фонтанчик там, куда она упала. На земле, крышах, машине.
func _build_splashes(rain: ParticleProcessMaterial) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for k in 9:                                       # струйки веером, на концах капельки
		var lean := (k - 4) * 0.21 + sin(k * 5.1) * 0.07
		var far := 24.0 + 20.0 * absf(sin(k * 2.7))
		for i in 60:
			var t := i / 59.0
			var at := Vector2(32.0 + sin(lean) * far * t * 1.25, 62.0 - cos(lean) * far * t * (1.55 - 0.75 * t))
			var fat := 0.7 if t < 0.88 else 1.5
			for y in range(int(at.y - 2), int(at.y + 3)):
				for x in range(int(at.x - 2), int(at.x + 3)):
					if x >= 0 and y >= 0 and x < 64 and y < 64:
						var a := clampf(1.3 * fat - Vector2(x, y).distance_to(at), 0.0, 1.0) * (0.35 + 0.65 * t)
						img.set_pixel(x, y, Color(1, 1, 1, maxf(img.get_pixel(x, y).a, a)))
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.65, 0.78)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.albedo_color = Color(0.80, 0.86, 0.92, 0.34)
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.distance_fade_min_distance = 0.3
	mat.distance_fade_max_distance = 1.0
	_splash_mat = mat
	var m := ParticleProcessMaterial.new()
	m.gravity = Vector3.ZERO
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID      # капля проскакивает под землю, это выталкивает брызги наверх
	m.collision_friction = 1.0
	m.collision_bounce = 0.0
	m.scale_min = 0.5
	m.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(0.5, 1.0))
	grow.add_point(Vector2(1, 0.8))
	var ct := CurveTexture.new()
	ct.curve = grow
	m.scale_curve = ct
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	m.color_ramp = gt
	var s := GPUParticles3D.new()
	s.amount = 1400
	s.lifetime = 0.26
	s.fixed_fps = 60
	s.emitting = true                          # сам не сыплет, но без этого засыпает
	s.local_coords = false
	s.process_material = m
	var q := _mote(Vector2(0.06, 0.06), mat)
	q.center_offset = Vector3(0, 0.022, 0)
	s.draw_pass_1 = q
	_splash_quad = q
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visibility_aabb = AABB(Vector3(-100, 30, -100), Vector3(200, 90, 200))
	add_child(s)
	s.position.y = -60.0
	rain.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	rain.sub_emitter_amount_at_collision = 1
	_rain.sub_emitter = _rain.get_path_to(s)


## Пылинки: видны только там, где на них падает свет.
func _build_dust() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _soft_dot()
	mat.albedo_color = Color(1.0, 0.95, 0.85, 0.75)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.3
	mat.distance_fade_max_distance = 0.9
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(5, 1.8, 5)
	m.gravity = Vector3(0, -0.012, 0)
	m.initial_velocity_min = 0.02
	m.initial_velocity_max = 0.12
	m.spread = 180.0
	m.scale_min = 0.5
	m.scale_max = 1.5
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.25
	m.turbulence_noise_scale = 1.5
	_dust = GPUParticles3D.new()
	_dust.amount = 260
	_dust.lifetime = 9.0
	_dust.preprocess = 6.0
	_dust.local_coords = false
	_dust.process_material = m
	_dust.draw_pass_1 = _mote(Vector2(0.012, 0.012), mat)
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.visibility_aabb = AABB(Vector3(-7, -4, -7), Vector3(14, 8, 14))
	add_child(_dust)


static var _steam_mat: StandardMaterial3D
func _add_steam(at: Vector3, size: float, amount: int) -> void:
	if not _steam_mat:
		_steam_mat = StandardMaterial3D.new()
		_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_steam_mat.albedo_texture = _puff()
		_steam_mat.albedo_color = Color(0.8, 0.84, 0.88, 0.10)
		_steam_mat.vertex_color_use_as_albedo = true
		_steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_steam_mat.proximity_fade_enabled = true
		_steam_mat.proximity_fade_distance = 0.7
		_steam_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		_steam_mat.distance_fade_min_distance = 0.4
		_steam_mat.distance_fade_max_distance = 1.8
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0.25, 1, 0.1)
	m.spread = 14.0
	m.initial_velocity_min = 0.5 * sqrt(size)
	m.initial_velocity_max = 1.0 * sqrt(size)
	m.gravity = Vector3(0.12, 0.1, 0.05)
	m.damping_min = 0.1
	m.damping_max = 0.25
	m.angle_min = -180.0
	m.angle_max = 180.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = grow
	m.scale_curve = ct
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	m.color_ramp = gt
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 3.2 + size
	p.process_material = m
	p.draw_pass_1 = _mote(Vector2(size, size) * 1.7, _steam_mat)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -1, -6) * size, Vector3(12, 12, 12) * size)
	p.visibility_range_end = 45.0 + size * 12.0
	add_child(p)
	p.position = at
	_steam.append(p)


## Удар молнии. where: откуда, late: через сколько секунд гром, soft: далёкая.
func strike(where: Vector3, late: float, soft: bool) -> void:
	if world.riding:
		return
	_bolt = where
	var power := 0.45 if soft else 1.0
	_pulses = [[0.0, power], [0.09, 0.2 * power], [0.16, 0.85 * power], [0.30, 0.1], [0.38, 0.5 * power], [0.62, 0.0]]
	_clock = 0.0
	world._sun.rotation = Vector3(-0.62, atan2(where.x, where.z), 0)
	get_tree().create_timer(late).timeout.connect(func():
		var a := AudioStreamPlayer.new()
		a.stream = Sfx.get_sound("thunder_1" if soft else "thunder_0")
		a.bus = "Game"
		a.volume_db = lerpf(-9.0, -15.0, world._indoor) - (5.0 if soft else 0.0)
		a.pitch_scale = randf_range(0.85, 1.08)
		add_child(a)
		a.finished.connect(a.queue_free)
		a.play()
		world.thunder_left = 2.0 if soft else 3.5)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var f: float = world._night
	var inside: float = world._indoor
	_deep = move_toward(_deep, 0.0 if _outside(cam.global_position) else 1.0, delta * 1.5)
	var away: bool = world.riding
	world.thunder_left = maxf(0.0, world.thunder_left - delta)
	_drift += delta * 0.012
	# Молния: рваная вспышка, свет через окна
	_clock += delta
	flash = 0.0
	for i in range(_pulses.size() - 1):
		if _clock >= _pulses[i][0] and _clock < _pulses[i + 1][0]:
			flash = lerpf(_pulses[i][1], _pulses[i + 1][1], (_clock - _pulses[i][0]) / (_pulses[i + 1][0] - _pulses[i][0]))
	var sun: DirectionalLight3D = world._sun
	env.ambient_light_energy = world.ambient_base + flash * lerpf(0.5, 0.22, _deep)
	sun.light_specular = 0.0 if flash > 0.0 else 1.0
	if flash > 0.0:
		sun.visible = true
		sun.light_color = Color(0.72, 0.82, 1.0)
		sun.light_energy = world.sun_base + 2.6 * flash
	elif sun.light_energy != world.sun_base:
		sun.light_energy = world.sun_base
		sun.light_color = Color(0.6, 0.8, 1.0)
		sun.rotation_degrees = Vector3(-55, 30, 0)
		sun.visible = f < 0.99
	_sky.set_shader_parameter("base", env.fog_light_color)
	_sky.set_shader_parameter("flash", flash)
	_sky.set_shader_parameter("bolt", _bolt)
	_sky.set_shader_parameter("drift", _drift)
	env.volumetric_fog_density = lerpf(0.013, 0.008, _deep)
	_haze.set_shader_parameter("tint", Color(0.30, 0.34, 0.38).lerp(Color(0.62, 0.70, 0.78), _deep))      # во дворе туман тёмный, иначе ночь сереет
	_haze.set_shader_parameter("density", 0.0 if away else lerpf(0.050, 0.030, _deep))
	world._mist_mat.set_shader_parameter("amount", 0.0 if away else lerpf(0.040, 0.016, _deep))
	# Дождь идёт за глазами, под крышу его не пускает карта высот
	_rain.visible = not away
	_rain.emitting = not away
	_rain.global_position = cam.global_position + Vector3(0, 7.5, 0) - cam.global_transform.basis.z * Vector3(1, 0, 1) * 5.0
	var shine := 0.10 * (1.0 - f) + 0.9 * flash
	for m in _wet_mats:
		m.set_shader_parameter("glow", Vector3(0.55, 0.65, 0.78) * shine)
	# Дождь идёт волнами: то стихает, то хлещет, и ветер его клонит
	var t := Time.get_ticks_msec() * 0.001
	var gust := 0.5 + 0.5 * sin(t * 0.21) * sin(t * 0.083 + 1.3)
	_rain.amount_ratio = lerpf(0.55, 1.0, gust)
	var lean := Vector3(lerpf(0.04, 0.24, gust), -1, lerpf(0.02, 0.10, gust))
	(_rain.process_material as ParticleProcessMaterial).direction = lean
	(_veil.process_material as ParticleProcessMaterial).direction = lean
	var open := not away and _outside(cam.global_position)
	_veil.visible = open
	_veil.emitting = open
	_veil.global_position = cam.global_position + Vector3(0, 8.0, 0)
	_drops.set_shader_parameter("strength", lerpf(0.8, 1.0, gust))
	_splash_mat.emission_energy_multiplier = shine
	_dust.global_position = cam.global_position - cam.global_transform.basis.z * 2.5
	_dust.emitting = _deep > 0.5
	_dust.visible = _deep > 0.02 and not away
	var out_db := -60.0 if away else lerpf(-20.0, -31.0, inside)
	_rain_sound.volume_db = move_toward(_rain_sound.volume_db, out_db, delta * 40.0)
	_drip.volume_db = move_toward(_drip.volume_db, -23.0 if inside > 0.5 and not away else -60.0, delta * 40.0)
	# Молнии назначает хост, чтобы у всех вспыхивало разом
	if multiplayer.is_server() and world.main.playing and not away:
		_next -= delta
		if _next <= 0.0:
			_next = randf_range(16.0, 42.0)
			var a := randf() * TAU
			world.main.things.lightning.rpc(Vector3(sin(a), randf_range(0.25, 0.6), cos(a)), randf_range(0.7, 3.4), randf() < 0.45)
