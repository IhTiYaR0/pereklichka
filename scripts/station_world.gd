extends "res://scripts/world.gd"
## Мир первого уровня: станция, лифт и машина, в которой начинается игра.

const Station = preload("res://scripts/station.gd")
const EDGE := 80.0            # дальше туман разворачивает
const STEP := 200             # клеток рельефа по стороне, по метру
const RIDE := Vector3(0, 0, 420)      # где стоит декорация дороги
const DEPTH := 46.0           # глубина шахты
const SEATS: Array[Vector3] = [Vector3(-0.42, 0.62, -0.35), Vector3(0.42, 0.62, -0.35), Vector3(-0.42, 0.62, 0.75), Vector3(0.42, 0.62, 0.75),
	Vector3(-0.42, 0.62, 1.85), Vector3(0.42, 0.62, 1.85), Vector3(-0.42, 0.62, 2.95), Vector3(0.42, 0.62, 2.95)]

var main: Node
var plan: RefCounted
var spots := {}
var cage: Node3D
var van: Node3D
var ride: Node3D
var _lid: MeshInstance3D
var _lights: Array[Dictionary] = []    # лампы: {light, bulb, on, level}
var _trunks: Array[Node3D] = []
var _music: AudioStreamPlayer3D
var _motor: AudioStreamPlayer3D
var _wiper: Node3D
const Weather = preload("res://scripts/weather.gd")
var weather: Node3D
var puddles: Node3D             # вода во дворе и её отражения
var ambient_base := 0.3
var lamp_shadows := 3           # у скольких ближних ламп настоящие тени
var _probe_night := 0.0
var _probes: Array[ReflectionProbe] = []
var sun_base := 0.5             # свет неба без молнии
var riding := false
var beacon := true            # красные огни на вышке горят


func build(world_seed: int, _saved: Array = []) -> void:
	Camp = Station
	spawn = Vector3(0, 0, 41)
	tree_far = 88.0
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	monster_spawn = Vector3(0, 0.1, -75)
	nav = NavGrid.new(HALF)
	_build_weather()
	weather = Weather.new()
	weather.world = self
	add_child(weather)
	weather.build(_mist_mat.get_shader_parameter("noise_tex"))
	pulses = preload("res://scripts/pulses.gd").new()
	pulses.world = self
	add_child(pulses)
	_build_land()
	plan = Station.new()
	plan.build(self)
	preload("res://scripts/station_details.gd").new().build(self, plan)
	beds = plan.beds
	spots = plan.spots
	for p in plan.lamps:
		_add_lamp(p)
	_build_lift()
	_build_beacons()
	_build_floods()
	_build_probes()
	van = _build_van()
	add_child(van)
	van.position = Station.VAN
	van.rotation.y = 0.35
	solidify(van.get_child(0), true, false)
	nav.block_circle(Vector2(Station.VAN.x, Station.VAN.z), 1.8)
	nav.block_circle(Vector2(Station.VAN.x + 0.7, Station.VAN.z + 2.0), 1.8)
	_block_slopes()
	_build_ride()
	_build_trees(rng)
	_build_undergrowth(rng)
	_build_ambience()


## Снаружи туман реже, чем в лесу: громады зданий должны нависать силуэтами.
func set_night(f: float) -> void:
	if absf(f - _probe_night) > 0.3:            # погасло: отражения комнат тоже должны погаснуть
		_probe_night = f
		if is_inside_tree():
			refresh_probes()
	for p in _probes:
		p.intensity = 0.8 * (1.0 - smoothstep(0.5, 0.95, f))
	super.set_night(f)
	var open := 1.0 - f
	_env.fog_density = lerpf(0.017, 0.045, f)
	var sky := Color(0.075, 0.105, 0.13).lerp(NIGHT_FOG, smoothstep(0.55, 1.0, f))
	_env.background_color = sky
	_env.fog_light_color = sky
	_mist_mat.set_shader_parameter("fog_color", sky)
	_mist_mat.set_shader_parameter("amount", 0.16 * lerpf(1.0, 0.1, _indoor))
	ambient_base = lerpf(0.30, 0.020, smoothstep(0.0, 0.92, f)) if open > 0.0 else 0.020
	_env.ambient_light_energy = ambient_base
	sun_base = 1.0 * open
	_sun.light_energy = sun_base


