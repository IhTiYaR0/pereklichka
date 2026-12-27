extends Node
## Режиссёр страха. Узел есть всегда: /root/Main/Fear. Решает хост, показывает каждый у себя.
## Страх идёт волнами: намёк, тишина, удар, отдых. Один вид не чаще двух раз. Правила в «Как пугаем.md».

const Sfx = preload("res://scripts/sfx.gd")
const Station = preload("res://scripts/station.gd")
const Things = preload("res://scripts/things.gd")
const Look = preload("res://scripts/look.gd")
const Phantom = preload("res://scripts/phantom.gd")
const Crawler = preload("res://scripts/crawler.gd")
const REST := Vector2(32, 44)          # тишина после большого испуга
const GAP := Vector2(13, 24)           # между мелкими
# Кого пугает: one видит только один, all все рядом
const SMALL := {
	"steps": "one", "breath": "one", "whisper": "one", "tap": "one", "window": "one", "double": "one", "blackout": "one", "dot": "one", "hum": "one", "sob": "one",
	"perch": "one", "ceiling": "one",
	"roof": "all", "creak": "all", "slam": "all", "burst": "all", "flicker": "all", "fall": "all", "fly": "all", "stool": "all", "knock": "all", "runner": "all", "coat": "all", "hush": "all", "phone": "all", "rat": "all", "watcher": "all",
}
const FUNNY := ["rat", "fall", "flicker", "hush"]         # обманки: после них смеются

var main: Node
var heat := {}                         # игрок: насколько напуган, 0..1
var phantom: Node3D
var crawler: Node3D
var _used := {}
var _wait := 14.0
var _rest := 0.0
var _streak := 0                       # сколько подряд было настоящих
var _bolt_done := false
var _phantoms := 0
var _phantom_in := 60.0
var _ring := 0.0                       # телефон звонит ещё столько
var _ring_step := 0.0
var _picked := false
var _closet := {}                      # шкаф со шваброй
var _closet_done := false
var _rats: Array[Dictionary] = []
var _behind := {}                      # шаги за спиной у меня
var _notes_read := 0
var _note_done := false


func clear() -> void:
	heat.clear()
	_used.clear()
	_rats.clear()
	_behind.clear()
	_closet.clear()
	_wait = 14.0
	_rest = 0.0
	_streak = 0
	_ring = 0.0
	_picked = false
	_bolt_done = false
	_closet_done = false
	_note_done = false
	_notes_read = 0
	_phantoms = 0
	_phantom_in = 60.0
	phantom = null
	crawler = null


## Мир построен: ставим то, что ждёт своего часа.
func begin() -> void:
	var at := Vector3(-30.80, 0.0, 34.91)
	var door := _prop("lockerdoor", at, -PI / 2.0)
	var mop := _prop("mop", Vector3(-30.62, 0.98, 35.2), 0.0)
	_closet = {"door": door, "mop": mop, "time": 0.0}
	for id in main.players:
		heat[id] = 0.0
	crawler = Crawler.new()
	crawler.main = main
	crawler.name = "Crawler"
	main.world.add_child(crawler)
	crawler.global_position = Vector3(0, 0, -50)
	crawler.set_physics_process(false)


