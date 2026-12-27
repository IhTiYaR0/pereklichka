extends Node3D
## Руки от первого лица. Левая держит фонарь, правая берёт вещи и делает дела.
## Движения ниже записаны наоборот (фонарь справа), а в конце отражаются: _flip().
## Висит на камере своего игрока, друзьям не видна.

const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]
const Things = preload("res://scripts/things.gd")
# Куда выносим вещь: [поворот кисти, где вещь (или её ручка) перед глазами]. Хват посчитан в blender/make_grips.py
const SHOW := {
	"mug": [Vector3(0.10, -0.42, -0.05), Vector3(-0.150, -0.165, -0.40), "side"], "bottle": [Vector3(0.12, -0.42, -0.10), Vector3(-0.155, -0.130, -0.42), "side"], "wrench": [Vector3(0.15, -0.40, -0.25), Vector3(-0.135, -0.105, -0.42), "side"],
	"book": [Vector3(0.38, -0.20, 0.0), Vector3(-0.120, -0.165, -0.43), "up"], "brick": [Vector3(0.10, -0.38, 0.12), Vector3(-0.150, -0.215, -0.42), "down"], "helmet": [Vector3(0.05, -0.35, 0.10), Vector3(-0.170, -0.250, -0.46), "down"],
	"bucket": [Vector3(0.05, -0.30, 0.05), Vector3(-0.190, -0.460, -0.48), "down"], "pot": [Vector3(0.05, -0.30, 0.05), Vector3(-0.180, -0.395, -0.46), "down"], "fuel": [Vector3(0.05, -0.30, 0.05), Vector3(-0.210, -0.400, -0.48), "down"],
	"box": [Vector3(0.05, -0.30, 0.05), Vector3(-0.220, -0.460, -0.52), "down"], "stool": [Vector3(0.12, -0.25, 0.0), Vector3(-0.170, -0.430, -0.58), "up"],
	"fuse": [Vector3(0.12, -0.42, -0.10), Vector3(-0.150, -0.150, -0.40), "side"], "crank": [Vector3(0.10, -0.35, -0.15), Vector3(-0.150, -0.170, -0.42), "side"], "battery": [Vector3(0.05, -0.30, 0.05), Vector3(-0.200, -0.440, -0.52), "down"], "reel": [Vector3(0.42, -0.20, 0.0), Vector3(-0.130, -0.175, -0.42), "up"],
}
# Поза: насколько согнут каждый сустав
const EASY := {"index": [0.22, 0.32, 0.2], "middle": [0.30, 0.40, 0.25], "ring": [0.38, 0.46, 0.28], "pinky": [0.44, 0.50, 0.3], "thumb": [0.05, 0.15, 0.2]}
const FLAT := {"index": [0.02, 0.1, 0.06], "middle": [0.04, 0.1, 0.06], "ring": [0.07, 0.12, 0.08], "pinky": [0.1, 0.15, 0.1], "thumb": [-0.12, 0.0, 0.05]}
# Большой палец вверх, ладонь внутрь
const RIGHT := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
const LEFT := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))
const DOWN := Basis.IDENTITY
const UP := Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))      # левая ладонью вверх

var player: CharacterBody3D
var color := Color.WHITE
var _right: Node3D
var _left: Node3D
var _bones := {}                  # рука: {палец: [кости]}
var _now := {}                    # рука: {палец: [углы]}
var _glass: StandardMaterial3D
var _grips := {}                  # вещь: {place, fingers}
var _walk := 0.0
var _sway := Vector2.ZERO
var _last_yaw := 0.0
var _last_pitch := 0.0
var _reach := 0.0                 # 1..0: тянется к вещи
var _swing := 0.0                 # 1..0: бросок
var _up := 0.0                    # руки подняты
var _drop := 0.0
var _time := 0.0