## Прожекторы у подножия корпуса: освещают фасад снизу вверх.
func _build_floods() -> void:
	for x in [-13.0, 13.0]:
		var s := SpotLight3D.new()
		s.light_color = Color(1.0, 0.82, 0.58)
		s.light_energy = 0.0
		s.spot_range = 34.0
		s.spot_angle = 52.0
		s.spot_attenuation = 0.7
		s.shadow_enabled = false
		s.light_volumetric_fog_energy = 2.0
		add_child(s)
		s.position = Vector3(x, 0.6, -15.5)
		s.look_at(Vector3(x * 0.55, 8.5, -26.0))
		_floods.append(s)
		var box := MeshInstance3D.new()
		box.mesh = Look.prop("flood", [[Vector3(0.6, 0.45, 0.3), Vector3(0, 0.4, 0), "van"], [Vector3(0.5, 0.35, 0.02), Vector3(0, 0.4, -0.16), "paper"], [Vector3(0.7, 0.1, 0.5), Vector3(0, 0.05, 0), "iron"]])
		add_child(box)
		box.position = Vector3(x, 0.0, -15.2)
		solidify(box, false)


var _floods: Array[SpotLight3D] = []
var _shade_time := 0.0


func _is_reserved(pos: Vector3) -> bool:
	return Station.is_reserved(pos)


# --- Рельеф ---------------------------------------------------------------

var _hills := FastNoiseLite.new()
var _bumps := FastNoiseLite.new()


## Двор почти ровный, но живой. Вокруг холмы, справа от дороги овраг, рубка на своём холме.
func height(x: float, z: float) -> float:
	var y := Station.YARD
	var out := Vector2(maxf(maxf(y.position.x - x, x - y.end.x), 0.0), maxf(maxf(y.position.y - z, z - y.end.y), 0.0)).length()
	var road := smoothstep(5.0, 17.0, absf(x)) if z > 40.0 else 1.0
	var wild := smoothstep(1.0, 34.0, out)
	var h := wild * road * (7.0 + 9.0 * _hills.get_noise_2d(x, z)) + wild * wild * road * 6.0
	h += _bumps.get_noise_2d(x * 3.0, z * 3.0) * 0.5 * smoothstep(0.0, 8.0, out)
	# Овраг вдоль дороги слева
	h -= 5.5 * exp(-pow((x + 22.0 + sin(z * 0.07) * 6.0) / 6.0, 2.0)) * smoothstep(56.0, 70.0, z)
	# Двор: кочки и колеи, но у стен и у лифта ровно
	if out <= 0.0:
		var flat := 1.0
		for r: Rect2 in Station.PLACES.values():
			flat = minf(flat, smoothstep(0.6, 5.0, _rect_gap(r, x, z)))
		h += (_bumps.get_noise_2d(x * 2.2, z * 2.2) * 0.38 - 0.07) * flat
		for s in [-1.1, 1.1]:
			h -= 0.13 * exp(-pow((x - s - sin(z * 0.05) * 0.8) / 0.28, 2.0)) * smoothstep(-22.0, -14.0, z) * flat
	var k := Vector2(x - Station.KNOLL.x, z - Station.KNOLL.z).length()
	var knoll := smoothstep(17.5, 7.5, k)
	return lerpf(h, Station.KNOLL.y - 0.02, knoll) if knoll > 0.0 else h


static func _rect_gap(r: Rect2, x: float, z: float) -> float:
	return Vector2(maxf(maxf(r.position.x - x, x - r.end.x), 0.0), maxf(maxf(r.position.y - z, z - r.end.y), 0.0)).length()


func _too_steep(pos: Vector3) -> bool:
	return absf(height(pos.x + 1.0, pos.z) - pos.y) > 1.1 or absf(height(pos.x, pos.z + 1.0) - pos.y) > 1.1


