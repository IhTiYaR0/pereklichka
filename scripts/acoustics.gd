extends Node
## Как звучит место. В цехе долгое эхо, в коридоре гулко, в комнате коротко, во дворе глухо под дождём.
## Звук за стеной тише и без верха. Слушает камера игрока. Все звуки мира идут через шину World.

# место: [размер комнаты, сколько эха, глухота, верх, Гц]
const ROOMS := {
	"Буровой корпус": [0.95, 0.34, 0.25, 6500.0], "Котельная": [0.78, 0.27, 0.35, 6000.0], "Гараж": [0.66, 0.24, 0.40, 6000.0], "Насосная": [0.64, 0.27, 0.30, 6500.0], "Коридор": [0.58, 0.25, 0.30, 6500.0], "Душевая": [0.52, 0.32, 0.12, 9000.0],
	"Столовая": [0.55, 0.18, 0.45, 6500.0], "Лаборатория": [0.55, 0.22, 0.30, 7500.0], "Мастерская": [0.50, 0.18, 0.45, 6500.0], "Склад ГСМ": [0.48, 0.20, 0.35, 6500.0], "Спальня": [0.35, 0.10, 0.70, 5500.0], "Радиорубка": [0.25, 0.08, 0.75, 5500.0],
}
const ROOM := [0.35, 0.12, 0.60, 6000.0]
const YARD := [0.85, 0.045, 0.80, 3500.0]
const FOREST := [0.60, 0.025, 0.95, 3000.0]

var main: Node
var _verb: AudioEffectReverb
var _now := [0.5, 0.05, 0.7, 5000.0]
var _tick := 0.0


func _ready() -> void:
	if AudioServer.get_bus_index("World") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "World")
		AudioServer.set_bus_send(i, "Game")
		_verb = AudioEffectReverb.new()
		_verb.dry = 1.0
		_verb.spread = 0.8
		_verb.predelay_msec = 22.0
		_verb.predelay_feedback = 0.12
		_verb.hipass = 0.12
		AudioServer.add_bus_effect(i, _verb)
	else:
		_verb = AudioServer.get_bus_effect(AudioServer.get_bus_index("World"), 0)


func _process(delta: float) -> void:
	if not main.playing or not main.world:
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var at := cam.global_position
	var want: Array = FOREST
	if main.story.active:
		var place: String = main.world.Camp.place_at(at)
		want = FOREST if place == "Лес" else (YARD if place == "Двор станции" else ROOMS.get(place, ROOM))
		if main.world.riding:
			want = [0.12, 0.05, 0.9, 4000.0]
		elif main.other.on:                              # та сторона: всё далёкое
			want = [1.0, 0.50, 0.15, 5000.0]
	var k := 1.0 - exp(-3.0 * delta)
	for i in 4:
		_now[i] = lerpf(_now[i], want[i], k)
	_verb.room_size = _now[0]
	_verb.wet = _now[1]
	_verb.damping = _now[2]
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		for a in get_tree().get_nodes_in_group("heard"):
			wall(a, at, false)


## Есть ли стена между звуком и ушами. now: сразу, без плавности (звук только начался).
func wall(a: AudioStreamPlayer3D, ear: Vector3, now: bool) -> void:
	if not a.is_inside_tree():
		return
	var from := a.global_position
	var gap := from.distance_to(ear)
	var closed := 0.0
	if gap > 0.8 and gap < a.max_distance:
		var space := a.get_world_3d().direct_space_state
		var dir := (ear - from) / gap
		var hits := 0
		var p := from + dir * 0.25
		for i in 3:                                      # до трёх стен по дороге
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, ear, 1))
			if hit.is_empty():
				break
			hits += 1
			p = hit.position + dir * 0.6
			if p.distance_to(ear) < 0.4 or (p - ear).dot(dir) > 0.0:
				break
		closed = [0.0, 0.55, 0.85, 1.0][hits]
	var was: float = a.get_meta("closed", 0.0)
	closed = closed if now else move_toward(was, closed, 0.22)
	a.set_meta("closed", closed)
	if a.has_meta("voice"):                              # голос друга за стеной глуше, но разобрать можно
		a.attenuation_filter_cutoff_hz = lerpf(9000.0, 1500.0, sqrt(closed))
		a.attenuation_filter_db = lerpf(-14.0, -22.0, closed)
		return
	a.attenuation_filter_cutoff_hz = lerpf(7000.0, 700.0, sqrt(closed))
	a.attenuation_filter_db = lerpf(-18.0, -34.0, closed)
	a.volume_db += (was - closed) * 9.0


## Новый звук в мире: через нужную шину и сразу с учётом стен.
func hear(a: AudioStreamPlayer3D) -> void:
	a.bus = "World"
	a.add_to_group("heard")
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and a.is_inside_tree():
		wall(a, cam.global_position, true)
