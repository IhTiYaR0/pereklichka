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
const MODEL_SKINS := {       # материалы внутри моделей из Blender: имя: [текстура, шероховатость, металл]
	"bark": ["bark", 0.95, 0.0], "wood": ["wood", 0.9, 0.0], "rock": ["rock", 0.85, 0.0],
	"metal": ["metal", 0.7, 0.25], "cloth": ["cloth", 0.95, 0.0],
}
const PLAIN := {
	"glass": [Color(0.09, 0.11, 0.11), 0.25, 0.0], "rubber": [Color(0.045, 0.043, 0.04), 0.9, 0.0],
	"black": [Color(0.05, 0.05, 0.055), 0.6, 0.0], "paper": [Color(0.8, 0.76, 0.64), 0.95, 0.0],
	"cover": [Color(0.14, 0.24, 0.36), 0.8, 0.0], "wool": [Color(0.5, 0.13, 0.11), 1.0, 0.0], "tin": [Color(0.62, 0.63, 0.6), 0.45, 0.5],
}
const LEAVES := {"needles": 0.05, "fern": 0.035, "grass": 0.05}     # имя: сила ветра

static var _cache := {}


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
	var m := StandardMaterial3D.new()
	if PLAIN.has(name):
		_plain(m, name)
	else:
		var s: Array = SKINS[name]
		_textured(m, s[0], s[2], s[3])
		m.albedo_color = s[1]
		m.uv1_triplanar = true
		m.uv1_world_triplanar = not moving
		m.uv1_triplanar_sharpness = 8.0
		m.uv1_scale = Vector3.ONE / s[4]
	_cache[key] = m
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


## Вещь из коробок одной моделью. parts: [размер, место, чем обтянуть, поворот (не обязательно)]
static func prop(id: String, parts: Array) -> Mesh:
	var key := "prop:" + id
	if _cache.has(key):
		return _cache[key]
	var tools := {}
	for p in parts:
		if not tools.has(p[2]):
			tools[p[2]] = SurfaceTool.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var turn := Basis.from_euler(p[3] if p.size() > 3 else Vector3.ZERO)
		(tools[p[2]] as SurfaceTool).append_from(bm, 0, Transform3D(turn, p[1]))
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