func _prop(kind: String, at: Vector3, turn: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Things.model(kind)
	main.world.add_child(m)
	m.position = at
	m.rotation.y = turn
	return m


func stir(id: int, k: float) -> void:
	heat[id] = clampf(heat.get(id, 0.0) + k, 0.0, 1.0)


# --- Хост решает ----------------------------------------------------------------

func tick(delta: float) -> void:
	var s: Node = main.story
	for id in heat:
		heat[id] = maxf(0.0, heat[id] - delta * 0.022)
	_rest -= delta
	_wait -= delta
	_phantom_in -= delta
	var here: Array = main.players.values().filter(func(p): return p.is_active())
	if here.is_empty() or s.step < s.Step.CANTEEN or s.step == s.Step.BREAK or s.step >= s.Step.INSIDE:
		return
	if not _closet_done:
		_closet_step(delta, here)
	var dark: bool = s.step > s.Step.BREAK
	if dark and not crawler.is_physics_processing():
		_crawler_wakes.rpc()
	# Молния трижды показывает одно и то же место
	if dark and not _bolt_done and s.time > 9.0 and s.step in [s.Step.ROAD, s.Step.RESTART, s.Step.LEVER] and _rest <= 0.0:
		var out: Array = here.filter(func(p): return not main.world._is_indoors(p.global_position))
		if out.size():
			_bolt_done = true
			_rest = randf_range(REST.x, REST.y)
			var p: Node3D = out.pick_random()
			var fwd: Vector3 = (-p.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
			_bolt.rpc(p.global_position, fwd)
			return
	if _phantom_in <= 0.0 and _phantoms < 3 and not is_instance_valid(phantom) and crawler.act == Crawler.Act.HIDE and _rest <= 0.0 and s.step >= s.Step.POWER:
		_phantom_in = 12.0
		if _call_phantom(here):
			_phantoms += 1
			_phantom_in = randf_range(110.0, 170.0)
			_wait = 26.0
			return
	if _wait > 0.0 or _rest > 0.0 or s.time < 5.0 or is_instance_valid(phantom) or crawler.act != Crawler.Act.HIDE:
		return
	_wait = randf_range(GAP.x, GAP.y) * (1.35 if dark else 1.0) / (1.0 + 0.10 * (here.size() - 1))
	# Чаще достаётся тому, кто отстал от остальных или давно спокоен
	here.sort_custom(func(a, b): return _lonely(a) > _lonely(b))
	var p: Node3D = here[0] if randf() < 0.65 else here.pick_random()
	var pool: Array = SMALL.keys()
	pool.shuffle()
	if _streak >= 2:
		pool = FUNNY + pool
	for kind in pool:
		if _used.get(kind, 0) >= 2:
			continue
		var at := _place(kind, p, dark)
		if at == Vector3.INF:
			continue
		_used[kind] = _used.get(kind, 0) + 1
		_streak = 0 if kind in FUNNY else _streak + 1
		stir(p.id, 0.22)
		if kind in ["double", "blackout", "window", "perch", "ceiling"]:
			_rest = randf_range(16.0, 24.0)
		var arg := randi()
		if SMALL[kind] == "one":
			_do.rpc_id(p.id, kind, at, p.id, arg)
		else:
			_do.rpc(kind, at, p.id, arg)
		return


func _lonely(p: Node3D) -> float:
	var near := 99.0
	for o in main.players.values():
		if o != p and o.is_active():
			near = minf(near, o.global_position.distance_to(p.global_position))
	return minf(near, 30.0) / 30.0 + (1.0 - heat.get(p.id, 0.0)) * 0.6 + randf() * 0.3


## Где это случится. INF: сейчас не подходит.
func _place(kind: String, p: Node3D, dark: bool) -> Vector3:
	var at: Vector3 = p.global_position
	var fwd: Vector3 = (-p.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
	var inside: bool = main.world._is_indoors(at)
	match kind:
		"steps", "breath", "whisper", "tap":
			return at if _lonely(p) > 0.35 or main.players.size() == 1 else Vector3.INF
		"hum":
			return at - fwd.rotated(Vector3.UP, randf_range(-0.8, 0.8)) * 14.0 if not dark else Vector3.INF
		"dot":
			return at if main.gear.has(p.id, "map") else Vector3.INF
		"window":
			return at + fwd * 5.0 if inside and not dark else Vector3.INF
		"double", "watcher", "runner":
			if dark:
				return Vector3.INF
			for i in 14:
				var q := at + fwd.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * randf_range(8.0, 17.0)
				q.y = main.world.height(q.x, q.z)
				if main.world.nav.is_free(q) and main.world._is_indoors(q) == inside and (kind != "runner" or not inside):
					return q
			return Vector3.INF
		"perch":                                   # на краю крыши
			if inside:
				return Vector3.INF
			for i in 16:
				var q := at + fwd.rotated(Vector3.UP, randf_range(-0.9, 0.9)) * randf_range(9.0, 20.0)
				var y := _roof(q)
				if y > 2.4 and y < 7.5:
					return Vector3(q.x, y, q.z)
			return Vector3.INF
		"ceiling":
			if not inside or not dark:
				return Vector3.INF
			var top := _above(at + fwd * 4.5)
			return top if top != Vector3.INF and top.y - at.y > 2.2 and top.y - at.y < 4.5 else Vector3.INF
		"blackout":
			return at if main.story.torches and p.torch_on and _lonely(p) > 0.3 else Vector3.INF
		"sob":
			return at + fwd.rotated(Vector3.UP, 1.7) * 7.0 if inside else Vector3.INF
		"roof", "knock":
			return at if inside and not main.world.Camp.place_at(at) in ["Буровой корпус", "Котельная", "Гараж"] else Vector3.INF
		"creak", "slam":
			return _door_near(at, kind == "slam")
		"burst", "flicker":
			for l in main.world._lights:
				if l.on and l.pos.distance_to(at) < 9.0 and l.pos.distance_to(at) > 2.5:
					return l.pos
			return Vector3.INF
		"fall", "fly", "stool":
			for i in main.things.items.size():
				var b: RigidBody3D = main.things.items[i]
				var ok: bool = b.get_meta("kind") == "stool" if kind == "stool" else b.global_position.y - main.world.height(b.global_position.x, b.global_position.z) > 0.6
				if ok and b.visible and b.freeze and not main.things.held.values().has(i) and b.global_position.distance_to(at) < 9.0 and b.global_position.distance_to(at) > 2.0:
					return b.global_position
			return Vector3.INF
		"coat":
			var c: Vector3 = main.world.spots["coats"]
			return c if main.story.step > main.story.Step.COATS and not main.players.values().any(func(o): return o.global_position.distance_to(c) < 11.0) else Vector3.INF
		"hush":
			return main.world.spots["music"] if main.world._music.playing and at.distance_to(main.world.spots["music"]) < 24.0 else Vector3.INF
		"phone":
			return main.world.spots["phone"] if not _picked and _ring <= 0.0 and at.distance_to(main.world.spots["phone"]) < 26.0 else Vector3.INF
		"rat":
			return at + fwd * 5.0 if inside else Vector3.INF
	return Vector3.INF


## Высота крыши над точкой, 0: крыши нет.
func _roof(q: Vector3) -> float:
	var hit: Dictionary = main.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 14.0, q, 1))
	return hit.position.y - main.world.height(q.x, q.z) if hit and hit.normal.y > 0.7 else 0.0


func _above(q: Vector3) -> Vector3:
	var hit: Dictionary = main.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q + Vector3.UP * 5.0, 1))
	return hit.position if hit and hit.normal.y < -0.7 else Vector3.INF


