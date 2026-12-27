extends RefCounted
## Краски и модели мира. Файлы читаем напрямую, поэтому друзьям ничего готовить не надо.

const TEX := "res://assets/textures/"
# Чем обтянуть: [текстура, оттенок, шероховатость, металл, метров на повтор]
const SKINS := {
	"wood": ["wood", Color(0.78, 0.68, 0.58), 0.9, 0.0, 2.2],
	"floor": ["wood", Color(0.5, 0.44, 0.38), 0.85, 0.0, 1.9],
	"paint": ["plaster", Color(0.88, 0.9, 0.86), 0.85, 0.0, 2.0],
	"brick": ["brick", Color(0.85, 0.82, 0.8), 0.95, 0.0, 1.5],
	"felt": ["felt", Color(0.9, 0.9, 0.9), 0.95, 0.0, 3.0],
	"iron": ["metal", Color(0.75, 0.78, 0.78), 0.65, 0.3, 1.6],
	"sheet": ["cloth", Color(1.45, 1.6, 2.1), 0.95, 0.0, 1.2],
	"blanket": ["cloth", Color(0.62, 0.55, 0.5), 0.95, 0.0, 0.9],
	"bark": ["bark", Color.WHITE, 0.95, 0.0, 2.0],
	"stone": ["rock", Color(0.8, 0.8, 0.8), 0.9, 0.0, 1.8],
}
# Подробные поверхности: [картинка, метров на повтор, оттенок, покраска до высоты, грязь, мох]
const SURFACES := {
	"paint": ["panel", 4.0, Color(1, 1, 1), 0.0, 1.0, 0.25], "panel": ["panel", 4.0, Color(1, 1, 1), 0.0, 1.0, 0.25],
	"corr": ["corrugated", 4.0, Color(0.92, 0.94, 0.95), 0.0, 0.8, 0.1], "corr_in": ["corrugated", 4.0, Color(0.7, 0.72, 0.72), 0.0, 1.0, 0.0],
	"concrete": ["concrete", 4.6, Color(1, 1, 1), 0.0, 1.0, 0.7], "slab": ["concrete", 4.6, Color(0.8, 0.79, 0.77), 0.0, 1.0, 0.15],
	"plaster": ["concrete", 3.2, Color(1.25, 1.24, 1.16), 1.5, 0.9, 0.0], "hall": ["concrete", 5.2, Color(0.95, 0.95, 0.93), 2.2, 1.0, 0.0],
	"brick": ["masonry", 3.0, Color(1, 1, 1), 0.0, 0.9, 0.35], "masonry": ["masonry", 3.0, Color(1, 1, 1), 0.0, 0.9, 0.35],
	"tile": ["tiles", 2.3, Color(1, 1, 1), 0.0, 1.1, 0.0], "tread": ["treadplate", 2.4, Color(1, 1, 1), 0.0, 1.0, 0.0],
	"wood": ["boards", 2.2, Color(1, 1, 1), 0.0, 0.6, 0.0], "floor": ["boards", 2.0, Color(0.72, 0.68, 0.64), 0.0, 1.0, 0.0], "boards": ["boards", 2.2, Color(1, 1, 1), 0.0, 0.6, 0.0],
	"iron": ["rustmetal", 3.0, Color(0.8, 0.82, 0.84), 0.0, 0.7, 0.0], "rust": ["rustmetal", 3.4, Color(0.8, 0.8, 0.8), 0.0, 0.7, 0.0],
}
const MODEL_SKINS := {       # материалы внутри моделей из Blender: имя: [текстура, шероховатость, металл]
	"bark": ["bark", 0.95, 0.0], "wood": ["wood", 0.9, 0.0], "rock": ["rock", 0.85, 0.0],
	"metal": ["metal", 0.7, 0.25], "cloth": ["cloth", 0.95, 0.0],
}
const PLAIN := {
	"glass": [Color(0.09, 0.11, 0.11), 0.25, 0.0], "rubber": [Color(0.045, 0.043, 0.04), 0.9, 0.0],
	"black": [Color(0.05, 0.05, 0.055), 0.6, 0.0], "pane": [Color(0.055, 0.07, 0.072), 0.12, 0.0], "bottle": [Color(0.035, 0.075, 0.045), 0.1, 0.0], "paper": [Color(0.8, 0.76, 0.64), 0.95, 0.0],
	"cover": [Color(0.14, 0.24, 0.36), 0.8, 0.0], "wool": [Color(0.5, 0.13, 0.11), 1.0, 0.0], "tin": [Color(0.62, 0.63, 0.6), 0.45, 0.5], "oilcoat": [Color(0.62, 0.46, 0.08), 0.55, 0.0],
	"sheet": [Color(0.40, 0.375, 0.31), 0.95, 0.0], "blanket": [Color(0.155, 0.10, 0.065), 0.95, 0.0], "dial": [Color(0.55, 0.50, 0.36), 0.6, 0.0], "ink": [Color(0.02, 0.02, 0.02), 0.7, 0.0], "brass": [Color(0.42, 0.29, 0.10), 0.35, 0.6], "oilskin": [Color(0.21, 0.145, 0.04), 0.4, 0.0],
	"red": [Color(0.27, 0.045, 0.035), 0.65, 0.1], "lampgreen": [Color(0.06, 0.34, 0.10), 0.5, 0.0], "van": [Color(0.2, 0.22, 0.215), 0.6, 0.1], "seat": [Color(0.13, 0.12, 0.11), 0.85, 0.0], "road": [Color(0.075, 0.075, 0.08), 0.6, 0.0],
}
# Из чего гладкие вещи на самом деле, см. worn.gdshader
const WORN := {"glass": 4, "pane": 4, "bottle": 4, "rubber": 3, "ink": 3, "road": 3, "paper": 2, "dial": 3, "cover": 6, "seat": 6, "wool": 1, "sheet": 1, "blanket": 1, "tin": 5, "brass": 5, "oilskin": 7}
const LEAVES := {"needles": 0.05, "fern": 0.035, "grass": 0.05}     # имя: сила ветра