func _build_land() -> void:
	_hills.seed = 11
	_hills.frequency = 0.021
	_hills.fractal_octaves = 4
	_bumps.seed = 5
	_bumps.frequency = 0.045
	_bumps.fractal_octaves = 3
	var n := STEP + 1
	var tall := PackedFloat32Array()
	tall.resize(n * n)
	for z in n:
		for x in n:
			tall[z * n + x] = height(x - HALF, z - HALF)
	# Преграда
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = tall
	shape.shape = hm
	body.add_child(shape)
	add_child(body)
	# Вид: вдвое мельче сетки преграды, чтобы кочки были круглыми
	var m := STEP * 2 + 1
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	v.resize(m * m)
	nn.resize(m * m)
	for z in m:
		for x in m:
			var gx := x / 2
			var gz := z / 2
			var h := tall[gz * n + gx]
			if x % 2 or z % 2:
				h = (h + tall[gz * n + mini(gx + x % 2, STEP)] + tall[mini(gz + z % 2, STEP) * n + gx] + tall[mini(gz + z % 2, STEP) * n + mini(gx + x % 2, STEP)]) / 4.0
			v[z * m + x] = Vector3(x * 0.5 - HALF, h, z * 0.5 - HALF)
	for z in m:
		for x in m:
			var a := v[z * m + mini(x + 1, m - 1)].y - v[z * m + maxi(x - 1, 0)].y
			var b := v[mini(z + 1, m - 1) * m + x].y - v[maxi(z - 1, 0) * m + x].y
			nn[z * m + x] = Vector3(-a, 1.0, -b).normalized()
	var idx := PackedInt32Array()
	idx.resize((m - 1) * (m - 1) * 6)
	var i := 0
	for z in m - 1:
		for x in m - 1:
			var c := z * m + x
			for q in [c, c + 1, c + m, c + 1, c + m + 1, c + m]:
				idx[i] = q
				i += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nn
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mask = _land_mask()
	var mat := Look.land(ImageTexture.create_from_image(_mask), HALF * 2.0)
	mat.set_shader_parameter("hole", Vector4(Station.LIFT.x, Station.LIFT.z, Station.LIFT_HALF, Station.LIFT_HALF))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # стоила 6 мс кадра, а тени от неё не видно
	add_child(node)
	puddles = preload("res://scripts/puddles.gd").new()
	add_child(puddles)
	puddles.build(self, mat)


## r: вытоптано, g: лужи и дома (там ничего не растёт).
func _land_mask() -> Image:
	const SIZE := 400
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 2)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x * 0.5 + 0.25 - HALF, y * 0.5 + 0.25 - HALF)
			var near := 99.0
			if absf(p.x) < 8.0 or Station.YARD.has_point(p):
				for line in Station.PATHS:
					near = minf(near, Geometry2D.get_closest_point_to_segment(p, line[0], line[1]).distance_to(p))
			var out := _rect_gap(Station.YARD, p.x, p.y)
			var bump := _bumps.get_noise_2d(p.x * 2.2, p.y * 2.2)
			var worn := maxf(1.0 - smoothstep(1.6, 4.0, near), (0.62 + bump * 0.5) * (1.0 - smoothstep(-1.0, 4.0, out)))
			var pool := smoothstep(0.16, 0.42, -bump + 0.12 * (1.0 - smoothstep(0.8, 2.6, near))) * (1.0 - smoothstep(0.0, 5.0, out)) * 0.9
			for r: Rect2 in Station.PLACES.values():
				if _rect_gap(r, p.x, p.y) < 1.2:
					pool = 1.0 if r.grow(-0.3).has_point(p) else 0.0      # под полом ничего не растёт
			if Vector2(p.x - Station.KNOLL.x, p.y - Station.KNOLL.z).length() < 17.0:
				pool = 0.0
				worn = minf(worn, maxf(0.3, 1.0 - smoothstep(1.0, 2.6, near)))
			data[(y * SIZE + x) * 2] = int(clampf(worn, 0.0, 1.0) * 255.0)
			data[(y * SIZE + x) * 2 + 1] = int(clampf(pool, 0.0, 1.0) * 255.0)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, data)


## Монстр не лезет на отвесные склоны.
func _block_slopes() -> void:
	for x in range(-98, 98, 2):
		for z in range(-98, 98, 2):
			if _rect_gap(Station.YARD, x, z) > 2.0:
				var h := height(x, z)
				if absf(height(x + 1.0, z) - h) > 1.0 or absf(height(x, z + 1.0) - h) > 1.0:
					nav.block_rect(Rect2(x - 0.6, z - 0.6, 1.2, 1.2))


func bedside(bed: Vector3) -> Vector3:
	return Vector3(bed.x + 1.9, 0.1, bed.z)


func bed_head(_i: int) -> Vector3:
	return Vector3.LEFT


# --- Свет -----------------------------------------------------------------