func _door_near(at: Vector3, open: bool) -> Vector3:
	for d in main.things.doors:
		var gap: float = d.mid.distance_to(at)
		if d.open == open and not d.locked and gap > 2.6 and gap < 11.0:
			return d.mid
	return Vector3.INF


# --- Что происходит -----------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _do(kind: String, at: Vector3, who: int, arg: int) -> void:
	if not main.playing or not main.story.active:
		return
	var w: Node3D = main.world
	var sc: Node3D = main.story.scares
	var me: Node3D = main.local_player()
	var close: bool = me != null and me.global_position.distance_to(at) < 16.0
	match kind:
		"steps":
			_behind = {"left": 7, "next": 0.0, "gap": 3.6, "yaw": me.rotation.y}
		"breath":
			sc.hit("breath", -5.0)
			sc._dark = maxf(sc._dark, 0.45)
		"whisper":
			var line: String = ["w_here", "w_turn", "w_dont", "w_hush", "w_nothim", "w_count", "w_stay"][arg % 7]
			main.story.play_line(line, me.camera.global_transform * Vector3([-0.5, 0.5][arg % 2], 0.0, 0.35), "", 9.0)
			sc._dark = maxf(sc._dark, 0.35)
		"tap":
			sc.hit("rustle", -4.0, 0.7)
			sc.shake(0.22)
			_later(0.7, func(): sc.hit("breath", -11.0))
		"window":
			for i in 3:
				_later(i * 0.42, func(): w.sound_at("glassknock_%d" % i, at + Vector3.UP * 1.6, 2.0, 24.0))
			_later(2.1, func(): w.weather.strike(Vector3(at.x - me.global_position.x, 3.0, at.z - me.global_position.z).normalized(), 1.4, false))
			_later(2.12, func(): sc.figure("still", at + (at - me.global_position).normalized() * 3.0, -1, 1.1))
		"double":
			var others: Array = main.players.values().filter(func(o): return o != me)
			sc.figure("still", at, others[arg % others.size()].id if others.size() else me.id, 9.0)
		"blackout":
			me._cut = 1.7                               # фонарь гаснет сам и загорается снова
			sc.hit("click", -8.0)
			_later(1.66, func():
				var f: Vector3 = (-me.camera.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
				sc.figure("still", me.global_position + f * 3.0, -1, 0.42)
				sc.hit("sting", -2.0)
				sc.shake(0.5)
				sc._dark = 0.8)
		"perch":
			var away := (at - me.global_position) * Vector3(1, 0, 1)
			sc.crawl(at, at + away.normalized() * 5.0, Vector3.UP, 14.0, 5.5)
			w.sound_at("chitter", at, 4.0, 40.0)
		"ceiling":
			var side: Vector3 = me.global_transform.basis.x * (1.0 if arg % 2 else -1.0)
			sc.crawl(at - side * 2.6, at + side * 2.6, Vector3.DOWN, 0.0, 4.2)
			sc._dark = maxf(sc._dark, 0.5)
		"dot":
			main.gear.ghost = me.global_position + me.global_transform.basis.z * 3.0
			_later(12.0, func(): main.gear.ghost = Vector3.INF)
		"hum":
			w.sound_at("song", at + Vector3.UP * 1.6, -9.0, 34.0)
		"sob":
			w.sound_at("sob", at + Vector3.UP, -3.0, 22.0)
		"watcher":
			if who == multiplayer.get_unique_id():
				sc.watcher(at)
		"roof":
			for i in 7:
				_later(i * 0.62, func(): w.sound_at("step_metal_%d" % (i % 8), at + Vector3(-3.0 + i * 1.0, 3.6, 0.4), 1.0, 26.0, 0.72))
			if multiplayer.is_server() and main.story.grisha.let_out and arg % 2 == 0:
				_later(6.4, func(): main.story.grisha.say("g_roof"))
		"knock":
			w.sound_at("knock_0", at + Vector3(2.0, 1.3, 0), 1.0, 30.0)
			_later(3.4, func(): w.sound_at("knock_1", at + Vector3(-2.0, 1.3, 0), 3.0, 34.0))
		"creak", "slam":
			if multiplayer.is_server():
				for i in main.things.doors.size():
					if main.things.doors[i].mid.distance_to(at) < 0.2:
						main.things._door.rpc(i, kind == "creak", kind == "slam")
		"burst", "flicker":
			for l in w._lights:
				if l.pos.distance_to(at) < 0.2:
					if kind == "flicker":
						l.buzz = 2.6
						var was: bool = l.old
						l.old = true
						w.sound_at("spark", l.pos, -10.0, 24.0)
						_later(3.0, func(): l.old = was)
					else:
						l.on = false
						l.level = 0.0
						w.sound_at("glass", l.pos, 2.0, 40.0)
						w.sound_at("spark", l.pos, 2.0, 40.0)
						_later(45.0, func(): l.on = main.story.step < main.story.Step.BREAK)
						if close:
							sc.shake(0.4)
		"fall", "fly", "stool":
			if multiplayer.is_server():
				for b in main.things.items:
					if b.global_position.distance_to(at) < 0.05:
						b.freeze = false
						b.sleeping = false
						var side := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
						b.linear_velocity = side * {"fall": 1.5, "fly": 7.0, "stool": 3.6}[kind] + Vector3.UP * {"fall": 0.4, "fly": 2.6, "stool": 0.2}[kind]
						break
		"runner":
			var side: Vector3 = (at - main.players[who].global_position).cross(Vector3.UP).normalized() * (9.0 if arg % 2 else -9.0) if main.players.has(who) else Vector3.RIGHT
			sc.runner(at - side, at + side)
		"coat":
			for c in w.plan.coats:
				if c.visible:
					c.visible = false
					break
		"hush":
			w.music(false)
			_later(9.0, func():
				if main.story.step < main.story.Step.BREAK:
					w.music(true))
		"phone":
			_ring = 26.0
			_ring_step = 0.0
		"rat":
			_rat(at, arg)


func _later(sec: float, what: Callable) -> void:
	var w: Node3D = main.world
	get_tree().create_timer(sec).timeout.connect(func():
		if main.playing and main.world == w and main.story.active:
			what.call())


func _rat(at: Vector3, arg: int) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Look.prop("rat", [[Vector3(0.05, 0.20, 0.035), Vector3(0, 0.045, 0), "black", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.035, 0.09, 0.008), Vector3(0, 0.05, -0.14), "black", Vector3(-PI / 2, 0, 0), "o"], [Vector3(0.006, 0.22, 0.003), Vector3(0, 0.03, 0.2), "seat", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.02, 0.025, 0.006), Vector3(0.025, 0.09, -0.10), "seat"], [Vector3(0.02, 0.025, 0.006), Vector3(-0.025, 0.09, -0.10), "seat"]])
	main.world.add_child(m)
	var a := float(arg % 628) / 100.0
	m.global_position = Vector3(at.x, main.world.height(at.x, at.z) + 0.05, at.z)
	_rats.append({"node": m, "dir": Vector3(cos(a), 0, sin(a)), "time": 0.0})
	main.world.sound_at("squeak", m.global_position, 0.0, 16.0)
	main.world.sound_at("scurry", m.global_position, -4.0, 14.0)


