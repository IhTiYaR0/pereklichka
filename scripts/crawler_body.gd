extends Node3D
## Тело ползуна. Лапы переставляет само: по две накрест, каждая ищет опору. Работает на полу, стене и потолке.
## Решений не принимает. Лепится в blender/make_creatures.py.

const FILE := "res://assets/creatures.glb"
const LIMBS := [["armL", "foreL", "handL"], ["legR", "shinR", "footR"], ["armR", "foreR", "handR"], ["legL", "shinL", "footL"]]

var watch := Vector3.INF       # куда повёрнута голова, в мире
var low := 0.0                 # прижался к полу, 0..1
var skel: Skeleton3D
var material: ShaderMaterial
var _feet: Array[Dictionary] = []
var _last := Vector3.INF
var _vel := Vector3.ZERO
var _look := Vector2.ZERO
var _look_to := Vector2.ZERO
var _twitch := 0.0
var _low := 0.0
var _time := randf() * 10.0

static var _doc: GLTFDocument
static var _state: GLTFState
static var _bone := {}
static var _hollow: Mesh


static func _load_scene() -> Node3D:
	if not _state:
		_doc = GLTFDocument.new()
		_state = GLTFState.new()
		if _doc.append_from_file(FILE, _state) != OK:
			push_error("Нет моделей чудовищ: папка игры скопирована не целиком")
	return _doc.generate_scene(_state)


static func flesh() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/flesh.gdshader")
	return m


## Голова с провалом вместо лица. Её надевает фантом.
static func hollow() -> MeshInstance3D:
	if not _hollow:
		var all := _load_scene()
		_hollow = (all.find_child("hollow*", true, false) as MeshInstance3D).mesh
		all.free()
	var m := MeshInstance3D.new()
	m.mesh = _hollow
	m.material_override = flesh()
	return m


func _ready() -> void:
	var all := _load_scene()
	var extra := all.find_child("hollow*", true, false)
	if extra:
		extra.free()
	add_child(all)
	material = flesh()
	for mesh: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material
		mesh.extra_cull_margin = 1.5
	skel = all.find_children("*", "Skeleton3D", true, false)[0]
	if _bone.is_empty():
		for b in skel.get_bone_count():
			_bone[skel.get_bone_name(b).replace(".", "").replace("_", "")] = b
	for l in LIMBS:
		_feet.append({"home": skel.get_bone_global_rest(_bone[l[2]]).origin, "at": Vector3.INF, "from": Vector3.ZERO, "to": Vector3.ZERO, "k": 1.0})


func wave_materials() -> Array[ShaderMaterial]:
	return [material]


func face() -> Vector3:
	var h := skel.get_bone_global_pose(_bone.head)
	return skel.global_transform * (h.origin + h.basis.y.normalized() * 0.15)


func speed() -> float:
	return _vel.length()


func _process(delta: float) -> void:
	if not skel or delta <= 0.0 or not is_visible_in_tree():
		_last = Vector3.INF
		return
	_time += delta
	if _last == Vector3.INF or _last.distance_to(global_position) > 3.0:      # появился: лапы сразу на местах
		_last = global_position
		for f in _feet:
			f.at = _ground(global_transform * (f.home * Vector3(1, 0, 1)))
			f.k = 1.0
	_vel = _vel.lerp((global_position - _last) / delta, minf(1.0, delta * 14.0))
	_last = global_position
	var pace := _vel.length()
	_low = lerpf(_low, low, minf(1.0, delta * 7.0))
	var up := global_transform.basis.y.normalized()
	# Лапы: накрест, следующая пара ждёт предыдущую
	var busy := [_feet[0].k < 1.0 or _feet[1].k < 1.0, _feet[2].k < 1.0 or _feet[3].k < 1.0]
	for i in 4:
		var f: Dictionary = _feet[i]
		var home: Vector3 = f.home * Vector3(1.0 + 0.12 * _low, 0, 1.0)
		var want := global_transform * home + _vel * 0.13
		if f.k < 1.0:
			f.k = minf(1.0, f.k + delta / clampf(0.24 - pace * 0.026, 0.085, 0.24))
			f.to = f.to.lerp(want - up * up.dot(want - f.to), minf(1.0, delta * 10.0))
			f.at = f.from.lerp(f.to, smoothstep(0.0, 1.0, f.k)) + up * sin(f.k * PI) * 0.17
		elif not busy[1 - i / 2] and f.at.distance_to(want) > (0.16 if pace < 0.3 else 0.30):
			f.from = f.at
			f.to = _ground(want)
			f.k = 0.0
	# Туловище: ходит вверх-вниз и ломано дёргается
	var sway := sin(_time * 1.7) * 0.012 + sin(_time * 5.1) * 0.004
	var drop := Vector3(sin(_time * 1.1) * 0.012, sway - 0.17 * _low - 0.03 * clampf(pace / 5.0, 0.0, 1.0), 0)
	for b in ["hip", "chest", "neck"]:
		skel.set_bone_pose_rotation(_bone[b], skel.get_bone_rest(_bone[b]).basis.get_rotation_quaternion())
	skel.set_bone_pose_position(_bone.hip, skel.get_bone_rest(_bone.hip).origin + drop)
	_head(delta)
	for i in 4:
		_reach(LIMBS[i], _feet[i], up)


