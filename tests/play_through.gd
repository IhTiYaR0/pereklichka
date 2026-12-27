extends SceneTree
## Сам проходит первый уровень теми же кнопками, что и человек. Можно смотреть на экране:
## play.bat -s tests/play_through.gd
## Без окна: godot --headless --fixed-fps 60 --path . -s tests/play_through.gd

const LIMIT := 1500.0
var main: Node
var p: Node3D
var s: Node
var t: Node
var time := 0.0
var look_at := Vector3.INF      # куда смотреть, если не по дороге
var caught := 0
var hand: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func tick() -> void:
	await physics_frame
	if int(time / 15.0) != int((time + 0.0167) / 15.0) and OS.get_cmdline_user_args().size() > 1:
		print("      ", p.global_position.round(), " шаг ", s.step, " рука ", t.holding(p.id), " «", p.hint, "» монстр ", main.monster.global_position.round() if main.monster.visible else "нет")
	time += 1.0 / Engine.physics_ticks_per_second


func pause(sec: float) -> void:
	var till := time + sec
	while time < till and main.playing:
		_turn(look_at)
		await tick()


func note(text: String) -> void:
	print("%5.0f c  %s" % [time, text])


## Плавно повернуть голову к точке.
func _turn(at: Vector3, fast := 5.0) -> void:
	if at == Vector3.INF or not p.is_active():
		return
	var d: Vector3 = at - p.camera.global_position
	var k := 1.0 - exp(-fast / Engine.physics_ticks_per_second)
	p.rotation.y = lerp_angle(p.rotation.y, atan2(-d.x, -d.z), k)
	p._pitch = lerpf(p._pitch, clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.2), k)
	p.camera.rotation.x = p._pitch


func _steer(to: Vector2) -> void:
	var v := Vector3(to.x, 0, to.y).limit_length(1.0) * p.global_transform.basis
	for a in [["left", -v.x], ["right", v.x], ["forward", -v.z], ["back", v.z]]:
		if a[1] > 0.02:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])


func stop() -> void:
	for a in ["left", "right", "forward", "back", "run", "crouch"]:
		Input.action_release(a)


func tap(action: String) -> void:
	Input.action_press(action)
	await tick()
	await tick()
	Input.action_release(action)
	await tick()


func flat(at: Vector3) -> float:
	return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()


## Дойти до места. near: на сколько подойти. how: walk, run, sneak.
func walk(at: Vector3, near := 1.6, how := "walk", limit := 150.0, until := Callable()) -> bool:
	var path := PackedVector2Array()
	var next := 0
	var again := 0.0
	var till := time + limit
	var stuck := 0.0
	var last := p.global_position
	while main.playing and time < till and flat(at) > near:
		if until.is_valid() and until.call():
			break
		if not p.is_active():
			stop()
			await _get_up()
			again = 0.0
			continue
		again -= 1.0 / Engine.physics_ticks_per_second
		if again <= 0.0:
			again = 0.6
			path = main.world.nav.find_path(p.global_position, at)
			next = 0
		var here := Vector2(p.global_position.x, p.global_position.z)
		while next < path.size() - 1 and here.distance_to(path[next]) < 0.8:
			next += 1
		var goal := path[next] if next < path.size() else Vector2(at.x, at.z)
		if path.is_empty() or here.distance_to(path[-1]) < 0.8:
			goal = Vector2(at.x, at.z)
		var far := path[mini(next + 5, path.size() - 1)] if path.size() else goal
		_turn(Vector3(far.x, p.global_position.y + 1.45, far.y), 3.0)
		_steer((goal - here).normalized())
		var m = main.monster
		var close: bool = m.visible and m.global_position.distance_to(p.global_position) < 15.0
		if how == "sneak" and close:
			Input.action_press("crouch")
		else:
			Input.action_release("crouch")
		if how == "run":
			Input.action_press("run")
		else:
			Input.action_release("run")
		if await _door(goal):
			again = 0.0
		stuck = stuck + 1.0 / Engine.physics_ticks_per_second if p.global_position.distance_to(last) < 0.25 else 0.0
		if p.global_position.distance_to(last) >= 0.25:
			last = p.global_position
		if stuck > 1.5:                      # упёрся: шаг вбок и прыжок
			stuck = 0.0
			var side: Vector2 = (goal - here).normalized().orthogonal() * (1.0 if randf() < 0.5 else -1.0)
			for i in 25:
				_steer(side)
				await tick()
			await tap("jump")
			again = 0.0
		await tick()
	stop()
	return flat(at) <= near + 0.1