# --- Крупные ---------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _bolt(from: Vector3, fwd: Vector3) -> void:
	var w: Node3D = main.world
	var sc: Node3D = main.story.scares
	for i in 3:
		_later(i * 2.3, func():
			w.weather.strike(Vector3(fwd.x, 0.35, fwd.z), 0.35 if i == 2 else 1.6, false)
			var at: Vector3 = from + fwd * float([30.0, 15.0, 5.0][i])
			at.y = w.height(at.x, at.z)
			sc.figure("flash", at, 0, 0.62)
			if i == 2:
				sc.hit("scream_%d" % (randi() % 3), 2.0)
				sc.hit("sting", 0.0)
				sc.shake(0.9)
				sc._dark = 1.0)


## Записка опущена, а за ней кто-то есть. Один раз за главу.
func note_closed() -> void:
	_notes_read += 1
	if _note_done or _notes_read < 2 or main.story.step >= main.story.Step.BREAK or randf() > 0.5:
		return
	_note_done = true
	main.story.scares.lunge(2.6)
	request_rest.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_rest() -> void:
	if multiplayer.is_server():
		_rest = randf_range(REST.x, REST.y)
		stir(main._sender(), 0.7)


## Свет вспыхнул, и он стоит рядом. Погас, загорелся, и никого.
@rpc("authority", "call_local", "reliable")
func doorway(at: Vector3) -> void:
	main.story.scares.figure("lit", at, 0, 0.55)
	main.story.scares.hit("sting", 0.0)
	main.story.scares.shake(0.5)