func _add_lamp(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.77, 0.52)
	light.omni_range = 8.0 if pos.y < 4.0 else 15.0
	light.omni_attenuation = 1.7
	light.light_energy = 0.0
	light.light_volumetric_fog_energy = 1.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 15.0
	add_child(light)
	light.position = pos - Vector3.UP * 0.35
	var tall := pos.y - base_y > 4.0
	var spot := SpotLight3D.new()
	spot.spot_range = 20.0 if tall else 9.5
	spot.spot_angle = 56.0 if tall else 58.0
	spot.spot_angle_attenuation = 0.95
	spot.spot_attenuation = 1.1
	spot.light_energy = 0.0
	spot.light_size = 0.06
	spot.shadow_blur = 1.4
	spot.shadow_bias = 0.04
	spot.light_volumetric_fog_energy = 1.0 if tall else 1.7
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 60.0
	spot.distance_fade_length = 15.0
	add_child(spot)
	spot.position = pos - Vector3.UP * 0.06
	spot.rotation.x = -PI / 2.0
	# У каждой лампы свой накал: одна теплее, другая тусклее, старые дрожат
	var luck := absf(sin(pos.x * 12.9 + pos.z * 78.2))
	var tone := Color(1.0, 0.80, 0.56).lerp(Color(1.0, 0.68, 0.38), fposmod(luck * 7.0, 1.0))
	light.light_color = tone
	spot.light_color = tone
	light.light_volumetric_fog_energy = 0.35
	light.light_specular = 0.2
	var bulb := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	bulb.mesh = ball
	var m := _mat(Color(0.25, 0.22, 0.18))
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.38)
	m.emission_energy_multiplier = 0.0
	bulb.material_override = m
	bulb.visibility_range_end = 60.0
	add_child(bulb)
	bulb.position = pos
	# Ореол, который видно сквозь туман
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 5.0)
	halo.mesh = quad
	halo.material_override = _halo_material()
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.visibility_range_end = 90.0
	halo.visible = false
	add_child(halo)
	halo.position = pos
	_lights.append({"light": light, "bulb": m, "halo": halo, "on": false, "level": 0.0, "pos": pos, "swing": randf() * TAU, "spot": spot, "power": lerpf(0.42, 1.0, luck * luck), "old": fposmod(luck * 13.0, 1.0) < 0.22, "buzz": 0.0})


static var _halo_mat: StandardMaterial3D
func _halo_material() -> StandardMaterial3D:
	if not _halo_mat:
		var g := Gradient.new()
		var glow := PackedColorArray()               # спад без ступенек и без видимого края
		var steps := PackedFloat32Array()
		for i in 24:
			var r := i / 23.0
			glow.append(Color(1.0, 0.60, 0.25).lerp(Color(1.0, 0.34, 0.08), sqrt(r)) * Color(1, 1, 1, (0.55 * exp(-r * 17.0) + 0.15 * exp(-r * 5.2)) * pow(1.0 - r, 1.6)))
			steps.append(r)
		g.colors = glow
		g.offsets = steps
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.use_hdr = true
		tex.width = 256
		tex.height = 256
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_halo_mat = StandardMaterial3D.new()
		_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_halo_mat.albedo_texture = tex
		_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_halo_mat.disable_fog = true
		_halo_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA     # вблизи ореола не видно
		_halo_mat.distance_fade_min_distance = 2.5
		_halo_mat.distance_fade_max_distance = 11.0
	return _halo_mat


## Отражения комнат: мокрый пол и железо отражают свою комнату, а не небо.
func _build_probes() -> void:
	for n in ["Столовая", "Спальня", "Коридор", "Душевая", "Медпункт", "Кабинет", "Котельная", "Буровой корпус"]:
		var r: Rect2 = Station.PLACES[n]
		var tall: float = {"Буровой корпус": 16.0, "Котельная": 7.0}.get(n, 3.4)
		var p := ReflectionProbe.new()
		p.size = Vector3(r.size.x + 0.3, tall + 0.4, r.size.y + 0.3)
		p.interior = true
		p.box_projection = true
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.max_distance = 40.0
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.intensity = 0.8
		add_child(p)
		p.position = Vector3(r.get_center().x, tall / 2.0 + 0.05, r.get_center().y)
		p.origin_offset = Vector3(0, minf(0.0, 1.7 - tall / 2.0), 0)
		_probes.append(p)


## Свет изменился: переснять отражения.
func refresh_probes() -> void:
	for p in _probes:
		p.update_mode = ReflectionProbe.UPDATE_ALWAYS
	await get_tree().create_timer(0.15).timeout
	for p in _probes:
		if is_instance_valid(p):
			p.update_mode = ReflectionProbe.UPDATE_ONCE