func _ready() -> void:
	scale = Vector3.ONE * NEAR
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file("res://assets/player/hands.glb", state) != OK:
		push_error("Нет модели рук: папка игры скопирована не целиком")
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/player/grips.json"))
	for kind: String in data:
		var g: Dictionary = data[kind]
		var v: Array = g.place
		_grips[kind] = {"fingers": g.fingers, "place": Transform3D(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3(v[6], v[7], v[8]), Vector3(v[9], v[10], v[11]))}
	var scene := doc.generate_scene(state)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/hands.gdshader")
	mat.set_shader_parameter("jacket", color)
	add_child(scene)
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 1.0
		m.layers = 2                 # см. pulses.gd
		var skel: Skeleton3D = m.get_parent()
		var side := "R" if str(m.name).contains("_R") else "L"
		var hand := Node3D.new()
		add_child(hand)
		skel.get_parent().remove_child(skel)
		skel.owner = null
		hand.add_child(skel)
		skel.transform = Transform3D.IDENTITY
		if side == "R":
			_right = hand
		else:
			_left = hand
		_bones[side] = {"skel": skel}
		_now[side] = {}
		for f in FINGERS:
			_bones[side][f] = []
			_now[side][f] = [0.0, 0.0, 0.0, 0.0, 0.0]
			for i in 3:
				var b := skel.find_bone("%s%d" % [f, i])
				_bones[side][f].append([b, skel.get_bone_rest(b).basis.get_rotation_quaternion()])
	scene.queue_free()
	# Слабый свет только на руки и вещь в них: в темноте видно, что держишь. Мир он не освещает
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.80, 0.86, 1.0)
	fill.light_energy = 0.16
	fill.omni_range = 1.2
	fill.light_cull_mask = 2
	fill.light_specular = 0.3
	fill.light_volumetric_fog_energy = 0.0
	add_child(fill)
	fill.position = Vector3(0.15, 0.55, 0.25)
	_item.layers = 2
	_item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_item.extra_cull_margin = 1.0
	_right.add_child(_item)
	_lamp()
	_right.position = Vector3(0.25, -0.6, -0.2)
	_bend("L", _grips.hand_lamp.fingers, 1.0)
	_bend("R", EASY, 1.0)


## Поисковый фонарь с рукояткой. Рукоятка в кулаке, корпус над ним.
func _lamp() -> void:
	var lamp := MeshInstance3D.new()
	lamp.mesh = Things.model("hand_lamp")
	lamp.transform = _mirrored("hand_lamp")
	lamp.layers = 2
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_left.add_child(lamp)
	_torch_mesh = lamp
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.5, 0.5, 0.46)
	_glass.roughness = 0.1
	_glass.emission_enabled = true
	_glass.emission = Color(1.0, 0.88, 0.66)
	for i in lamp.mesh.get_surface_count():
		if (lamp.mesh.surface_get_material(i) as ShaderMaterial).get_shader_parameter("color") == Things.STUFF.lens[0]:
			lamp.set_surface_override_material(i, _glass)


func _bend(side: String, pose: Dictionary, k: float) -> void:
	var skel: Skeleton3D = _bones[side].skel
	var mirror := 1.0 if side == "R" else -1.0
	var still := 0.0 if pose != EASY else 1.0          # в хвате пальцы не шевелятся
	for f in FINGERS:
		var now: Array = _now[side][f]
		for i in 5:
			now[i] = lerpf(now[i], pose[f][i] if i < pose[f].size() else 0.0, k)
		for i in 3:
			var life := sin(_time * 1.3 + i + FINGERS.find(f) * 1.7) * 0.02 * still
			var bone: Array = _bones[side][f][i]
			var q := Quaternion(Vector3.RIGHT, -(now[i] + life))
			if i == 0:
				q = q * Quaternion(Vector3.BACK, now[3] * mirror) * Quaternion(Vector3.UP, now[4] * mirror)
			skel.set_bone_pose_rotation(bone[0], bone[1] * q)


## Рисуем руки маленькими у самых глаз: на экране то же самое, а в стену не влезают.
const NEAR := 0.42
var _item := MeshInstance3D.new()
var _shown := ""
var _torch_mesh: MeshInstance3D
var _ready_k := 1.0            # 1: фонарь поднят, 0: рука опущена
var _hold: Node3D              # дверь, за ручку которой держимся
var _hold_time := 0.0


func grab(door: Node3D) -> void:
	_hold = door
	_hold_time = 0.62


func reach() -> void:
	_reach = 1.0


func swing(hard: bool) -> void:
	_swing = 1.0 if hard else 0.35


