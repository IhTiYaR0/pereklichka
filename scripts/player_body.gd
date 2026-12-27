extends Node3D
## Тело игрока: модель, куртка нужного цвета и движения. Решений не принимает.
## Собирается в blender/player_clean.py и blender/player_rig.py.

const DIR := "res://assets/player/"
# С какой скоростью ноги не скользят, м/с
const WALK := 1.24
const RUN := 3.68
const SNEAK := 0.82
const STEPS := ["walk", "run", "sneak"]

var color := Color.WHITE
var pose := ""
var _anim: AnimationPlayer
var skel: Skeleton3D
var material: ShaderMaterial
# Куда смотрит, относительно тела игрока. Тело догоняет взгляд с шагами
var pitch := 0.0
var _pitch := 0.0
var _hip := 0.0               # насколько ноги повёрнуты от взгляда
var _facing := 0.0            # куда стоит тело в мире, пока игрок не идёт
var _turning := false
var _twist := 0.0
var lamp: MeshInstance3D      # фонарь в левой руке, если есть
var reach := Vector3.INF      # что держит правая, в мире
var _arm_lamp := 0.0
var _arm_item := 0.0

# Своё тело под камерой: где должна быть шея относительно глаз (x: насколько ниже, y: насколько позади). INF: не двигать
var under := Vector2.INF
var eye := 1.65
var hollow: MeshInstance3D    # чужая голова вместо своей

static var _doc: GLTFDocument
static var _state: GLTFState
static var _tex := {}
static var _bone := {}        # имя: номер кости. У второй копии модели имена другие, а порядок тот же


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
	material = m
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	if _bone.is_empty():
		for b in skel.get_bone_count():
			_bone[skel.get_bone_name(b).replace(".", "").replace("_", "")] = b
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for n in _anim.get_animation_list():
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	show_pose("idle")


func show_pose(new_pose: String, speed := 1.0) -> void:
	if not _anim:
		return
	if new_pose != pose:
		var was := phase()
		var stepping: bool = pose in STEPS and new_pose in STEPS
		pose = new_pose
		_anim.play(pose, 0.12 if pose in ["jump", "grabbed"] else 0.24)
		if stepping:                         # из шага в бег той же ногой
			_anim.seek(was * _anim.current_animation_length, false)
	_anim.speed_scale = speed


## Где сейчас в шаге, 0..1. Левая нога ставится на 0, правая на 0.5.
func phase() -> float:
	return _anim.current_animation_position / maxf(0.01, _anim.current_animation_length) if _anim and _anim.current_animation != "" else 0.0


## Движение на ногах. v: скорость относительно взгляда, view: куда смотрит в мире.
func move(v: Vector3, view: float, crouch: bool, air: bool, delta: float) -> void:
	var speed := Vector2(v.x, v.z).length()
	var want := 0.0
	var way := 1.0
	if speed > 0.35:
		want = atan2(-v.x, -v.z)
		if absf(want) > 1.75:                 # спиной вперёд: ноги шагают назад
			want = wrapf(want + PI, -PI, PI)
			way = -1.0
		want = clampf(want, -1.05, 1.05)
		_turning = false
		_hip = lerp_angle(_hip, want, 1.0 - exp(-9.0 * delta))
		_facing = view + _hip
	else:
		# Стоит: голова поворачивается сама, а тело переступает, когда взгляд ушёл далеко
		_hip = wrapf(_facing - view, -PI, PI)
		if absf(_hip) > 0.95:
			_turning = true
		if _turning:
			_hip = move_toward(_hip, 0.0, delta * (2.6 + absf(_hip) * 2.0))
			_facing = view + _hip
			_turning = absf(_hip) > 0.06
	if air:
		show_pose("jump")
	elif crouch:
		show_pose("sneak" if speed > 0.25 or _turning else "crouch", way * clampf(speed / SNEAK, 0.7, 2.0) if speed > 0.25 or _turning else 1.0)
	elif speed > 3.1:
		show_pose("run", way * speed / RUN)
	elif speed > 0.35:
		show_pose("walk", way * maxf(0.5, speed / WALK))
	elif _turning:
		show_pose("walk", 0.75)
	else:
		show_pose("idle")
	rotation.y = _hip