## Какие лампы горят. which: функция от места, spread: за сколько секунд волной от from.
func power(on: bool, spread := 0.0, from := Vector3.ZERO, which := Callable()) -> void:
	for late in [0.6, spread + 0.8]:
		get_tree().create_timer(late).timeout.connect(refresh_probes)
	var speed := 0.0
	for l in _lights:
		speed = maxf(speed, from.distance_to(l.pos))
	for l in _lights:
		if which.is_valid() and not which.call(l.pos):
			continue
		var wait: float = spread * from.distance_to(l.pos) / maxf(speed, 1.0)
		if not on:
			wait = spread - wait                      # гаснет с дальних к ближним
		if spread <= 0.0:
			l.on = on
		else:
			get_tree().create_timer(wait).timeout.connect(func():
				l.on = on
				sound_at("spark", l.pos, -10.0, 40.0))


func _lamp_step(delta: float) -> void:
	var near: float = _lights.filter(func(l): return l.pos.z < -20.0 and l.pos.z > -27.0).reduce(func(a, l): return maxf(a, l.level), 0.0)
	for s in _floods:
		s.light_energy = 6.5 * near
		s.visible = near > 0.01
	for l in _lights:
		var want := 0.0
		if l.on:
			want = 1.0
			var d: float = dread.distance_to(l.pos)      # рядом с ним лампы дрожат
			if d < 15.0:
				want = 1.0 if randf() > 0.5 * (1.0 - d / 15.0) + 0.15 else 0.15
		if want == 0.0 and l.level < 0.005 and not l.halo.visible:
			continue
		l.level = move_toward(l.level, want, delta * 14.0)
		var low: bool = l.light.omni_range < 10.0
		if l.old and l.on:                          # старая лампа иногда моргает
			l.buzz -= delta
			if l.buzz < -randf_range(1.5, 9.0):
				l.buzz = randf_range(0.08, 0.5)
		var dip := randf_range(0.25, 0.9) if l.old and l.buzz > 0.0 else 1.0
		var glow: float = l.level * l.power * dip
		# Света мало: яркое пятно под лампой, а до углов он не достаёт
		l.light.light_energy = (0.42 if low else 1.3) * glow
		l.spot.light_energy = (4.6 if low else 11.0) * glow
		l.spot.visible = l.level > 0.01
		l.light.visible = l.level > 0.01
		l.bulb.emission_energy_multiplier = 5.0 * l.level
		l.halo.visible = l.level > 0.3
		# Качается от сквозняка, сильнее после грома
		var a: float = (0.05 if l.light.omni_range < 10.0 else 0.10) * (2.5 if thunder_left > 0.0 else 1.0)
		var t: float = Time.get_ticks_msec() * 0.001 + l.swing
		l.light.position = l.pos + Vector3(sin(t * 1.7) * a, -0.35, cos(t * 1.3) * a)
		l.spot.rotation = Vector3(-PI / 2.0 + cos(t * 1.3) * a * 0.7, 0, sin(t * 1.7) * a * 0.7)
	# Тени от ламп только у ближних: так лучи и пар выглядят настоящими, а кадры не падают
	_shade_time -= delta
	var cam := get_viewport().get_camera_3d()
	if _shade_time <= 0.0 and cam:
		_shade_time = 0.4
		var near_ones := _lights.filter(func(l): return l.level > 0.3)
		near_ones.sort_custom(func(a, b): return a.pos.distance_squared_to(cam.global_position) < b.pos.distance_squared_to(cam.global_position))
		for i in near_ones.size():
			var l: SpotLight3D = near_ones[i].spot
			var on: bool = i < lamp_shadows
			if on and not l.shadow_enabled:
				l.shadow_opacity = 0.0             # тень проявляется плавно, а не выскакивает
				l.shadow_enabled = true
			near_ones[i].shade = 1.0 if on else 0.0
	for l in _lights:
		if l.spot.shadow_enabled:
			l.spot.shadow_opacity = move_toward(l.spot.shadow_opacity, l.get("shade", 0.0), delta * 2.5)
			if l.spot.shadow_opacity <= 0.0 and l.get("shade", 0.0) == 0.0:
				l.spot.shadow_enabled = false


var dread := Vector3(0, -999, 0)       # где монстр


# --- Звуки ----------------------------------------------------------------

func sound_at(name_: String, pos: Vector3, volume := -8.0, far := 60.0, pitch := 1.0) -> AudioStreamPlayer3D:
	var a := _player_at(Sfx.get_sound(name_), pos, volume, far)
	a.pitch_scale = pitch
	a.finished.connect(a.queue_free)
	a.play()
	return a