## Хват посчитан для правой руки, для левой он зеркальный.
func _mirrored(kind: String) -> Transform3D:
	return _flip(_grips[kind].place)


## Отражение слева направо: положение одной руки становится положением другой.
static func _flip(t: Transform3D) -> Transform3D:
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(m * t.basis * m, m * t.origin)


## Где вещь относительно глаз: она лежит в правой руке.
func item_place(kind: String) -> Transform3D:
	return _right.transform * _grips[kind].place


## Как вещь держит друг: где его кисть и где в ней вещь, относительно его ног. С ручкой несёт внизу сбоку.
func carried(kind: String, crouch: bool) -> Array:
	var show: Array = SHOW[kind]
	var side: String = show[2]
	var fist: Vector3 = {"side": Vector3(0.20, 1.12, -0.36), "up": Vector3(0.17, 1.02, -0.32), "down": Vector3(0.31, 0.86, -0.16)}[side]
	if crouch:
		fist.y -= 0.36 if side != "down" else 0.24
	var turn := _flip(Transform3D(Basis.from_euler(show[0]) * {"side": LEFT, "up": UP, "down": DOWN}[side], Vector3.ZERO)).basis
	return [fist, Transform3D(turn, fist) * _grips[kind].place]


func _process(delta: float) -> void:
	var p := player
	if not _right or not p.main.playing:
		return
	visible = p.main.story.active and not p.escaped and not p.downed and not p.carried
	if not visible:
		return
	_time += delta
	var busy: bool = not p.is_active() or p.main.world.riding
	var speed := Vector2(p.velocity.x, p.velocity.z).length()
	_walk = p._legs.phase() * TAU + PI if p._legs else _walk + delta * speed * 2.0
	var run := smoothstep(2.6, 4.4, speed)
	var k: float = clampf(p._gait, 0.0, 1.0) * lerpf(0.6, 1.0, run)
	# Руки идут за телом с запозданием, поэтому сдвинуты по шагу
	var bob := Vector3(-sin(_walk - 0.5) * 0.013, -cos(2.0 * _walk - 1.0) * 0.011, cos(_walk) * 0.010) * k
	var breathe := sin(_time * 1.5) * 0.0035
	# Руки чуть отстают от взгляда
	var turn := Vector2(-wrapf(p.rotation.y - _last_yaw, -PI, PI), p._pitch - _last_pitch)
	_last_yaw = p.rotation.y
	_last_pitch = p._pitch
	_sway = _sway.lerp((turn / maxf(delta, 0.001) * 0.010).limit_length(0.045), minf(1.0, delta * 9.0))
	_reach = move_toward(_reach, 0.0, delta * 2.4)
	_swing = move_toward(_swing, 0.0, delta * 3.0)
	_up = move_toward(_up, 0.0 if busy else 1.0, delta * 2.5)
	_drop = lerpf(_drop, 0.0 if p.is_on_floor() else 0.045, minf(1.0, delta * 8.0))
	var low := (1.0 - _up * _up * (3.0 - 2.0 * _up)) * 0.5
	var soft := minf(1.0, delta * 13.0)
	# С фонарём
	var lean := Basis.from_euler(Vector3(0.14 - run * 0.25 + _sway.y * 1.5, 0.13 + _sway.x * 2.0, 0.10))
	var held := Transform3D(lean * RIGHT, Vector3(0.250, -0.262 - low - run * 0.03, -0.35) + bob + Vector3(_sway.x, _sway.y + breathe + _drop, 0))
	# Фонарь выключен: он на поясе, а рука опущена и качается в шаг, навстречу левой
	_ready_k = move_toward(_ready_k, 1.0 if p.torch_up() else 0.0, delta * (5.5 if p.torch_up() else 3.2))
	var ease_ := _ready_k * _ready_k * (3.0 - 2.0 * _ready_k)
	var rest := Transform3D(Basis.from_euler(Vector3(0.30, 0.22, 0.25)) * RIGHT, Vector3(0.27, -0.50 + 0.17 * k + run * 0.03, -0.24 - 0.03 * k) + Vector3(0, -sin(_walk) * 0.028, -cos(_walk) * 0.055) * k + Vector3(_sway.x, _sway.y + breathe + _drop - low, 0))
	_left.transform = _flip(Transform3D(Basis(rest.basis.get_rotation_quaternion().slerp(held.basis.get_rotation_quaternion(), ease_)), rest.origin.lerp(held.origin, ease_) + Vector3(0, -0.10, 0.05) * sin(ease_ * PI)))
	_torch_mesh.visible = _ready_k > 0.35
	_glass.emission_energy_multiplier = 3.0 if p._torch_level > 0.3 else 0.0
	# Рабочая: свободна, тянется, держит в кулаке или на ладони
	var kind: String = p.main.things.holding(p.id)
	if kind != _shown:                                   # вещь висит на самой кисти и не отстаёт от неё
		_shown = kind
		_item.visible = kind != ""
		if kind != "":
			_item.mesh = Things.model(kind)
			_item.transform = _grips[kind].place
	var r := sin(_reach * PI)
	var s := sin(_swing * PI)
	var pose := EASY
	var at := Vector3(-0.27, -0.50 + 0.17 * k + run * 0.03, -0.24 - 0.03 * k) + Vector3(0, sin(_walk) * 0.028, cos(_walk) * 0.055) * k
	var rot := Basis.from_euler(Vector3(0.30, -0.22, -0.25)) * LEFT
	if kind != "":
		var show: Array = SHOW[kind]
		pose = _grips[kind].fingers
		rot = Basis.from_euler(show[0]) * {"side": LEFT, "up": UP, "down": DOWN}[show[2]]
		at = show[1] - rot * _mirrored(kind).origin
	if r > 0.02:
		at = at.lerp(Vector3(-0.07, -0.13, -0.46), r)
		rot = Basis(rot.get_rotation_quaternion().slerp((Basis.from_euler(Vector3(0.25, 0.1, -0.7)) * LEFT).get_rotation_quaternion(), r))
		if kind == "":
			pose = FLAT
	_hold_time = maxf(0.0, _hold_time - delta)
	if _hold_time > 0.0 and is_instance_valid(_hold):    # ладонь ложится на ручку и идёт за ней
		var h: Vector3 = p.camera.global_transform.affine_inverse() * _hold.grip()
		h = h.limit_length(0.62) * Vector3(-1, 1, 1)
		h = Vector3(clampf(h.x, -0.42, 0.24), clampf(h.y, -0.36, 0.10), minf(h.z, -0.34))
		var g := smoothstep(0.0, 0.16, _hold_time) * smoothstep(0.62, 0.50, _hold_time)
		if _hold.get("kind") == 4 and kind != "":           # льёт: наклоняет канистру к горловине
			at = at.lerp(h + Vector3(-0.02, 0.17, 0.10), g)
			rot = Basis(rot.get_rotation_quaternion().slerp((Basis(Vector3.BACK, -0.95) * rot).get_rotation_quaternion(), g))
		elif kind == "":
			at = at.lerp(h + Vector3(-0.015, -0.035, 0.085), g)
			# Предплечье идёт от своего плеча, даже если ручка с другой стороны: конца рукава не видно
			var arm := h - Vector3(-0.25, -0.45, 0.0)
			var side := clampf(atan2(-arm.x, -arm.z), -1.0, 0.1)
			var up := clampf(arm.y * 0.8, 0.12, 0.42) + maxf(0.0, -side - 0.3) * 0.35
			rot = Basis(rot.get_rotation_quaternion().slerp((Basis.from_euler(Vector3(up, side, -0.35)) * LEFT).get_rotation_quaternion(), g))
			pose = _grips.hand_lamp.fingers if g > 0.45 else FLAT
		else:
			at += Vector3(0.03, 0.02, -0.13) * g            # рука занята: толкает тем, что в ней
	at += Vector3(0.05, 0.12, -0.16) * s + Vector3(_sway.x - bob.x, _sway.y + bob.y + breathe + _drop - low, 0)
	var to := _flip(Transform3D(rot.orthonormalized(), at))
	_right.position = _right.position.lerp(to.origin, soft)
	_right.basis = Basis(_right.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), soft))
	_bend("R", pose, soft)
	_bend("L", _grips.hand_lamp.fingers if _ready_k > 0.35 else EASY, soft)
