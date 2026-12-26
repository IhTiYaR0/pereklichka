extends Node3D
## Тело «Подражателя»: модель, движения и материал. Решений не принимает,
## только показывает то, что велел monster.gd. Собирается в blender/monster_rig.py.

enum Pose { IDLE, WALK, RUN, LISTEN, GRAB }

const FILE := "res://assets/monster/monster.glb"
const WALK_SPEED := 1.4       # с такой скоростью ноги не скользят
const RUN_SPEED := 4.3
const HEAD_HEIGHT := 2.15

var pose := -1
var _anim: AnimationPlayer
var _materials: Array[ShaderMaterial] = []

static var _doc: GLTFDocument
static var _state: GLTFState


## Файл читаем напрямую, чтобы у друзей всё работало без подготовки проекта.
static func _load_scene() -> Node3D:
	if not _state:
		_doc = GLTFDocument.new()
		_state = GLTFState.new()
		if _doc.append_from_file(FILE, _state) != OK:
			push_error("Нет модели монстра: папка игры скопирована не целиком")
	return _doc.generate_scene(_state)


func _ready() -> void:
	var model := _load_scene()
	if not model:
		return
	model.rotation.y = PI          # модель смотрит на +Z, а игра считает вперёд -Z
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 2.0
		for i in mesh.mesh.get_surface_count():
			var m := ShaderMaterial.new()
			m.shader = preload("res://shaders/monster.gdshader")
			m.set_shader_parameter("tex", (mesh.mesh.surface_get_material(i) as BaseMaterial3D).albedo_texture)
			mesh.set_surface_override_material(i, m)
			_materials.append(m)
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["idle", "walk", "run"]:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	show_pose(Pose.IDLE, 0.0)


func wave_materials() -> Array[ShaderMaterial]:
	return _materials


func show_pose(new_pose: int, speed: float) -> void:
	if not _anim:
		return
	var changed := new_pose != pose
	pose = new_pose
	match pose:
		Pose.IDLE:
			if changed:
				_anim.play("idle", 0.35)
		Pose.WALK:
			_anim.play("walk", 0.3, maxf(0.5, speed / WALK_SPEED))
		Pose.RUN:
			_anim.play("run", 0.18, maxf(0.6, speed / RUN_SPEED))
		Pose.LISTEN:
			if changed:              # сразу к месту, где голова рывком наклоняется на звук
				_anim.play("idle", 0.12)
				_anim.seek(1.08, true)
		Pose.GRAB:
			if changed:
				_anim.play("grab", 0.1)