func _build_ambience() -> void:
	_wind = _loop("wind")
	_hum = _loop("night")
	_music = _player_at(Sfx.get_sound("waltz", true), spots["music"], -13.0, 42.0)
	_motor = _player_at(Sfx.get_sound("generator", true), spots["generator"], -11.0, 46.0)
	set_night(0.0)


func music(on: bool) -> void:
	if on != _music.playing:
		_music.playing = on


func motor(on: bool) -> void:
	if on != _motor.playing:
		_motor.playing = on


func _nature_step(delta: float) -> void:
	if not riding:
		super._nature_step(delta)


## Красные огни на вышке: видно с любого края станции.
func _build_beacons() -> void:
	for y in [64.5, 45.0, 22.0]:
		var halo := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * (9.0 if y > 50.0 else 6.0)
		halo.mesh = quad
		var m: StandardMaterial3D = _halo_material().duplicate()
		m.albedo_color = Color(1.0, 0.1, 0.05)
		halo.material_override = m
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(halo)
		halo.position = Station.LIFT + Vector3(0, y, 0)
		_beacons.append(halo)


var _beacons: Array[MeshInstance3D] = []


## Манометры: стрелка показывает задвижку, зелёная черта сколько нужно.
func _gauge_step() -> void:
	var valve = main.work.parts.get("water_valve")
	if not valve or not plan:
		return
	for g in plan.gauges:
		var live: bool = not g.solo or main.players.size() == 1
		var jerk := sin(Time.get_ticks_msec() * 0.031) * 0.012 + sin(Time.get_ticks_msec() * 0.0077) * 0.016
		g.needle.rotation.z = lerpf(2.2, -2.2, clampf(valve.shown + (jerk if valve.shown > 0.02 else 0.0), 0.0, 1.0)) if live else 2.2
		g.zone.rotation.z = lerpf(2.2, -2.2, valve.aim)
		g.zone.visible = live


func _process(delta: float) -> void:
	_gauge_step()
	super._process(delta)
	for b in _beacons:
		b.visible = beacon and fmod(Time.get_ticks_msec() / 1000.0, 2.4) < 1.3
	_lamp_step(delta)
	if riding:
		_ride_step(delta)


# --- Лифт -----------------------------------------------------------------

func _build_lift() -> void:
	var h := Station.LIFT_HALF
	for i in 4:                                       # стенки шахты
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		var wall := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(h * 2.0 + 0.4, DEPTH + 8.0, 0.2)
		wall.mesh = q
		wall.material_override = Look.skin("stone")
		add_child(wall)
		wall.transform = Transform3D(turn, Station.LIFT + turn * Vector3(0, -(DEPTH + 8.0) / 2.0 - 0.02, h + 0.1))
	_lid = MeshInstance3D.new()
	_lid.mesh = Look.prop("lid", [[Vector3(h * 2.0, 0.04, h * 2.0), Vector3.ZERO, "iron"], [Vector3(h * 2.0, 0.05, 0.12), Vector3(0, 0.02, -0.7), "red"], [Vector3(h * 2.0, 0.05, 0.12), Vector3(0, 0.02, 0.7), "red"]])
	add_child(_lid)
	_lid.position = Station.LIFT + Vector3(0, 0.02, 0)
	cage = Node3D.new()
	add_child(cage)
	var s := h - 0.12
	var parts := [[Vector3(s * 2, 0.08, s * 2), Vector3(0, 0.02, 0), "iron"], [Vector3(s * 2, 0.08, s * 2), Vector3(0, 2.7, 0), "iron"], [Vector3(0.5, 0.35, 0.5), Vector3(0, 2.9, 0), "iron"]]
	for x in [-s, s]:
		for z in [-s, s]:
			parts.append([Vector3(0.12, 2.7, 0.12), Vector3(x, 1.35, z), "red"])
	for i in 9:
		var at := -s + (i + 0.5) * s * 2.0 / 9.0
		parts.append([Vector3(0.03, 2.6, 0.03), Vector3(at, 1.35, -s), "iron"])
		parts.append([Vector3(0.03, 2.6, 0.03), Vector3(-s, 1.35, at), "iron"])
		parts.append([Vector3(0.03, 2.6, 0.03), Vector3(s, 1.35, at), "iron"])
	var body := MeshInstance3D.new()
	body.mesh = Look.prop("cage", parts)
	cage.add_child(body)
	var bars := []
	for i in 11:
		bars.append([Vector3(0.03, 2.55, 0.03), Vector3(-s + (i + 0.5) * s * 2.0 / 11.0, 1.35, 0), "iron"])
	for y in [0.4, 1.4, 2.4]:
		bars.append([Vector3(s * 2, 0.05, 0.04), Vector3(0, y, 0), "iron"])
	var door := MeshInstance3D.new()
	door.name = "Door"
	door.mesh = Look.prop("cagedoor", bars)
	cage.add_child(door)
	door.position = Vector3(0, 2.6, s)                # поднята
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.light_color = Color(1.0, 0.35, 0.2)
	lamp.light_energy = 1.6
	lamp.omni_range = 6.0
	cage.add_child(lamp)
	lamp.position = Vector3(0, 2.45, 0)
	cage.position = Station.LIFT + Vector3(0, -DEPTH, 0)
	cage.visible = false