## Закрытая дверь на пути: остановиться, посмотреть, открыть.
func _door(goal: Vector2) -> bool:
	for d in t.doors:
		var gap := Vector2(d.mid.x - p.global_position.x, d.mid.z - p.global_position.z)
		var ahead := (goal - Vector2(p.global_position.x, p.global_position.z)).normalized()
		if d.open or d.locked or gap.length() > 1.9 or gap.normalized().dot(ahead) < 0.3:
			continue
		stop()
		for i in 60:
			_turn(d.mid + Vector3.UP * 1.3, 7.0)
			await tick()
			if p.hint == "E: открыть дверь" and i > 20:
				break
		await tap("use")
		await pause(0.9)
		return true
	return false


func _get_up() -> void:
	if p.grabbed or p.carried:
		await tick()
		return
	if p.downed:
		caught += 1
		note("поймал, лежу на койке")
		var till := time + 25.0
		await pause(2.5)
		till = time + 70.0
		var way := PackedVector2Array()
		var next := 0
		while p.downed and time < till and main.playing:      # та сторона: дойти до своей койки
			var o = main.other
			if not o.on:
				await tick()
				continue
			var from: Vector3 = o.body.global_position
			if int(time * 60.0) % 20 == 0 or way.is_empty():
				way = main.world.nav.find_path(from, p.global_position)
				next = 0
			while next < way.size() - 1 and Vector2(from.x, from.z).distance_to(way[next]) < 0.7:
				next += 1
			var to := way[next] if way.size() > 1 else Vector2(p.global_position.x, p.global_position.z)
			p.rotation.y = lerp_angle(p.rotation.y, atan2(from.x - to.x, from.z - to.y), 0.12)
			if o.hint == "E: открыть дверь" and int(time * 60.0) % 100 == 0:
				await tap("use")
			if o.hint.begins_with("Держи"):
				Input.action_release("forward")
				Input.action_press("use")
			else:
				Input.action_release("use")
				Input.action_press("forward")
			await tick()
		stop()
		Input.action_release("use")
		note("вернулся" if not p.downed else "НЕ ВЕРНУЛСЯ")
	await tick()


## Посмотреть на вещь и нажать E, пока не получится.
func press(at: Vector3, hint: String, done: Callable) -> void:
	for n in 5:
		look_at = at
		await pause(0.9)
		if p.hint.begins_with(hint):
			await tap("use")
		for i in 20:
			if done.call():
				look_at = Vector3.INF
				return
			await tick()
		await walk(at, 1.0, "walk", 3.0)
	look_at = Vector3.INF


## Этап сюжета руками: найти вещь, принести, подойти, крутить, тянуть, качать.
func job(how := "walk") -> void:
	var now: int = s.step
	while main.playing and s.step == now:
		if not main.work.busy():
			await tick()
			continue
		if not p.is_active():
			await _get_up()
			continue
		var left: Array = main.work.now()
		var id: String = left[0]
		if id.begins_with("knife"):
			if s.knob >= main.gear.order.size():
				await tick()
				continue
			id = "knife%d" % main.gear.order[s.knob]
		var part = main.work.parts[id]
		if t.holding(p.id) != "" and t.holding(p.id) != part.need:
			t.release(p, false)
			await pause(0.3)
		if part.need != "" and t.holding(p.id) != part.need:
			await take(part.need, p.global_position)
			if t.holding(p.id) != part.need:
				await tick()
				continue
		if part.pair != "" and main.work.parts[part.pair].value < 0.8:       # один: сперва накачать или отпустить тормоз
			part = main.work.parts[part.pair]
			id = part.id
		var at: Vector3 = hand.front(id, 1.0)
		var calm: bool = not main.monster.visible or main.monster.global_position.distance_to(p.global_position) > 26.0
		await walk(at, 3.2, "walk" if calm else how, 40.0)
		await walk(at, 0.45, how, 6.0, func(): return not id.begins_with("knife") and p.camera.global_position.distance_to(part.shape.global_position) < 1.75)
		stop()
		look_at = part.shape.global_position
		await pause(0.6)
		look_at = Vector3.INF
		if p.is_active() and main.work.now().has(id):
			var t0 := Engine.get_physics_frames()
			await hand.do(id, 14.0)
			time += (Engine.get_physics_frames() - t0) / 60.0


