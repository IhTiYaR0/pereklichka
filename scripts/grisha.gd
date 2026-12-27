extends Node3D
## Гриша. Ходит за игроками, шутит, боится, подсказывает. Решает хост, остальные видят то же самое.

const Body = preload("res://scripts/player_body.gd")
const Things = preload("res://scripts/things.gd")
enum Mood { LOCKED, FOLLOW, HIDE, AWAY }

const LINES := {
	"g_knock": "Эй! Есть кто живой? Я тут! Не уходите!", "g_ask": "Стойте. Не открывайте сразу. Сколько вас там? Я слышу на одного больше.",
	"g_out": "Спасибо. Шесть дней в темноте. Гриша я, бурильщик. Можно, я сзади пойду?", "g_left": "Понял. Я бы тоже не открыл. Если погаснет свет, не шумите. Он идёт на звук.",
	"g_power": "Щит я помню только на ощупь. Порядок есть на плане станции.", "g_see": "Тише. Видите, за забором? Это Егор. Был Егор. Он всё время поёт.",
	"g_tape": "Не надо её включать. Ну правда, не надо.", "g_dark": "Всё. Теперь только шёпотом.", "g_far": "Он далеко. Пошли, пошли.", "g_near": "Замри.",
	"g_idle": "Мы чего встали? Открой справочник, там всё написано.", "g_joke1": "Тамара пирожки обещала. Неделю назад.", "g_joke2": "А вы точно спасатели? Ну, мало ли.",
	"g_joke3": "Я темноты не боюсь. Я боюсь того, кто в ней.", "g_back": "Я сам вылез. Вы, главное, не извиняйтесь.", "g_lift": "А с кем вы всё время говорите? Провод же перерезан.",
	"g_up": "Вставай. Вставай, слышишь? Я тут.", "g_coat": "Это не наша куртка. И не их. Чья она?",
	"g_broom": "А! Господи. Это швабра.", "g_roof": "Это вы сейчас ходили по крыше? Нет? Хорошо. Плохо.",
}

var main: Node
var mood := Mood.LOCKED
var let_out := false              # выпустили игроки
var _body: Body
var _vel := Vector3.ZERO
var _yaw := 0.0
var _path := PackedVector2Array()
var _next := 0
var _again := 0.0
var _send := 0.0
var _to := Vector3.ZERO        # что прислал хост
var _joke := 40.0
var _warn := 0.0
var _quiet := 0.0              # не перебивать сам себя
var _jokes := ["g_joke1", "g_joke2", "g_joke3"]
var _last := Vector3.ZERO
var _stuck := 0.0


func _ready() -> void:
	_body = Body.new()
	_body.color = Color(0.10, 0.13, 0.20)
	add_child(_body)
	var hat := MeshInstance3D.new()
	hat.mesh = Things.model("helmet")
	var holder := BoneAttachment3D.new()
	_body.skel.add_child(holder)
	holder.bone_idx = Body._bone["head"]
	holder.add_child(hat)
	hat.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.185, -0.01))
	_to = position
	_last = position


## Сказать. Слышат все рядом, ночью монстр тоже: он говорит тихо, поэтому недалеко.
func say(line: String) -> void:
	if multiplayer.is_server():
		_quiet = 5.0
		main.story.grisha_says.rpc(line)


func sync(pos: Vector3, yaw: float, crouch: bool) -> void:
	_to = pos
	_yaw = yaw
	if pos.distance_to(global_position) > 7.0:
		global_position = pos
		_last = pos
	set_meta("crouch", crouch)


func _physics_process(delta: float) -> void:
	if not main.playing:
		return
	if multiplayer.is_server():
		_think(delta)
		_send -= delta
		if _send <= 0.0:
			_send = 0.1
			main.story.grisha_at.rpc(global_position, _yaw, get_meta("crouch", false))
	else:
		global_position = global_position.lerp(_to, minf(1.0, delta * 9.0))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, delta * 7.0))
	var v := (global_position - _last) / maxf(delta, 0.001)
	_last = global_position
	_vel = _vel.lerp(v if v.length() < 12.0 else Vector3.ZERO, minf(1.0, delta * 9.0))
	var near: Node3D = _nearest()
	if near:
		_body.pitch = clampf(atan2(near.global_position.y - global_position.y, 3.0), -0.4, 0.4)
	_body.move(_vel * global_transform.basis, rotation.y, get_meta("crouch", false), false, delta)