func lift_up(sec: float) -> void:
	cage.visible = true
	_lid.visible = false
	cage.position.y = -DEPTH * 0.6
	_lift_tween = create_tween()
	_lift_tween.tween_property(cage, "position:y", 0.0, sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)


var _lift_tween: Tween


func lift_hold(on: bool) -> void:
	if _lift_tween and _lift_tween.is_valid():
		if on:
			_lift_tween.pause()
		else:
			_lift_tween.play()


func lift_down(sec: float) -> void:
	var door: Node3D = cage.get_node("Door")
	create_tween().tween_property(door, "position:y", 0.0, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(cage, "position:y", -DEPTH, sec).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE).set_delay(1.2)


# --- Машина ---------------------------------------------------------------

## Буханка. Нос смотрит на -Z.
func _build_van() -> Node3D:
	var root := Node3D.new()
	var skin := "van"
	var parts := [
		[Vector3(1.9, 0.12, 6.0), Vector3(0, 0.38, 1.0), "black"], [Vector3(1.9, 0.08, 6.0), Vector3(0, 2.12, 1.0), skin],
		[Vector3(0.06, 0.75, 6.0), Vector3(-0.95, 0.78, 1.0), skin], [Vector3(0.06, 0.75, 6.0), Vector3(0.95, 0.78, 1.0), skin],
		[Vector3(1.9, 0.8, 0.08), Vector3(0, 0.8, -1.98), skin], [Vector3(1.9, 1.7, 0.06), Vector3(0, 1.28, 3.98), skin],
		[Vector3(1.6, 0.2, 0.36), Vector3(0, 1.13, -1.75), "black"], [Vector3(0.34, 0.12, 0.1), Vector3(0.1, 1.05, -1.55), "tin"],
		[Vector3(1.98, 0.16, 0.12), Vector3(0, 0.42, -2.06), "iron"], [Vector3(1.98, 0.16, 0.12), Vector3(0, 0.42, 4.04), "iron"]]
	for x in [-0.94, 0.94]:
		for z in [-1.95, -0.85, 0.35, 1.45, 2.55, 3.95]:
			parts.append([Vector3(0.08, 1.0, 0.09), Vector3(x, 1.62, z), skin])
		for z in [-1.25, 2.9]:
			parts.append([Vector3(0.24, 0.66, 0.66), Vector3(x, 0.33, z), "rubber"])
			parts.append([Vector3(0.26, 0.48, 0.48), Vector3(x, 0.33, z), "rubber", Vector3(PI / 4.0, 0, 0)])
	for seat in SEATS:
		parts.append([Vector3(0.52, 0.14, 0.5), Vector3(seat.x, 0.75, seat.z + 0.1), "seat"])
		parts.append([Vector3(0.52, 0.75, 0.13), Vector3(seat.x, 1.1, seat.z + 0.36), "seat", Vector3(0.14, 0, 0)])
	for i in 8:                                       # руль
		var a := i * TAU / 8.0
		parts.append([Vector3(0.14, 0.025, 0.025), Vector3(-0.42 + cos(a) * 0.17, 1.2 + sin(a) * 0.15, -1.32 - sin(a) * 0.06), "black", Vector3(0, 0, a + PI / 2.0)])
	var body := MeshInstance3D.new()
	body.mesh = Look.prop("van", parts)
	root.add_child(body)
	return root