# --- Ползун ---------------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _crawler_wakes() -> void:
	if is_instance_valid(crawler):
		crawler.set_physics_process(true)


@rpc("authority", "unreliable")
func crawler_at(pos: Vector3, yaw: float, act: int, prey: int) -> void:
	if is_instance_valid(crawler):
		crawler.sync(pos, yaw, act, prey)


@rpc("authority", "call_local", "reliable")
func crawler_sound(what: String, at: Vector3) -> void:
	if main.playing and what in ["chitter", "hiss", "wail"]:
		main.world.sound_at(what, at + Vector3.UP * 0.6, 3.0, 40.0)


## Прыгнул на игрока: фонарь у того гаснет, остальные слышат визг.
@rpc("authority", "call_local", "reliable")
func crawler_jump(id: int) -> void:
	if not main.playing or not main.players.has(id):
		return
	var p: Node3D = main.players[id]
	main.world.sound_at("wail", p.global_position + Vector3.UP, 6.0, 70.0)
	p._cut = 7.0
	if p.is_local():
		main.story.scares.lunge(1.6, "crawler")
		main.ui.flash("Он боится света. F: мёртвый фонарь вспыхнет на миг", 6.0)
	if multiplayer.is_server():
		_rest = maxf(_rest, 20.0)


# --- Фантомы ------------------------------------------------------------------------------

