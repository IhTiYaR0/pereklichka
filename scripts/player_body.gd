extends Node3D
## Тело игрока: модель, куртка нужного цвета и движения. Решений не принимает.
## Собирается в blender/player_clean.py и blender/player_rig.py.

const DIR := "res://assets/player/"
# С какой скоростью ноги не скользят, м/с
const WALK := 3.2
const RUN := 5.7
const SNEAK := 1.5

var color := Color.WHITE
var pose := ""
var _anim: AnimationPlayer

static var _doc: GLTFDocument
static var _state: GLTFState
static var _tex := {}


static func _load_scene() -> Node3D:
	if not _state:
		_doc = GLTFDocument.new()
		_state = GLTFState.new()
		if _doc.append_from_file(DIR + "player.glb", _state) != OK:
			push_error("Нет модели игрока: папка игры скопирована не целиком")
	return _doc.generate_scene(_state)


static func _texture(file: String) -> Texture2D:
	if not _tex.has(file):
		var img := Image.load_from_file(DIR + file)
		img.generate_mipmaps()
		_tex[file] = ImageTexture.create_from_image(img)
	return _tex[file]


func _ready() -> void:
	var model := _load_scene()
	if not model:
		return
	model.rotation.y = PI          # модель смотрит на +Z, а игра считает вперёд -Z
	add_child(model)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/player.gdshader")
	m.set_shader_parameter("tex", _texture("player.jpg"))
	m.set_shader_parameter("mask", _texture("player_mask.jpg"))
	m.set_shader_parameter("jacket", color)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 1.0
		mesh.material_override = m
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in _anim.get_animation_list():
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	show_pose("idle")


func show_pose(new_pose: String, speed := 1.0) -> void:
	if not _anim:
		return
	if new_pose != pose:
		pose = new_pose
		_anim.play(pose, 0.12 if pose in ["jump", "grabbed"] else 0.22)
	_anim.speed_scale = speed


## Обычное движение. speed меньше нуля: пятится.
func move(speed: float, crouch: bool, air: bool) -> void:
	var v := absf(speed)
	var way := signf(speed)
	if air:
		show_pose("jump")
	elif crouch:
		show_pose("sneak" if v > 0.3 else "crouch", way * clampf(v / SNEAK, 0.5, 1.6) if v > 0.3 else 1.0)
	elif v > (WALK + RUN) / 2.0:
		show_pose("run", way * v / RUN)
	elif v > 0.35:
		show_pose("walk", way * maxf(0.4, v / WALK))
	else:
		show_pose("idle")


## Стоит на ногах там, где игрок.
func stand() -> void:
	top_level = false
	transform = Transform3D.IDENTITY


## Висит на правом плече монстра, головой за его спину. Плечо считаем в беге: он наклонён.
func ride(monster: Transform3D) -> void:
	top_level = true
	global_transform = monster * Transform3D(Basis(Vector3.UP, PI), Vector3(0.3, 0.9, -0.3))


## Лежит на спине. at: середина кровати, head: куда головой.
func lay(at: Vector3, head: Vector3) -> void:
	top_level = true
	var back := Vector3.DOWN
	global_transform = Transform3D(Basis(head.cross(back), head, back), at - head * 0.9 + Vector3.UP * 0.1)


## За пультом: на стуле, лицом к окну.
func sit(chair: Vector3) -> void:
	top_level = true
	global_transform = Transform3D(Basis(Vector3.UP, PI), chair)