func _build_ride() -> void:
	ride = Node3D.new()
	add_child(ride)
	ride.position = RIDE
	ride.visible = false
	var car := _build_van()
	ride.add_child(car)
	car.name = "Van"
	_wiper = Node3D.new()
	car.add_child(_wiper)
	_wiper.position = Vector3(-0.1, 1.24, -2.0)
	var blade := MeshInstance3D.new()
	blade.mesh = Look.prop("wiper", [[Vector3(0.02, 0.62, 0.015), Vector3(0, 0.31, 0), "black"]])
	_wiper.add_child(blade)
	for part in [[Vector3(60, 0.1, 160), Vector3(0, -0.1, -50), "seat"], [Vector3(5.4, 0.1, 160), Vector3(0, -0.03, -50), "road"]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		m.mesh = bm
		m.material_override = Look.skin(part[2])
		ride.add_child(m)
		m.position = part[1]
	for i in 44:                                      # лес летит навстречу
		var t := MeshInstance3D.new()
		t.mesh = Look.model(["pine_a", "pine_b", "pine_c", "dead"][i % 4])
		ride.add_child(t)
		var side := -1.0 if i % 2 else 1.0
		t.position = Vector3(side * (4.4 + fposmod(i * 2.7, 9.0)), 0, -i * 2.2 + 8.0)
		t.rotation.y = i * 1.7
		_trunks.append(t)
	for x in [-0.65, 0.65]:
		var lamp := SpotLight3D.new()
		lamp.light_color = Color(1.0, 0.86, 0.62)
		lamp.light_energy = 34.0
		lamp.spot_range = 46.0
		lamp.spot_angle = 30.0
		lamp.spot_attenuation = 0.8
		lamp.shadow_enabled = x > 0.0
		ride.add_child(lamp)
		lamp.position = Vector3(x, 0.85, -2.15)
		lamp.rotation.x = -0.05
	var dash := OmniLight3D.new()                     # приборы подсвечивают лица
	dash.light_color = Color(1.0, 0.72, 0.45)
	dash.light_energy = 0.32
	dash.omni_range = 2.4
	ride.add_child(dash)
	dash.position = Vector3(0, 1.32, -1.3)
	var drops := GPUParticles3D.new()
	drops.amount = 700
	drops.lifetime = 0.7
	drops.visibility_aabb = AABB(Vector3(-9, -5, -16), Vector3(18, 12, 22))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8, 0.5, 9)
	pm.direction = Vector3(0, -1, 0.75)
	pm.spread = 2.0
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3.ZERO
	drops.process_material = pm
	var drop := BoxMesh.new()
	drop.size = Vector3(0.008, 0.36, 0.008)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.7, 0.78, 0.85, 0.35)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = dm
	drops.draw_pass_1 = drop
	ride.add_child(drops)
	drops.position = Vector3(0, 6.0, -9)
	drops.emitting = false
	drops.name = "Rain"


func start_ride() -> void:
	riding = true
	ride.visible = true
	ride.get_node("Rain").emitting = true
	for s in [["engine", -15.0], ["rain", -21.0]]:
		var a := _loop(s[0])
		a.volume_db = s[1]
		a.add_to_group("ride_sound")


func stop_ride() -> void:
	riding = false
	ride.visible = false
	ride.get_node("Rain").emitting = false
	for a in get_tree().get_nodes_in_group("ride_sound"):
		a.queue_free()


func _ride_step(delta: float) -> void:
	for t in _trunks:
		t.position.z += 13.0 * delta
		if t.position.z > 10.0:
			t.position.z -= _trunks.size() * 2.2
	var now := Time.get_ticks_msec() / 1000.0
	_wiper.rotation.z = 0.75 * sin(now * 3.4)
	ride.get_node("Van").position.y = 0.012 * sin(now * 11.0) + 0.01 * sin(now * 17.3)


func seat(i: int) -> Vector3:
	return RIDE + SEATS[i % SEATS.size()]


## Гром на пару секунд глушит всё, что слышит монстр.
var thunder_left := 0.0


## Пол: железо в цехах, доски в рубке, плитка и бетон в комнатах, грязь во дворе, хвоя в лесу.
func step_kind(pos: Vector3) -> String:
	if cage and cage.visible and absf(pos.x - Station.LIFT.x) < Station.LIFT_HALF and absf(pos.z - Station.LIFT.z) < Station.LIFT_HALF:
		return "step_metal"
	match Station.place_at(pos):
		"Буровой корпус", "Котельная": return "step_metal"
		"Радиорубка": return "step_wood"
		"Двор станции": return "step_mud"
		"Лес": return "step_leaf"
	return "step_stone"


func quieted() -> float:
	return 0.35 if thunder_left > 0.0 else 1.0