static var _cache := {}
static var raining := false          # идёт дождь: всё, что не под крышей, мокрое


## Включить или убрать мокроту на всех поверхностях сразу.
static func soak(on: bool) -> void:
	raining = on
	for m in _cache.values():
		if m is ShaderMaterial:
			_wet(m)


static func _wet(m: ShaderMaterial) -> void:
	if m.shader.resource_path.get_file() in ["surface.gdshader", "worn.gdshader"]:
		m.set_shader_parameter("rain", 1.0 if raining else 0.0)
		m.set_shader_parameter("roofs", _roofs())


## Карта крыш: белое под крышей. Сто метров в каждую сторону.
static func _roofs() -> Texture2D:
	if not _cache.has("roofs"):
		var img := Image.create(1000, 1000, false, Image.FORMAT_R8)
		var all: Array = load("res://scripts/station.gd").PLACES.values() + [Rect2(-13, 44, 4.4, 4.0)]
		for r: Rect2 in all:
			img.fill_rect(Rect2i(Vector2i((r.position + Vector2(100, 100)) * 5.0), Vector2i(r.size * 5.0)), Color.WHITE)
		_cache["roofs"] = ImageTexture.create_from_image(img)
	return _cache["roofs"]


## Картинка с диска. Второй раз берётся из памяти.
static func texture(file: String) -> Texture2D:
	if not _cache.has(file):
		var img := Image.new()
		for ext in [".jpg", ".png"]:
			if FileAccess.file_exists(TEX + file + ext):
				img = Image.load_from_file(TEX + file + ext)
				break
		if img.is_empty():
			push_error("Нет картинки %s: папка игры скопирована не целиком" % file)
			img = Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.generate_mipmaps()
		_cache[file] = ImageTexture.create_from_image(img)
	return _cache[file]


## Обтягивает любую коробку. moving: вещь двигается или наклонена, рисунок едет вместе с ней.
static func skin(name: String, moving := false) -> Material:
	var key := "skin:%s:%s" % [name, moving]
	if _cache.has(key):
		return _cache[key]
	if SURFACES.has(name):
		_cache[key] = _surface(name, moving)
		return _cache[key]
	if PLAIN.has(name):
		_cache[key] = worn(PLAIN[name][0], PLAIN[name][1], PLAIN[name][2], WORN.get(name, 0), moving)
		return _cache[key]
	var m := StandardMaterial3D.new()
	var s: Array = SKINS[name]
	_textured(m, s[0], s[2], s[3])
	m.albedo_color = s[1]
	m.uv1_triplanar = true
	m.uv1_world_triplanar = not moving
	m.uv1_triplanar_sharpness = 8.0
	m.uv1_scale = Vector3.ONE / s[4]
	_cache[key] = m
	return m