func _process(delta: float) -> void:
	if not _anim or not is_visible_in_tree():
		return
	_anim.advance(delta)
	var alive := pose in STEPS or pose in ["idle", "crouch", "jump"]
	_pitch = lerpf(_pitch, clampf(pitch, -1.0, 0.9) if alive else 0.0, 1.0 - exp(-12.0 * delta))
	_twist = lerpf(_twist, -_hip if alive else 0.0, 1.0 - exp(-14.0 * delta))
	if absf(_pitch) > 0.005 or absf(_twist) > 0.005:
		for part in [["spine1", 0.22, 0.10], ["chest", 0.28, 0.20], ["neck", 0.20, 0.30], ["head", 0.30, 0.40]]:
			_add(part[0], Basis(Vector3.UP, _twist * part[1]) * Basis(Basis(Vector3.UP, _twist) * Vector3.RIGHT, -_pitch * part[2]))
	_arm_lamp = move_toward(_arm_lamp, 1.0 if lamp and lamp.visible and alive else 0.0, delta * 4.0)
	_arm_item = move_toward(_arm_item, 1.0 if reach != Vector3.INF and alive else 0.0, delta * 5.0)
	if _arm_lamp > 0.0:
		var chest := skel.get_bone_global_pose(_bone.chest).origin
		var turn := Basis(Vector3.UP, _twist) * Basis(Vector3.RIGHT, -_pitch * 0.8)
		var fist := chest + turn * Vector3(0.21, -0.03 + 0.012 * sin(phase() * TAU * 2.0), 0.40)
		_hold("L", fist, _arm_lamp)
		if lamp:                                  # модель повёрнута: вперёд у неё +Z, у фонаря -Z
			var hand := skel.get_bone_global_pose(_bone.handL)
			lamp.transform = Transform3D(turn * Basis(Vector3.UP, PI), hand.origin + hand.basis.y.normalized() * 0.085 + turn * Vector3(0, 0.01, 0.02))
	if _arm_item > 0.0 and reach != Vector3.INF:
		_hold("R", skel.global_transform.affine_inverse() * reach, _arm_item)
	if under != Vector2.INF:                      # наклоняется, бежит, приседает, а шея всё равно там, где ей быть
		var neck := basis * (global_transform.affine_inverse() * (skel.global_transform * skel.get_bone_global_pose(_bone.neck).origin))
		position = Vector3(-neck.x, minf(0.0, eye - under.x - neck.y), under.y - neck.z)
	if hollow:
		var h: int = _bone.head
		skel.set_bone_pose_scale(h, Vector3.ONE)
		skel.set_bone_pose_position(h, skel.get_bone_rest(h).origin)
		var at := skel.get_bone_global_pose(h)
		var rest := skel.get_bone_global_rest(h)
		hollow.transform = Transform3D(at.basis.orthonormalized() * rest.basis.orthonormalized().inverse() * Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.10), at * (rest.affine_inverse() * (rest.origin + Vector3(0, 0.105, 0.02))))
		if hollow.visible:
			skel.set_bone_pose_scale(h, Vector3.ONE * 0.001)      # свою голову прячем внутрь шеи
			skel.set_bone_pose_position(h, skel.get_bone_rest(h).origin * 0.1 + Vector3(0, 0, -0.02))


## Надеть вместо головы другую.
func put_on(head: MeshInstance3D) -> void:
	hollow = head
	skel.add_child(head)


func face() -> Vector3:
	var h := skel.get_bone_global_pose(_bone.head)
	return skel.global_transform * (h.origin + Vector3(0, 0.09, 0.08))


func wave_materials() -> Array[ShaderMaterial]:
	var list: Array[ShaderMaterial] = []
	if hollow:
		list.append(hollow.material_override)
	return list


## Довернуть кость в осях тела, не меняя остального.
func _add(name_: String, turn: Basis) -> void:
	var b: int = _bone[name_]
	var up := skel.get_bone_global_pose(skel.get_bone_parent(b)).basis.orthonormalized()
	var now := up * Basis(skel.get_bone_pose_rotation(b))
	skel.set_bone_pose_rotation(b, (up.inverse() * turn * now).get_rotation_quaternion())


