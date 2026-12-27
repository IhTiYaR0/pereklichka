extends Node3D
## Лужи двора. Вторая камера снимает двор из-под воды, эта картинка и есть отражение.
## Ещё здесь круги от шагов тех, кто идёт по воде. Сама вода рисуется в land.gdshader.

const LEVEL := -0.15             # высота воды, м
const APART := 1 << 18           # слой того, что в отражение не попадает: земля, дождь, трава, туман

const ONLY := 1 << 20            # слой света, который видит только отражение

var world: Node3D
var land: ShaderMaterial
var detail := 0.5                # доля от размера экрана, 0 выключено. См. graphics.gd
var _view: SubViewport
var _eye: Camera3D
var _env: Environment
var _sun: DirectionalLight3D     # свет неба без теней: в ряби их не видно, а стоят они дорого
var _treads: Array[Vector4] = []
var _next := 0
var _was := {}                   # где игрок был на прошлом круге
var _sorted := false
var _seen := 0.0                 # отражение проявляется плавно


func build(world_: Node3D, mat: ShaderMaterial) -> void:
	world = world_
	land = mat
	process_priority = 1000          # после игрока: отражение не должно отставать от взгляда
	_treads.resize(8)
	_treads.fill(Vector4.ZERO)
	land.set_shader_parameter("level", LEVEL)
	land.set_shader_parameter("treads", _treads)
	if DisplayServer.get_name() == "headless":
		return
	_view = SubViewport.new()
	_view.size = Vector2i(64, 64)
	_view.use_hdr_2d = true              # огни ярче белого должны остаться яркими
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.gui_disable_input = true
	add_child(_view)
	_env = Environment.new()
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_eye = Camera3D.new()
	_eye.environment = _env
	_eye.cull_mask = 0xFFFFF & ~APART & ~2 & ~4 | ONLY
	_view.add_child(_eye)
	_sun = DirectionalLight3D.new()
	_sun.layers = ONLY
	_sun.light_specular = 0.0
	add_child(_sun)
	world._sun.layers = APART
	land.set_shader_parameter("mirror", _view.get_texture())


## Что в отражение не идёт. Земля обязательно: камера стоит под ней.
func _sort() -> void:
	_sorted = true
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		if n is GPUParticles3D or n == world._mist or n is MultiMeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			n.layers = APART
		elif n is MeshInstance3D and n.layers == 1:
			var box: AABB = n.global_transform * n.get_aabb()
			if box.end.y < 0.0 or box.size.length() > 1000.0 or n.material_override == land:
				n.layers = APART


func _process(delta: float) -> void:
	_walk(delta)
	if not _view:
		return
	var cam := get_viewport().get_camera_3d()
	var on: bool = detail > 0.0 and cam != null and not world.riding and _open(cam.global_position) and cam.global_position.y > LEVEL + 0.1
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_seen = move_toward(_seen, 1.0 if on and _sorted else 0.0, delta * 3.0)
	land.set_shader_parameter("mirror_on", _seen)
	if not on:
		return
	if not _sorted:
		_sort()
	var want := Vector2i(Vector2(get_viewport().get_visible_rect().size) * detail)
	if get_viewport() is Window:
		want = Vector2i(Vector2((get_viewport() as Window).size) * detail)
	if _view.size != want and want.x > 8 and want.y > 8:
		_view.size = want
	# Зеркало: всё вниз головой относительно воды. Картинка выходит перевёрнутой, шейдер это знает
	var t := cam.global_transform
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	_eye.global_transform = Transform3D(Basis(flip.call(t.basis.x), -flip.call(t.basis.y), flip.call(t.basis.z)), Vector3(t.origin.x, 2.0 * LEVEL - t.origin.y, t.origin.z))
	_eye.fov = cam.fov
	_eye.keep_aspect = cam.keep_aspect
	_eye.near = 0.1
	_eye.far = 70.0
	_eye.h_offset = cam.h_offset
	_eye.v_offset = -cam.v_offset
	var s: DirectionalLight3D = world._sun
	_sun.visible = s.visible
	_sun.light_color = s.light_color
	_sun.light_energy = s.light_energy
	_sun.global_transform = s.global_transform
	var e: Environment = world._env
	for k in ["background_mode", "background_color", "sky", "ambient_light_source", "ambient_light_color", "ambient_light_energy", "reflected_light_source", "fog_enabled", "fog_light_color", "fog_density", "fog_sky_affect"]:
		if _env.get(k) != e.get(k):
			_env.set(k, e.get(k))


## На улице или у самого выхода. В глубине комнат луж не видно, там отражение не снимаем.
func _open(at: Vector3) -> bool:
	for r: Rect2 in world.Station.PLACES.values():
		if r.grow(-minf(2.6, minf(r.size.x, r.size.y) * 0.5)).has_point(Vector2(at.x, at.z)):
			return false
	return true


## Круги расходятся из-под ног каждые полметра пути по воде.
func _walk(delta: float) -> void:
	var live := false
	for i in _treads.size():
		if _treads[i].w > 0.0:
			live = true
			_treads[i].z += delta
			if _treads[i].z > 2.6:
				_treads[i].w = 0.0
	if world.main and not world.riding:
		for id in world.main.players:
			var at: Vector3 = world.main.players[id].global_position
			var old: Vector3 = _was.get(id, at)
			var gone := Vector2(at.x - old.x, at.z - old.z).length()
			if gone > 3.0 or not _was.has(id):
				_was[id] = at
			elif gone > 0.5:
				_was[id] = at
				if at.y < 0.6 and world.height(at.x, at.z) < LEVEL + 0.02:
					_treads[_next] = Vector4(at.x, at.z, 0.0, 1.0)
					_next = (_next + 1) % _treads.size()
					live = true
	if live:
		land.set_shader_parameter("treads", _treads)