static func worn(color: Color, rough: float, metal: float, kind: int, moving := true, age := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/worn.gdshader")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("age", age)
	m.set_shader_parameter("local", 1.0 if moving else 0.0)
	_wet(m)
	return m


static func _surface(name: String, moving: bool) -> ShaderMaterial:
	var s: Array = SURFACES[name]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/surface.gdshader")
	m.set_shader_parameter("tex", detail(s[0]))
	m.set_shader_parameter("tex_n", detail(s[0] + "_n"))
	m.set_shader_parameter("tex_r", detail(s[0] + "_r"))
	m.set_shader_parameter("size", s[1])
	m.set_shader_parameter("tint", s[2])
	m.set_shader_parameter("band", s[3])
	m.set_shader_parameter("grime", s[4] * (0.5 if moving else 1.0))
	m.set_shader_parameter("moss", 0.0 if moving else s[5])
	m.set_shader_parameter("local", 1.0 if moving else 0.0)
	_wet(m)
	return m


## Большие картинки поверхностей. В памяти видеокарты лежат сжатыми.
static func detail(file: String) -> Texture2D:
	var key := "detail:" + file
	if not _cache.has(key):
		var path := "res://assets/surfaces/%s.jpg" % file
		var img: Image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		if not img:
			push_error("Нет картинки %s: папка игры скопирована не целиком" % file)
			img = Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.generate_mipmaps()
		if DisplayServer.get_name() != "headless":
			img.compress(Image.COMPRESS_S3TC)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


static func land(mask: Texture2D, size: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/land.gdshader")
	for t in [["mud", detail("mud")], ["mud_n", detail("mud_n")], ["mud_r", detail("mud_r")], ["rock", detail("cliff")], ["rock_n", detail("cliff_n")], ["leaf", texture("ground")], ["leaf_n", texture("ground_n")], ["moss", texture("moss")], ["mask", mask]]:
		m.set_shader_parameter(t[0], t[1])
	m.set_shader_parameter("size", size)
	return m


static func _textured(m: StandardMaterial3D, file: String, rough: float, metal: float) -> void:
	m.albedo_texture = texture(file)
	m.normal_enabled = true
	m.normal_texture = texture(file + "_n")
	m.normal_scale = 1.2
	m.roughness = rough
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func _plain(m: StandardMaterial3D, name: String) -> void:
	m.albedo_color = PLAIN[name][0]
	m.roughness = PLAIN[name][1]
	m.metallic = PLAIN[name][2]


static func _model_material(name: String) -> Material:
	var key := "model:" + name
	if _cache.has(key):
		return _cache[key]
	if LEAVES.has(name):
		var f := ShaderMaterial.new()
		f.shader = preload("res://shaders/foliage.gdshader")
		f.set_shader_parameter("tex", texture(name))
		f.set_shader_parameter("wind", LEAVES[name])
		f.set_shader_parameter("up_normal", 0.45 if name == "needles" else 0.8)
		_cache[key] = f
		return f
	var m := StandardMaterial3D.new()
	if MODEL_SKINS.has(name):
		_textured(m, MODEL_SKINS[name][0], MODEL_SKINS[name][1], MODEL_SKINS[name][2])
		m.vertex_color_use_as_albedo = true
	elif PLAIN.has(name):
		_plain(m, name)
	_cache[key] = m
	return m


## Модель из Blender с нашими материалами.
static func model(name: String) -> Mesh:
	var key := "mesh:" + name
	if not _cache.has(key):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file("res://assets/models/%s.glb" % name, state) != OK:
			push_error("Нет модели %s: папка игры скопирована не целиком" % name)
			return BoxMesh.new()
		var scene := doc.generate_scene(state)
		var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _model_material(mesh.surface_get_material(i).resource_name))
		_cache[key] = mesh
		scene.free()
	return _cache[key]


## Вещь из коробок и труб одной моделью. parts: [размер, место, чем обтянуть, поворот, "круглое"]
static func prop(id: String, parts: Array) -> Mesh:
	var key := "prop:" + id
	if _cache.has(key):
		return _cache[key]
	var tools := {}
	for p in parts:
		if not tools.has(p[2]):
			tools[p[2]] = SurfaceTool.new()
		var shape: PrimitiveMesh
		if p.size() > 4:                          # пятым словом: круглое. Размер: радиус, высота, верхний радиус
			var c := CylinderMesh.new()
			c.bottom_radius = p[0].x
			c.top_radius = p[0].z
			c.height = p[0].y
			c.radial_segments = clampi(int(16 + p[0].x * 12.0), 16, 48)
			c.rings = 0
			shape = c
		else:
			var bm := BoxMesh.new()
			bm.size = p[0]
			shape = bm
		var turn := Basis.from_euler(p[3] if p.size() > 3 else Vector3.ZERO)
		(tools[p[2]] as SurfaceTool).append_from(shape, 0, Transform3D(turn, p[1]))
	var mesh := ArrayMesh.new()
	for s: String in tools:
		(tools[s] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, skin(s, true))
	_cache[key] = mesh
	return mesh


static func ground(mask: Texture2D, size: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	for t in {"leaf": "ground", "moss": "moss", "dirt": "dirt"}.keys():
		var file: String = {"leaf": "ground", "moss": "moss", "dirt": "dirt"}[t]
		m.set_shader_parameter(t, texture(file))
		m.set_shader_parameter(t + "_n", texture(file + "_n"))
	m.set_shader_parameter("mask", mask)
	m.set_shader_parameter("size", size)
	return m