func take(kind: String, near: Vector3) -> void:
	var best: RigidBody3D
	for b in t.items:
		if b.global_position.distance_to(Vector3(-11, 1, 46)) < 3.5:      # в проходную бот не пролезает, человек пройдёт
			continue
		if b.get_meta("kind") == kind and b.visible and (not best or b.global_position.distance_to(near) < best.global_position.distance_to(near)):
			best = b
	if not best:
		return
	await walk(best.global_position, 2.6, "walk" if s.step < s.Step.BREAK else "sneak")
	await walk(best.global_position, 1.0, "walk", 5.0, func(): return p.camera.global_position.distance_to(best.global_position) < 1.75)
	stop()
	await press(best.global_position, "E: взять", func(): return t.holding(p.id) == kind)


func throw_to(at: Vector3) -> void:
	if t.holding(p.id) == "":
		return
	look_at = at
	await pause(0.7)
	await tap("throw")
	look_at = Vector3.INF
	await pause(0.5)


func step_is(want: int, limit: float) -> void:
	var till := time + limit
	while main.playing and s.step < want and time < till:
		_turn(look_at)
		await tick()


func _run() -> void:
	var shown := DisplayServer.get_name() != "headless"
	seed(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() else 7)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	if shown:
		root.title = "Скважина: прохождение"
		root.set_disable_input(true)         # мышь и кнопки человека не мешают
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	main.play_solo()
	s = main.story
	t = main.things
	p = main.local_player()
	hand = load("res://tests/worker.gd").new(main)
	var w = main.world
	var Step: Dictionary = s.Step
	await step_is(Step.CANTEEN, 90.0)
	note("приехали")
	var from := OS.get_cmdline_user_args().find("from")          # -- 7 dbg from TAPE: начать с этого шага
	if from >= 0:
		s._chosen(true)
		s.go(Step[OS.get_cmdline_user_args()[from + 1]])
		p.global_position = Vector3(24, 0.1, 18)
		await pause(1.0)
	if s.step == Step.CANTEEN:
		await pause(2.0)
		await job()
		note("чайник")
	if s.step == Step.COATS:
		await pause(1.0)
		await job()
		note("куртки")
		await pause(1.0)
	if s.step == Step.STORE:
		await walk(Vector3(-37.0, 0, -1.0), 1.0)
		look_at = Vector3(-35.4, 1.5, -1.0)
		while main.playing and not s._asked:
			await tick()
		look_at = Vector3.INF
		await job()
		note("склад")
	if s.step == Step.POWER:
		await job()
		note("генератор")
	if s.step == Step.BREAKER:                       # прочитать порядок в стороне, запомнить и включить
		await walk(Vector3(31.0, 0, 18.0), 1.0)
		Input.action_press("plan")
		await pause(3.0)
		Input.action_release("plan")
		await job()
		note("щит")
	await pause(1.5)
	await job()
	note("запись")
	look_at = w.spots["tape"]
	await step_is(Step.VAN, 60.0)
	look_at = Vector3.INF
	await walk(w.spots["van"], 6.0, "run", 120.0, func(): return s.step != Step.VAN)
	await step_is(Step.ROAD, 5.0)
	note("машины нет")
	await walk(Vector3(0, 0, 77), 1.5, "walk", 90.0, func(): return s.step != Step.ROAD)
	while main.playing and s.step == Step.ROAD:      # дальше края карты проходов просто прямо
		_turn(p.global_position + Vector3(0, 1.4, 20))
		_steer(Vector2(0, 1))
		await tick()
	stop()
	note("вернулись на станцию")
	await pause(1.5)
	await job("sneak")
	note("ток есть")
	await job("sneak")
	note("лифт едет")
	# Переждать подальше от шахты. Застрянет: вернуться и дёрнуть рычаг
	await walk(Vector3(-15, 0, -30), 1.5, "sneak", 60.0, func(): return s.step != Step.WAIT or s.stuck)
	Input.action_press("crouch")
	while main.playing and s.step == Step.WAIT and not s.stuck:
		if not p.is_active():
			await _get_up()
		await tick()
	await job("sneak")
	look_at = Vector3.INF
	note("лифт приехал, монстр в %.0f м" % main.monster.global_position.distance_to(p.global_position))
	while main.playing and s.step == Step.INSIDE:
		await walk(Vector3(0, 0, -41), 0.5, "sneak", 60.0)
		await pause(0.6)
		if p.is_active() and s.in_cage(p):
			await hand.do("cage_door", 6.0)
		await tick()
	note("вниз")
	look_at = Vector3(0, -2, -46)
	while main.playing and time < LIMIT:
		await tick()
	stop()
	note("ИТОГ: %s, поймал %d раз" % ["ПРОШЁЛ" if s.step == Step.DONE else "НЕ ДОШЁЛ, шаг %d" % s.step, caught])
	if not shown:
		quit(0 if s.step == Step.DONE else 1)