## Дотянуться кистью до точки: плечо и локоть сгибаются сами, локоть смотрит вниз и наружу.
func _hold(side: String, to: Vector3, k: float) -> void:
	var a := skel.get_bone_global_pose(_bone["arm" + side])
	var e := skel.get_bone_global_pose(_bone["fore" + side])
	var h := skel.get_bone_global_pose(_bone["hand" + side])
	to = h.origin.lerp(to, k)
	var l1 := a.origin.distance_to(e.origin)
	var l2 := e.origin.distance_to(h.origin)
	var d := to - a.origin
	var len_ := clampf(d.length(), 0.08, (l1 + l2) * 0.985)
	d = d.normalized()
	var pole := Vector3(-0.35 if side == "R" else 0.35, -1.0, -0.25)
	pole = (pole - d * pole.dot(d)).normalized()
	var x := (l1 * l1 + len_ * len_ - l2 * l2) / (2.0 * len_)
	var elbow := a.origin + d * x + pole * sqrt(maxf(0.0, l1 * l1 - x * x))
	_add("arm" + side, _arc(e.origin - a.origin, elbow - a.origin))
	e = skel.get_bone_global_pose(_bone["fore" + side])
	h = skel.get_bone_global_pose(_bone["hand" + side])
	_add("fore" + side, _arc(h.origin - e.origin, a.origin + d * len_ - e.origin))


static func _arc(from: Vector3, to: Vector3) -> Basis:
	from = from.normalized()
	to = to.normalized()
	return Basis(Quaternion(from, to)) if from.dot(to) > -0.999 else Basis.IDENTITY


## Взять фонарь в руку. Стекло светится отдельным материалом.
func give_lamp(glass: Material) -> void:
	var Things = load("res://scripts/things.gd")
	lamp = MeshInstance3D.new()
	lamp.mesh = Things.model("hand_lamp")
	for i in lamp.mesh.get_surface_count():
		if (lamp.mesh.surface_get_material(i) as ShaderMaterial).get_shader_parameter("color") == Things.STUFF.lens[0]:
			lamp.set_surface_override_material(i, glass)
	skel.add_child(lamp)


## Своё тело: режим «тень» рисует только тень, «ноги» прячет голову и руки.
func own(shadow: bool) -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.layers = 4 if shadow else 1
	if not shadow:
		for n in ["head", "armL", "armR"]:          # шарф и воротник остаются: сверху видно их, а не дыру
			skel.set_bone_pose_scale(_bone[n], Vector3.ONE * 0.001)
			for a in _anim.get_animation_list():      # дорожки размера вернули бы голову обратно
				var an := _anim.get_animation(a)
				for t in range(an.get_track_count() - 1, -1, -1):
					if an.track_get_type(t) == Animation.TYPE_SCALE_3D:
						an.remove_track(t)


## Стоит на ногах там, где игрок.
func stand() -> void:
	if top_level:
		top_level = false
		transform = Transform3D.IDENTITY
		_hip = 0.0


## Висит на правом плече монстра, головой за его спину. Плечо считаем в беге: он наклонён.
func ride(monster: Transform3D) -> void:
	top_level = true
	global_transform = monster * Transform3D(Basis(Vector3.UP, PI), Vector3(0.3, 0.9, -0.3))


## Лежит на спине. at: середина кровати, head: куда головой.
func lay(at: Vector3, head: Vector3) -> void:
	top_level = true
	var back := Vector3.DOWN
	global_transform = Transform3D(Basis(head.cross(back), head, back), at - head * 0.9 + Vector3.UP * 0.1)


## В машине: лицом вперёд. seat: подушка сиденья.
func ride_seat(seat: Vector3) -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, seat + Vector3(0, -0.36, 0.12))


## За пультом: на стуле, лицом к окну.
func sit(chair: Vector3) -> void:
	top_level = true
	global_transform = Transform3D(Basis(Vector3.UP, PI), chair)