## Голова следит рывками, как птица.
func _head(delta: float) -> void:
	_twitch -= delta
	if _twitch <= 0.0:
		_twitch = randf_range(0.10, 0.75)
		_look_to = Vector2(randf_range(-0.35, 0.35), randf_range(-0.25, 0.25))
		if watch != Vector3.INF:
			var d := (global_transform.affine_inverse() * watch - Vector3(0, 0.6, -0.5)).normalized()
			_look_to = Vector2(clampf(atan2(-d.x, -d.z), -1.3, 1.3), clampf(asin(clampf(d.y, -1.0, 1.0)), -0.7, 0.8)) + _look_to * 0.25
	_look = _look.lerp(_look_to, 1.0 - exp(-26.0 * delta))
	for part in [["neck", 0.45], ["head", 0.55]]:
		var b: int = _bone[part[0]]
		var now := skel.get_bone_global_pose(skel.get_bone_parent(b)) * skel.get_bone_rest(b)
		var turn := Basis(Vector3.UP, _look.x * part[1]) * Basis(Vector3.RIGHT, _look.y * part[1]) * Basis(Vector3.FORWARD, sin(_time * 0.8) * 0.16 * part[1])
		skel.set_bone_global_pose(b, Transform3D(turn * now.basis, now.origin))


func _reach(names: Array, f: Dictionary, up: Vector3) -> void:
	var ids := [_bone[names[0]], _bone[names[1]], _bone[names[2]]]
	var rest := ids.map(func(b): return skel.get_bone_global_rest(b))
	var a: Vector3 = (skel.get_bone_global_pose(skel.get_bone_parent(ids[0])) * skel.get_bone_rest(ids[0])).origin
	var to: Vector3 = skel.global_transform.affine_inverse() * (f.at + up * f.home.y * global_transform.basis.y.length())
	var l1: float = rest[0].origin.distance_to(rest[1].origin)
	var l2: float = rest[1].origin.distance_to(rest[2].origin)
	var d := to - a
	var far := clampf(d.length(), 0.12, (l1 + l2) * 0.995)
	d = d.normalized()
	var pole: Vector3 = rest[1].origin - (rest[0].origin + rest[2].origin) * 0.5 + Vector3.UP * 0.2
	pole = (pole - d * pole.dot(d)).normalized()
	var x := (l1 * l1 + far * far - l2 * l2) / (2.0 * far)
	var knee := a + d * x + pole * sqrt(maxf(0.0, l1 * l1 - x * x))
	var hand := a + d * far
	skel.set_bone_global_pose(ids[0], Transform3D(_arc(rest[1].origin - rest[0].origin, knee - a) * rest[0].basis, a))
	skel.set_bone_global_pose(ids[1], Transform3D(_arc(rest[2].origin - rest[1].origin, hand - knee) * rest[1].basis, knee))
	var bend := Basis(Vector3.RIGHT, -sin(f.k * PI) * 0.7) if f.k < 1.0 else Basis.IDENTITY
	skel.set_bone_global_pose(ids[2], Transform3D(bend * rest[2].basis, hand))


static func _arc(from: Vector3, to: Vector3) -> Basis:
	from = from.normalized()
	to = to.normalized()
	return Basis(Quaternion(from, to)) if from.dot(to) > -0.999 else Basis.IDENTITY


## Опора под лапой: пол, ступенька, стена или потолок.
func _ground(at: Vector3) -> Vector3:
	var up := global_transform.basis.y.normalized()
	var mid := global_position + up * 0.55         # за стеной опоры нет: лапа упирается в саму стену
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mid, at + up * 0.4, 1))
	if wall:
		return wall.position + wall.normal * 0.03
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + up * 0.6, at - up * 0.7, 1))
	return hit.position if hit else at
