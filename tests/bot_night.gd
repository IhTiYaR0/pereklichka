extends SceneTree
## Бот честно проходит ночь один: ходит по лагерю, ищет следы, говорит, отвечает и бежит.
## Нужен, чтобы ловить поломки и видеть, не слишком ли легко или трудно.
## godot --headless --fixed-fps 60 --path . -s tests/bot_night.gd -- <номер ночи>

const LIMIT := 2400.0         # секунд игры
var main: Node
var p: Node3D
var stat := {"схватил": 0, "звал": 0, "тихий приходил": 0, "тихий забрал голос": 0, "событий": 0, "погонь": 0, "назвал меня": 0}
var _was := {}
var times := []               # на какой минуте закрыто каждое имя
var log := []                 # где и когда хватали
var _shout := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_cmdline_user_args()[0]))
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	var a := OS.get_cmdline_user_args()
	for c in (int(a[1]) * 3 if a.size() > 1 else 0):     # вторым числом: какая ночь по счёту, 0-4
		main.campaign.saved.append(c)
	main.play_solo()
	p = main.local_player()
	for data in main.Codec.test_phrase(30):
		main._on_my_voice(data, 0.5)
	var w = main.world
	var deck0: int = main.director.deck.size()
	while main.playing and not main.answered:
		await _one_name(w)
	while main.playing:
		await _visit(w.GATE + Vector3(0, 0, 2.5), "")
		p.rotation.y = 0.0
		Input.action_press("forward")          # в карте проходов ворота это стена, дальше прямо
		for k in 120:
			await _tick()
		Input.action_release("forward")
	stat["событий"] = deck0 - main.director.deck.size()
	print("НОЧЬ %s | %s | %.1f мин | имена к минутам %s, ответил: %s, сбежал: %s, раз в кровати: %d | %s" % [OS.get_cmdline_user_args()[0], main.rule, _played() / 60.0, times, main.answered, p.escaped, p.strikes, stat])
	print("  хватал: ", ", ".join(log))
	quit()


func _one_name(w: Node3D) -> void:
	var r: int = main.round
	if r > 0:                        # игра велит уходить из рубки: уходим в сторону от монстра
		var away: float = -1.0 if main.monster.global_position.x > 0.0 else 1.0
		await _visit(Vector3(34.0 * away, 0, 6.0), "")
	while main.playing and not main.called:
		await _tick()
	await _visit(w.board + Vector3(0, 0, 1.6), "use")
	for step in [1, 2, 3]:
		for i in w.night.things.size():
			if w.night.things[i].step == step:
				while main.playing and not main.found.has(i):
					await _visit(w.item_pos[i], "use")
	while main.playing and main.round == r and not main.answered:
		await _visit(w.console + Vector3(1.4, 0, -1.2), "use")
		if p.radio >= 0:
			Input.action_press("use")
			for k in 40:
				await _tick()
			Input.action_press("shout")
			for k in 60:
				await _tick()
			Input.action_release("shout")
			Input.action_release("use")
			for k in 10:
				await _tick()
			if p.radio >= 0:
				await _press("use")
		else:
			await _tick()
	if main.playing:
		times.append("%.1f" % (_played() / 60.0))


func _played() -> float:
	return main.clock - (main.DAY + main.DUSK * 0.6 if main.rule == "night" else 0.0)


func _press(a: String) -> void:
	Input.action_press(a)
	await _tick()
	await _tick()
	Input.action_release(a)
	await _tick()


func _count(key: String, now: bool) -> void:
	if now and not _was.get(key, false):
		stat[key] += 1
		if key == "схватил":
			log.append("%s на %.1f мин" % [main.world.Camp.place_at(p.global_position), _played() / 60.0])
	_was[key] = now


## Один кадр: считаем, что происходит, и иногда говорим, как живой человек.
func _tick() -> void:
	await physics_frame
	if not main.playing:
		return
	if _played() > LIMIT:
		print("НОЧЬ %s | не уложился в %d минут | %s" % [OS.get_cmdline_user_args()[0], LIMIT / 60, stat])
		quit()
	var m = main.monster
	_count("схватил", p.grabbed)
	_count("погонь", m.state == m.State.CHASE)
	_count("звал", m._talk > 0.0)
	_count("тихий приходил", main.quiet.target != 0)
	_count("тихий забрал голос", p.is_mute())
	_count("назвал меня", main.must_be_silent(p.id))
	_shout -= 1.0 / 60.0
	if p.is_active() and p.radio < 0 and not main.must_be_silent(p.id):
		if _shout <= 0.0:
			_shout = randf_range(18.0, 40.0)
			main.make_noise(p.global_position + Vector3.UP * 1.5, randf_range(8.0, 20.0), main.Kind.VOICE)


## Идёт к месту обычным шагом. В кровати молча ждёт и встаёт.
func _visit(goal: Vector3, action: String) -> void:
	var path := PackedVector2Array()
	var stuck := 0.0
	while main.playing:
		if p.downed:
			Input.action_press("use")
			while main.playing and p.downed:
				await _tick()
			Input.action_release("use")
			path = PackedVector2Array()
		if not p.is_active():
			await _tick()
			continue
		if Vector2(goal.x - p.global_position.x, goal.z - p.global_position.z).length() < 0.8:
			break
		if path.is_empty():
			path = main.world.nav.find_path(p.global_position, goal)
		while path.size() > 1 and path[0].distance_to(Vector2(p.global_position.x, p.global_position.z)) < 0.45:
			path.remove_at(0)
		var to: Vector3 = Vector3(path[0].x, 0, path[0].y) if path.size() else goal
		if path.size() <= 1 and to.distance_to(p.global_position * Vector3(1, 0, 1)) < 0.5:
			break
		var d := to - p.global_position
		p.rotation.y = atan2(-d.x, -d.z)
		var chased: bool = main.monster.state == main.monster.State.CHASE
		Input.action_press("forward")
		if chased:
			Input.action_press("run")
		var before := p.global_position
		await _tick()
		stuck = stuck + 1.0 / 60.0 if before.distance_to(p.global_position) < 0.01 else 0.0
		if stuck > 0.6:
			path = PackedVector2Array()
			stuck = 0.0
		Input.action_release("run")
	Input.action_release("forward")
	if action != "" and main.playing and p.is_active():
		await _press(action)