func _call_phantom(here: Array) -> bool:
	here = here.duplicate()
	here.shuffle()
	for victim in here:
		if _lonely(victim) < 0.42 and main.players.size() > 1:
			continue
		var others: Array = here.filter(func(o): return o != victim and o.global_position.distance_to(victim.global_position) > 15.0)
		var who: Node3D = others.pick_random() if others.size() else (victim if main.players.size() == 1 else null)
		if not who:
			continue
		var at := Phantom.birthplace(main, victim)
		if at == Vector3.INF:
			continue
		_phantom_go.rpc(who.id, victim.id, at)
		return true
	return false


@rpc("authority", "call_local", "reliable")
func _phantom_go(who: int, victim: int, at: Vector3) -> void:
	if not main.playing or not main.players.has(who):
		return
	if is_instance_valid(phantom):
		phantom.queue_free()
	phantom = Phantom.new()
	phantom.name = "Phantom"
	phantom.main = main
	phantom.who = who
	phantom.victim = victim
	main.world.add_child(phantom)
	phantom.global_position = at


@rpc("authority", "unreliable")
func phantom_at(pos: Vector3, yaw: float, pitch: float) -> void:
	if is_instance_valid(phantom):
		phantom.sync(pos, yaw, pitch)


@rpc("authority", "call_local", "reliable")
func phantom_end(caught: int) -> void:
	if is_instance_valid(phantom):
		phantom.finish(caught)


## Фраза настоящего игрока, но из чужого рта. Шлёт её компьютер самого игрока.
@rpc("any_peer", "call_local", "reliable")
func phantom_voice(data: PackedByteArray) -> void:
	if is_instance_valid(phantom) and main.playing and main.Codec.is_valid(data) and main._sender() == phantom.who:
		phantom.hear(data)


@rpc("authority", "call_local", "reliable")
func phantom_speak() -> void:
	if is_instance_valid(phantom) and phantom.who == multiplayer.get_unique_id():
		phantom.send_phrase()


# --- Каждый кадр ----------------------------------------------------------------------------

func _closet_step(delta: float, here: Array) -> void:
	var at: Vector3 = main.world.spots["closet"]
	var near := 99.0
	for p in here:
		near = minf(near, p.global_position.distance_to(Vector3(at.x, p.global_position.y, at.z)))
	if near < 6.0 and _rest <= 0.0:
		_closet.time += delta
		if _closet.time > 4.5 and near < 2.6:
			_closet_done = true
			_closet_open.rpc()
		elif fmod(_closet.time, 1.5) < delta:
			_closet_shake.rpc()


