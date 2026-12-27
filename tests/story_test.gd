extends SceneTree
## Проходит первый уровень «Скважины» от машины до лифта.
## godot --headless --fixed-fps 60 --path . -s tests/story_test.gd

var main: Node
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call() and t < limit:
		await wait(0.1)
		t += 0.1
	return cond.call()


## Пройти этап руками: каждое дело, какое сейчас можно. Нужную вещь даём в руку. only: сколько дел сделать.
func work(only := 99) -> void:
	var p = main.local_player()
	var now: int = main.story.step
	var n := 0
	while main.work.busy() and main.story.step == now and n < only:
		var id: String = main.work.now()[0]
		var part = main.work.parts[id]
		if part.need != "" and main.things.holding(1) != part.need:
			main.things._taken(main.things.find(part.need), 1)
		if part.pair != "":
			p.global_position = hand.front(part.pair)
			p.velocity = Vector3.ZERO
			await wait(0.15)
			check("руками за напарника: %s" % main.work.parts[part.pair].label, await hand.do(part.pair))
		p.global_position = hand.front(id)
		p.velocity = Vector3.ZERO
		await wait(0.15)
		var ok: bool = await hand.do(id)
		check("руками: %s" % part.label, ok)
		n += 1
		if not ok:
			print("      подсказка «", p.hint, "» стою ", p.global_position, " вещь ", part.global_position, " луч ", main.things._ray(p).get("collider"), " сделано ", part.value)
			return
	await wait(0.3)


var hand: RefCounted


func w_y(at: Vector3) -> float:
	return 3.8 if at.x > 31.0 and at.z < -5.0 else 0.2


