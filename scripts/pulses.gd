extends Node3D
## Звук как свет. Громкий звук в темноте мягко освещает всё вокруг своего места: видно
## цвета, рельеф и тени. Никаких волн и краёв. Обычная ходьба света не даёт.

const COUNT := 14                # больше разом не нужно, старые гаснут первыми
const HANDS := 2                 # слой, где свои руки и то, что в них
const COLD := Color(0.74, 0.86, 1.0)

var world: Node3D
var _free: Array[OmniLight3D] = []
var _live: Array[Dictionary] = []
var _palm: OmniLight3D
var _eyes: OmniLight3D           # глаза привыкли к темноте: еле видно то, что совсем рядом


func _ready() -> void:
	for i in COUNT:
		var l := OmniLight3D.new()
		l.light_color = COLD
		l.omni_attenuation = 0.5
		l.light_specular = 0.6
		l.light_volumetric_fog_energy = 0.55
		l.shadow_blur = 1.6
		l.visible = false
		add_child(l)
		_free.append(l)
	_eyes = OmniLight3D.new()
	_eyes.light_color = Color(0.6, 0.72, 0.9)
	_eyes.omni_range = 9.0
	_eyes.omni_attenuation = 0.25
	_eyes.light_cull_mask = 0xFFFFF & ~HANDS
	_eyes.light_specular = 0.0
	_eyes.light_volumetric_fog_energy = 0.0
	add_child(_eyes)
	_palm = OmniLight3D.new()                       # только свои руки, иначе они чёрное пятно
	_palm.light_color = Color(0.6, 0.72, 0.9)
	_palm.omni_range = 2.0
	_palm.light_cull_mask = HANDS
	_palm.light_specular = 0.3
	_palm.light_volumetric_fog_energy = 0.0
	add_child(_palm)


## Сколько света даёт звук: [радиус, яркость]. Пусто, если света нет.
static func shine(radius: float, kind: int) -> Array:
	match kind:
		0:                                     # шаги: только бег и прыжок, и то слабо
			return [radius * 0.45, 0.45] if radius > 10.0 else []
		1: return [radius, lerpf(0.9, 5.0, clampf(radius / 30.0, 0.0, 1.0))]
		2: return [radius * 0.8, 1.6] if radius >= 25.0 else [radius * 0.6, 0.6]
		6: return [radius * 0.9, lerpf(1.0, 4.0, clampf(radius / 30.0, 0.0, 1.0))]
	return [radius, 3.2]


func add(pos: Vector3, radius: float, kind: int) -> void:
	var s := shine(radius, kind)
	if s.is_empty() or world._night < 0.6:         # при свете звук и так ничего не добавит
		return
	if kind == 1:                                  # речь: один ровный свет, пока говоришь
		for p in _live:
			if p.kind == 1 and p.light.global_position.distance_to(pos) < 4.0:
				p.goal = pos
				p.far = maxf(s[0], lerpf(p.far, s[0], 0.5))
				p.peak = lerpf(p.peak, s[1], 0.6)
				p.hold = 0.6
				return
	if _free.is_empty():
		_drop(_live[0])
	var l: OmniLight3D = _free.pop_back()
	l.global_position = pos + Vector3.UP * (0.5 if kind != 1 else 0.0)
	l.omni_range = 1.0
	l.light_cull_mask = 0xFFFFF if kind != 1 else 0xFFFFF & ~HANDS      # свои руки голос не выбеливает
	l.light_energy = 0.0
	l.shadow_enabled = kind != 0 and kind != 1 and _live.filter(func(p): return p.light.shadow_enabled).size() < 2
	l.visible = true
	_live.append({"light": l, "kind": kind, "r": 0.8, "far": s[0], "peak": s[1], "hold": 0.6 if kind == 1 else 0.12, "level": 0.0, "goal": l.global_position})


func _drop(p: Dictionary) -> void:
	p.light.visible = false
	_live.erase(p)
	_free.append(p.light)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var dark: float = smoothstep(0.6, 1.0, world._night)
	_eyes.visible = cam != null and dark > 0.01 and not world.riding
	_palm.visible = _eyes.visible
	if cam:
		_palm.global_position = cam.global_transform * Vector3(-0.1, 0.45, 0.25)
		_palm.light_energy = 0.16 * dark
	if _eyes.visible:
		_eyes.global_position = cam.global_position
		# Земля и пол цехов тёмные, там глазу нужно больше
		var place: String = world.Camp.place_at(cam.global_position)
		_eyes.light_energy = move_toward(_eyes.light_energy, (5.5 if place in ["Двор станции", "Лес", "Буровой корпус", "Котельная"] else (0.24 if place == "Коридор" else 1.0)) * dark, delta * 4.0)
	for p in _live.duplicate():
		p.r = p.far                                   # светит сразу на всю даль, проявляется плавно
		var l: OmniLight3D = p.light
		l.global_position = l.global_position.lerp(p.goal, minf(1.0, delta * 10.0))
		if p.r >= p.far - 0.1:
			p.hold -= delta
		var want: float = 1.0 if p.hold > 0.0 else 0.0
		p.level = move_toward(p.level, want, delta * (4.0 if want > p.level else 0.55))
		l.omni_range = p.r * 1.25 + 1.0
		l.light_energy = p.peak * p.level * p.level * dark      # гаснет мягко
		if p.hold <= 0.0 and p.level <= 0.01:
			_drop(p)