@rpc("authority", "call_local", "reliable")
func _closet_shake() -> void:
	if _closet.is_empty():
		return
	main.world.sound_at("knock_%d" % (randi() % 2), main.world.spots["closet"], -5.0, 16.0, 1.4)
	var t: Tween = _closet.door.create_tween()
	for i in 4:
		t.tween_property(_closet.door, "rotation:y", -PI / 2.0 - 0.06 * (1 - i % 2), 0.05)


@rpc("authority", "call_local", "reliable")
func _closet_open() -> void:
	_closet_done = true
	_wait = maxf(_wait, 12.0)
	main.world.sound_at("slam", main.world.spots["closet"], -2.0, 30.0, 1.3)
	_closet.door.create_tween().tween_property(_closet.door, "rotation:y", -PI / 2.0 - 1.9, 0.16)
	var t: Tween = _closet.mop.create_tween()
	t.tween_property(_closet.mop, "rotation:z", 1.35, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(_closet.mop, "position", _closet.mop.position + Vector3(-0.85, -0.82, 0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_later(0.42, func(): main.world.sound_at("clank_0", main.world.spots["closet"], 0.0, 24.0))
	if multiplayer.is_server() and main.story.grisha.let_out:
		_later(1.0, func(): main.story.grisha.say("g_broom"))


## Телефон в кабинете: снять трубку.
func look(p: Node3D) -> void:
	if _ring > 0.0 and p.global_position.distance_to(main.world.spots["phone"] * Vector3(1, 0, 1)) < 2.0:
		p.hint = "E: снять трубку"
		if Input.is_action_just_pressed("use"):
			p.hands.reach()
			request_pick.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_pick() -> void:
	if multiplayer.is_server() and _ring > 0.0:
		_pick.rpc(randi() % 3)


@rpc("authority", "call_local", "reliable")
func _pick(how: int) -> void:
	_ring = 0.0
	_picked = true
	var at: Vector3 = main.world.spots["phone"]
	main.world.sound_at("click", at, 0.0, 14.0)
	if how == 2:                                   # обманка: просто гудок
		_later(1.0, func(): main.world.sound_at("beep", at, -8.0, 9.0, 0.6))
	else:
		_later(1.4, func(): main.world.sound_at("breath", at, 0.0, 9.0))
		_later(3.6, func(): main.story.play_line(["w_count", "w_door"][how], at, "", 10.0))


func _process(delta: float) -> void:
	if not main.playing or not main.story.active:
		return
	var w: Node3D = main.world
	var me: Node3D = main.local_player()
	if _ring > 0.0:
		_ring -= delta
		_ring_step -= delta
		if _ring_step <= 0.0:
			_ring_step = 2.9
			w.sound_at("phone", w.spots["phone"], 2.0, 44.0)
	for r in _rats.duplicate():
		r.time += delta
		r.node.global_position += r.dir * delta * 4.2
		r.node.rotation.y = atan2(-r.dir.x, -r.dir.z) + sin(r.time * 30.0) * 0.2
		if not w.nav.is_free(r.node.global_position + r.dir * 0.4):
			r.dir = r.dir.rotated(Vector3.UP, 1.9)
		if r.time > 3.0:
			r.node.queue_free()
			_rats.erase(r)
	if _behind.size() and me and me.is_active():       # чужие шаги в такт, пока не обернёшься
		_behind.next -= delta
		if absf(wrapf(me.rotation.y - _behind.yaw, -PI, PI)) > 1.7 or _behind.left <= 0:
			_behind.clear()
		elif _behind.next <= 0.0:
			_behind.next = 0.46
			_behind.left -= 1
			_behind.gap = maxf(1.1, _behind.gap - 0.4)
			var at: Vector3 = me.global_position + me.global_transform.basis.z * _behind.gap
			w.sound_at(Sfx.any(w.step_kind(at), 8), at + Vector3.UP * 0.1, 2.0, 14.0, 0.9)