func _run() -> void:
	seed(2)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	main.play_solo()
	var s = main.story
	var Step: Dictionary = s.Step
	hand = load("res://tests/worker.gd").new(main)
	s.speed = 0.12
	var w = main.world
	var p = main.local_player()
	check("начинаем в машине", s.active and w.riding and s.step == Step.DRIVE)
	await wait(0.3)
	check("сидит в машине", p.global_position.distance_to(w.RIDE) < 3.0)
	# Любое место станции достижимо для монстра
	for n: String in ["tea", "coats", "generator", "tape", "lever", "van"]:
		var path: PackedVector2Array = w.nav.find_path(Vector3(0, 0, 30), w.spots[n])
		var gap := 99.0 if path.is_empty() else path[-1].distance_to(Vector2(w.spots[n].x, w.spots[n].z))
		check("дойти можно: %s" % n, gap < 2.6)
	check("Вера ждёт имена", await until(func(): return s.naming, 12.0))
	for d in main.Codec.test_phrase(40):
		main._on_my_voice(d, 0.5)
		s._on_voice(d, 0.5)
	check("приехали, столовая", await until(func(): return s.step == Step.CANTEEN, 12.0) and not w.riding)
	check("голос запомнен", main.mic.name_clip.size() == 40)
	await wait(0.5)
	check("стоит у машины", p.global_position.distance_to(w.spawn) < 4.0 and w.van.visible)
	check("в столовой горит свет", w._lights.any(func(l): return l.on) and not w._lights.all(func(l): return l.on))
	check("метка ведёт к делу", s.target().distance_to(w.spots["tea"]) < 12.0 and s.goal().contains("чайник"))
	check("монстра ещё нет", not main.monster.visible)
	await work()
	check("столовую осмотрели, теперь куртки", s.step == Step.COATS)
	check("курток четырнадцать", w.plan.coats.size() == 14)
	await work()
	await wait(0.2)
	check("ключ нашли, теперь стук", s.step == Step.STORE)
	p.global_position = Vector3(-37.0, 0.1, -1.0)
	check("за дверью спросили", await until(func(): return s._asked, 3.0))
	check("дверь заперта", main.things.doors[s._store_door()].locked)
	check("ждёт решения", await until(func(): return p.hint.begins_with("Отпереть"), 8.0))
	check("замок можно крутить", await until(func(): return main.work.now().has("store_lock"), 2.0))
	await work()
	check("выпустили, идёт с нами", await until(func(): return s.grisha.let_out and s.grisha.mood == 1, 2.0) and not main.things.doors[s._store_door()].locked)
	check("теперь генератор", await until(func(): return s.step == Step.POWER, 5.0))
	check("роли розданы, у одного все", ["radio", "lamp", "mic", "map"].all(func(x): return main.gear.has(1, x)))
	check("без канистры говорит, где искать", s.goal().contains("канистр") or s.goal().contains("рукоятк") or s.goal().contains("крышку"))
	await work()
	await wait(0.3)
	check("топливо и рукоятка потрачены", main.things.holding(1) == "" and main.work.parts["crank"].mover.visible)
	check("теперь щит", s.step == Step.BREAKER and main.gear.order.size() == 4)
	await work(3)
	check("предохранители на месте", main.work.now().has("knife1"))
	p.global_position = Vector3(w.spots["breaker"].x, 0.2, w.spots["breaker"].z - 1.2)
	await wait(0.2)
	Input.action_press("plan")
	await wait(0.1)
	check("у щита план не раскрыть", not main.gear._map.visible)
	p.global_position = Vector3(30.0, 0.2, 18.0)
	await wait(0.2)
	check("в стороне раскрывается", main.gear._map.visible)
	Input.action_release("plan")
	p.global_position = Vector3(w.spots["breaker"].x, 0.2, w.spots["breaker"].z - 1.2)
	await wait(0.2)
	var bad: int = main.gear.order[2]      # второй по счёту должен быть другой
	var press := func(i: int) -> void:
		p.global_position = hand.front("knife%d" % i)
		await wait(0.1)
		await hand.do("knife%d" % i, 3.0)
		await wait(0.1)
	await press.call(main.gear.order[0])
	check("первый верный", s.knob == 1)
	await press.call(bad)
	check("ошибка сбила порядок", s.knob == 0)
	for i in main.gear.order:
		await press.call(i)
	s.request_knife(1)                              # лишнее нажатие в конце ничего не ломает
	check("щит включён", await until(func(): return s.step == Step.TAPE, 3.0))
	await wait(3.0)
	check("свет по всей станции", w._lights.all(func(l): return l.on))
	# Все испуги срабатывают без ошибок
	for kind in main.fear.SMALL:
		main.fear._do(kind, p.global_position + Vector3(0, 0, -6), 1, 3)
		await wait(0.15)
	check("испугов разных %d" % main.fear.SMALL.size(), main.fear.SMALL.size() >= 25)
	await wait(1.0)
	for d in main.Codec.test_phrase(40):
		main._on_my_voice(d, 0.6)
	main._keep_phrase()
	var spot: Vector3 = main.fear.Phantom.birthplace(main, p)
	main.fear._phantom_go(1, 1, spot if spot != Vector3.INF else p.global_position + Vector3(8, 0, 0))
	await wait(0.4)
	main.fear.phantom_speak()
	check("фантом говорит моим голосом", await until(func(): return main.voices.has(main.PHANTOM_VOICE) and main.voices[main.PHANTOM_VOICE].packets > 5, 3.0))
	main.fear.phantom_end(0)
	await wait(0.5)
	await work()
	await wait(0.2)
	check("запись пошла", s.step == Step.BREAK)
	check("со дна отвечает мой голос", await until(func(): return main.voices.has(main.GHOST_VOICE) and main.voices[main.GHOST_VOICE].packets > 20, 8.0))
	check("свет и фонари погасли", await until(func(): return not s.torches and s.dark == 1.0, 12.0))
	check("теперь к машине", await until(func(): return s.step == Step.VAN, 12.0))
	check("машины нет", not w.van.visible)
	p.global_position = Vector3(0, 0.3, 42)
	check("нашли пустое место, идём по дороге", await until(func(): return s.step == Step.ROAD, 8.0))
	p.global_position = Vector3(0, 0.1, w.EDGE + 1.0)
	check("дорога вернула на станцию", await until(func(): return p.global_position.z < 0.0, 2.0))
	check("теперь лифт", await until(func(): return s.step == Step.RESTART, 3.0))
	check("он вышел", await until(func(): return main.monster.visible, 2.0) and main.monster.is_physics_processing())
	# Он слышит и идёт
	main.monster.state = main.monster.State.WANDER
	w.thunder_left = 0.0                          # в грозу он слышит хуже, гром тут случайный
	main.make_noise(p.global_position, 200.0, main.Kind.VOICE)
	check("слышит шум (состояние %d, гром ещё %.1f с, до него %.0f м)" % [main.monster.state, w.thunder_left, main.monster.global_position.distance_to(p.global_position)], main.monster.state == main.monster.State.HUNT)
	# Поймал: кладёт на койку, встать можно
	main.catch_player(1, 2)
	await wait(0.3)
	check("уложил на койку, игра идёт", p.downed and main.playing and w.Camp.place_at(p.global_position) == "Спальня")
	check("попал на ту сторону", main.other.on and is_instance_valid(main.other.body) and main.other.body.global_position.distance_to(p.global_position) > 8.0)
	await wait(1.0)
	check("там можно стоять", main.other.body.global_position.y > -1.0)
	main.other.request_haunt(-1, main.other.body.global_position)
	main.other.body.global_position = p.global_position + Vector3(1.9, 0.2, 0)
	await wait(0.2)
	Input.action_press("use")
	await until(func(): return not p.downed, 3.0)
	Input.action_release("use")
	await wait(0.2)
	check("вернулся, глаза свои", not main.other.on and p.camera.current)
	check("встал", not p.downed and w.Camp.place_at(p.global_position) == "Спальня")
	main.monster.set_physics_process(false)
	main.monster.global_position = Vector3(60, 0.1, 60)
	# Ползун: на свету замирает и удирает, в темноте прыгает
	var c: Node3D = main.fear.crawler
	check("ползун проснулся", c.is_physics_processing())
	p.global_position = Vector3(0, 0.1, -10)
	p.rotation.y = 0.0
	p._pitch = -0.1
	p.safe = 0.0
	p.torch_on = true
	main.gear.owner_of["lamp"] = 0                  # лампа у другого, остаётся вспышка
	await wait(0.4)
	c.prey = 1
	c._time = 8.0
	c.global_position = Vector3(0, 0.1, -17)
	c.act = c.Act.STALK
	await process_frame                             # настоящие нажатия приходят в начале кадра
	Input.action_press("torch")
	check("вспышка его остановила", await until(func(): return c.act == c.Act.FROZEN, 1.5))
	Input.action_release("torch")
	check("и прогнал", await until(func(): return c.act == c.Act.FLEE, 3.0))
	p.rotation.y = PI
	c.global_position = Vector3(0, 0.1, -15)
	c._time = 8.0
	c.act = c.Act.STALK
	check("со спины бросился", await until(func(): return p._cut > 0.0, 6.0))
	c.set_physics_process(false)
	c.act = c.Act.HIDE
	main.gear.owner_of["lamp"] = 1
	await wait(1.2)
	check("музыка молчит после испуга", main.score._mute > 0.0)
	main.monster.state = main.monster.State.WANDER
	await work()
	await wait(0.2)
	check("ток есть, теперь рычаг", s.step == Step.LEVER)
	await work()
	await wait(0.2)
	check("лифт едет", s.step == Step.WAIT and w.cage.visible)
	check("лифт застрял", await until(func(): return s.stuck, 6.0) and s.goal().contains("застрял"))
	await work()
	check("лифт пошёл дальше", not s.stuck)
	check("лифт приехал", await until(func(): return s.step == Step.INSIDE, 12.0))
	p.global_position = Vector3(0, 0.1, -41)
	await wait(0.4)
	await work()
	check("все внутри, вниз", await until(func(): return s.step == Step.DOWN, 5.0))
	check("кабина уходит под землю вместе с игроком", await until(func(): return p.global_position.y < -5.0, 6.0))
	check("конец уровня", await until(func(): return not main.playing and main.ui._end.visible, 12.0))
	main.back_to_lobby()
	await wait(0.4)
	check("можно начать заново", main.playing and s.step == Step.DRIVE)
	main.leave()
	await wait(0.2)
	check("выход в меню", not main.playing and not s.active)
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