func _nearest() -> Node3D:
	var best: Node3D
	for p in main.players.values():
		if p.is_active() and (not best or p.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = p
	return best


func _think(delta: float) -> void:
	_quiet -= delta
	_warn -= delta
	if mood != Mood.FOLLOW:
		return
	var p := _nearest()
	if not p:
		return
	var m: Node3D = main.monster
	var danger: float = m.global_position.distance_to(global_position) if m.visible and m.is_physics_processing() else 999.0
	set_meta("crouch", danger < 16.0 or (p.crouching and danger < 40.0))
	if danger < 14.0 and _warn <= 0.0:
		_warn = 26.0
		say("g_near")
	elif danger > 30.0 and danger < 900.0 and _warn < 6.0 and _warn > 0.0:
		_warn = 40.0
		say("g_far")
	if main.story.step < main.story.Step.BREAK and _quiet <= 0.0:
		_joke -= delta
		if _joke <= 0.0 and _jokes.size() and p.global_position.distance_to(global_position) < 6.0:
			_joke = randf_range(55.0, 90.0)
			say(_jokes.pop_at(randi() % _jokes.size()))
	# Держится сзади, метрах в двух с половиной
	var gap := p.global_position.distance_to(global_position)
	var want: Vector3 = p.global_position + p.global_transform.basis.z * 2.0
	if gap < 2.6 and not (danger < 10.0):
		_yaw = atan2(global_position.x - p.global_position.x, global_position.z - p.global_position.z)
		_ground(delta)
		return
	if danger < 10.0:                                # от него подальше
		want = global_position + (global_position - m.global_position).normalized() * 5.0
	_again -= delta
	if _again <= 0.0 or _path.is_empty():
		_again = 0.5
		_path = main.world.nav.find_path(global_position, want)
		_next = 0
	var here := Vector2(global_position.x, global_position.z)
	while _next < _path.size() - 1 and here.distance_to(_path[_next]) < 0.7:
		_next += 1
	if _path.is_empty():
		_ground(delta)
		return
	var d := _path[_next] - here
	var speed := 1.1 if get_meta("crouch", false) else (4.9 if gap > 7.0 else 2.3)
	if d.length() > 0.15:
		var step := d.normalized() * minf(speed * delta, d.length())
		global_position += Vector3(step.x, 0, step.y)
		_yaw = atan2(-d.x, -d.y)
	_ground(delta)
	for i in main.things.doors.size():               # двери открывает сам
		var door: Dictionary = main.things.doors[i]
		if not door.open and not door.locked and Vector2(door.mid.x - global_position.x, door.mid.z - global_position.z).length() < 1.3:
			main.things._door.rpc(i, true, false)
	if gap > 45.0:                                   # отстал совсем: догоняет, пока не видят
		var at := _behind(p)
		if at != Vector3.INF:
			global_position = at
			_path = PackedVector2Array()


func _ground(delta: float) -> void:
	var y: float = main.world.height(global_position.x, global_position.z)
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.2, global_position + Vector3.DOWN * 2.5, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		y = hit.position.y
	global_position.y = lerpf(global_position.y, y, minf(1.0, delta * 12.0))


func _behind(p: Node3D) -> Vector3:
	for d in [12.0, 9.0, 15.0]:
		for a in [0.0, 0.5, -0.5]:
			var at: Vector3 = p.global_position + p.global_transform.basis.z.rotated(Vector3.UP, a) * d
			at.y = main.world.height(at.x, at.z)
			if main.world.nav.is_free(at):
				return at
	return Vector3.INF


func follow(at := Vector3.INF) -> void:
	mood = Mood.FOLLOW
	if at != Vector3.INF:
		global_position = at
		_last = at
	_path = PackedVector2Array()
