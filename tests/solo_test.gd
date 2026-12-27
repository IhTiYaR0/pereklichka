extends SceneTree
## Автопроверка одиночной игры. Запуск:
## godot --path . -s tests/solo_test.gd -- <папка для кадров>

var main: Node
var fails := 0


func _initialize() -> void:
	pass
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	main.force_rule = "none"
	main.grab_mouse = false
	# Настоящие клавиатура и мышь не должны влиять на проверку, и наоборот
	root.unfocusable = true
	root.set_disable_input(true)
	root.add_child(main)
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func shot(file: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0] + "/" + file)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[1]) if args.size() > 1 else 5)
	for action in ["forward", "back", "left", "right", "run", "crouch", "jump", "use", "throw", "journal", "shout", "mic_mute", "talk"]:
		InputMap.action_erase_events(action)
	await wait(0.5)
	await shot("menu.png")
	main.ui._open_settings(main.ui._menu)
	await wait(0.3)
	await shot("settings.png")
	main.mic.set_process(false)
	main.mic.start_calibration()
	await wait(0.2)
	await shot("calibration.png")
	main.mic.set_process(true)
	main.ui._close_settings()
	main._on_room_open(OfflineMultiplayerPeer.new(), "482913")
	await wait(0.3)
	await shot("lobby.png")
	main.leave()
	main.mic.muted = true

	check("громкость по умолчанию снижена", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Game")) < -10.0)
	main.volume = 0.0
	check("ползунок в ноль глушит звук", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Game")) < -70.0)
	main.volume = 0.3
	main.play_solo()
	await wait(1.0)
	var p = main.local_player()
	var m = main.monster
	check("матч начался", main.playing and p != null)
	print("лес: ", main.world.item_pos[0])
	check("игрок стоит на земле", absf(p.global_position.y) < 0.1)
	await shot("day.png")
	var from: Vector3 = p.global_position
	Input.action_press("forward")
	await wait(1.5)
	Input.action_release("forward")
	check("ходьба работает", from.distance_to(p.global_position) > 2.0)

	main.world._waves.clear()
	Input.action_press("jump")
	await wait(0.25)
	Input.action_release("jump")
	var high: float = p.global_position.y
	await wait(0.8)
	check("прыжок: %.2f м" % high, high > 0.5 and high < 1.2 and absf(p.global_position.y) < 0.1)
	check("приземление слышно", main.world._waves.any(func(v): return v.max == p.JUMP_NOISE))
	var side: Vector3 = p.global_position
	Input.action_press("crouch")
	await wait(0.1)
	Input.action_press("jump")
	await wait(0.2)
	Input.action_release("jump")
	Input.action_release("crouch")
	check("на корточках не прыгает", absf(p.global_position.y - side.y) < 0.05)

	main.clock = main.DAY + main.DUSK + 1.0
	await wait(1.2)
	await shot("night_silent.png")
	Input.action_press("shout")
	await wait(0.9)
	check("крик создаёт волны", main.world._waves.size() > 0)
	await shot("night_wave.png")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var lit := 0
		for x in range(100, 1180, 20):
			for y in range(120, 600, 20):
				if img.get_pixel(x, y).get_luminance() > 0.08:
					lit += 1
		check("волна показывает лес (светлых точек %d)" % lit, lit > 250)
	Input.action_release("shout")

	m.global_position = p.global_position + Vector3(0, 0, -25)
	m.state = m.State.WANDER
	m._timer = 60.0
	m.goal = m.global_position
	main.make_noise(p.global_position, 5.0, main.Kind.STEP)
	check("тихий звук далеко не слышен", m.state == m.State.WANDER)
	main.make_noise(p.global_position, 40.0, main.Kind.VOICE)
	check("громкий звук монстр слышит", m.state == m.State.HUNT)
	check("модель монстра загрузилась", m._body._anim != null and m._body.wave_materials().size() == 2)
	await wait(0.2)
	check("сначала прислушивается", m._body.pose == m.Body.Pose.LISTEN)
	var d0: float = m.global_position.distance_to(p.global_position)
	await wait(3.0)
	check("монстр идёт на звук", m.global_position.distance_to(p.global_position) < d0 - 5.0)
	check("потом бежит", m._body.pose == m.Body.Pose.RUN)
	main.world.add_wave(p.global_position + Vector3.UP, 45.0, main.Kind.VOICE)
	await wait(0.6)
	await shot("night_monster.png")
	var t := 0.0
	var was_grabbed := false
	while not p.carried and t < 25.0:
		await wait(0.1)
		t += 0.1
		if p.grabbed and not was_grabbed:
			was_grabbed = true
			main.world.add_wave(p.global_position + Vector3.UP, 45.0, main.Kind.VOICE)
			await wait(0.5)
			await shot("grab.png")
	check("сначала хватает руками", was_grabbed)
	check("потом несёт на плече", p.carried and main.playing)
	await wait(1.0)
	await shot("carry.png")
	t = 0.0
	while not p.downed and t < 40.0:
		await wait(0.2)
		t += 0.2
	check("уложил в кровать в спальне", p.downed and main.world.Camp.place_at(p.global_position) == "Спальня")
	check("один раз это не конец", main.playing and p.strikes == 1)
	await shot("bed.png")
	Input.action_press("use")
	Input.action_press("shout")
	await wait(7.0)
	check("с криком не встать", p.downed)
	Input.action_release("shout")
	await wait(7.5)
	Input.action_release("use")
	check("молча встал сам", not p.downed and p.is_active())
	# Монстр повторяет мою фразу
	m.set_physics_process(false)
	m.global_position = p.global_position + Vector3(12, 0, 0)
	m.state = m.State.WANDER
	for data in main.Codec.test_phrase(30):
		main._on_my_voice(data, 0.5)
	await wait(0.2)
	check("игра запомнила фразу", main._phrases.size() == 1)
	main.mimic(1)
	await wait(1.4)
	check("монстр сказал её моим голосом", main.voices.has(main.MONSTER_VOICE) and main.voices[main.MONSTER_VOICE].packets == 30)
	check("сам себя он не слышит", m.state == m.State.WANDER)
	# Нежданчики
	var dir = main.director
	check("на ночь отобрана только часть событий", dir.deck.size() <= dir.PER_NIGHT and dir.PER_NIGHT < dir.EVENTS.size())
	check("громкоговоритель зовёт моим голосом", dir.run("name"))
	await wait(1.2)
	check("голос дошёл до столба", main.voices.has(main.GHOST_VOICE) and main.voices[main.GHOST_VOICE].packets == 30)
	dir.run("whisper")
	await wait(1.2)
	var ghost = main.voices[main.GHOST_VOICE]
	check("шёпот звучит за спиной", ghost.packets == 60 and ghost.speaker_at.distance_to(p.global_position) < 2.5)
	main.clock = main.DAY + main.DUSK + 5.0
	check("лишний ждёт темноты и голоса", dir.run("extra") and main.extra_pending)
	Input.action_press("shout")
	await wait(0.5)
	Input.action_release("shout")
	check("волна показала лишнего", main.world.has_node("Extra") and not main.extra_pending)
	await shot("extra.png")
	await wait(1.6)
	check("лишний пропал", not main.world.has_node("Extra"))
	m.state = m.State.WANDER
	main.world._waves.clear()
	dir.run("steps")
	await wait(1.0)
	check("шаги за спиной, монстр их не слышит", main.world._waves.size() > 0 and m.state == m.State.WANDER)
	dir._steps_left = 0
	dir.run("count")
	check("громкоговоритель считает до тринадцати", main.ui._sub.text.contains("Тринадцать"))
	# Тихий приходит к молчащему, уходит от голоса, а если дошёл, забирает голос
	var q = main.quiet
	main.round = 2
	q._rest = 0.0
	q.silence[1] = 500.0
	await wait(0.3)
	check("Тихий вышел к тому, кто молчит", q.target == 1 and q.visible)
	var far0: float = q.global_position.distance_to(p.global_position)
	await wait(2.0)
	check("он идёт ближе", q.global_position.distance_to(p.global_position) < far0 - 1.5)
	check("мир для жертвы стал тише", main._hush > 0.02)
	Input.action_press("shout")
	await wait(0.5)
	Input.action_release("shout")
	await wait(0.2)
	check("в одиночку свой голос прогоняет", q.target == 0 and not q.visible)
	await wait(1.0)
	q._rest = 0.0
	q.silence[1] = 500.0
	await wait(0.3)
	q.global_position = p.global_position + Vector3(1.5, 0, 0)
	await wait(0.6)
	check("дошёл и забрал голос", p.is_mute() and q.target == 0)
	main.world._waves.clear()
	Input.action_press("shout")
	await wait(0.5)
	Input.action_release("shout")
	check("без голоса волны нет", not main.world._waves.any(func(v): return v.color == main.world.WAVE_COLORS[main.Kind.VOICE]))
	p.mute_until = 0.0
	p.strikes = main.max_strikes() - 1
	main.catch_player(1)
	await wait(0.3)
	check("третий раз: поражение", p.is_lost() and not main.playing)
	await shot("end.png")

	main.back_to_lobby()
	await wait(0.5)
	p = main.local_player()
	main.monster.set_physics_process(false)
	check("рестарт работает", main.playing and not p.downed)
	var w = main.world
	var use := func() -> void:
		Input.action_press("use")
		await physics_frame
		await physics_frame
		Input.action_release("use")
		await wait(0.1)
	main.clock = main.FIRST_CALL
	await wait(0.3)
	check("перекличка назвала имя", main.called and main.ui._sub.text != "" and main.objective().contains(main.missing().name))
	p.global_position = w.board * Vector3(1, 0, 1) + Vector3(0, 0.1, 1.5)
	await wait(0.3)
	await use.call()
	check("доска говорит, где он жил", main.board_read and main.objective().contains(w.night.home))
	var steps := {}
	var wrong := -1
	for i in w.night.things.size():
		if w.night.things[i].step > 0:
			steps[w.night.things[i].step] = i
		else:
			wrong = i
	check("следов ровно три", steps.size() == 3)
	p.global_position = w.item_pos[wrong] * Vector3(1, 0, 1) + Vector3(0.9, 0.1, 0)
	await wait(0.3)
	await use.call()
	check("чужая вещь не считается", main.found.is_empty() and main.ui._flash.text.contains("Подписано"))
	p.global_position = w.console * Vector3(1, 0, 1) + Vector3(1.6, 0.1, -1.2)
	await wait(0.3)
	check("рядом с пультом есть подсказка", p.hint.contains("сесть за пульт"))
	await use.call()
	check("сел за пульт, карта звуков открыта", p.radio == 0 and main.ui.radio.visible)
	check("без следов ответить нельзя", not main.ready_to_answer())
	var at: Vector3 = p.global_position
	Input.action_press("forward")
	await wait(0.4)
	Input.action_release("forward")
	check("за пультом стоит на месте", at.distance_to(p.global_position) < 0.2)
	main.ui.radio.clear()
	main.make_noise(Vector3(10, 0, -20), 8.0, main.Kind.STEP)
	main.make_noise(Vector3(-95, 0, -95), 8.0, main.Kind.STEP)
	check("пульт слышит лагерь, но не дальний лес", main.ui.radio._blips.size() == 1)
	# Приманка: диктор кричит в столб 2, монстр идёт туда, а не в рубку
	var pole: Vector3 = w.Camp.SPEAKERS[1]
	var m2 = main.monster
	m2.set_physics_process(true)
	m2.global_position = pole + Vector3(-14, 0.1, 6)
	m2.state = m2.State.WANDER
	m2._timer = 60.0
	m2.goal = m2.global_position
	Input.action_press("ch2")
	await physics_frame
	await physics_frame
	Input.action_release("ch2")
	check("выбран громкоговоритель 2", p.radio == 2)
	Input.action_press("shout")
	await wait(0.7)
	Input.action_release("shout")
	check("монстр пошёл к столбу, а не в рубку", m2.state == m2.State.HUNT and Vector2(m2.goal.x - pole.x, m2.goal.z - pole.z).length() < 1.0)
	var t2 := 0.0
	while not main.is_broken(1) and t2 < 15.0:
		await wait(0.1)
		t2 += 0.1
	check("дошёл и сорвал громкоговоритель", main.is_broken(1))
	check("сломанный столб молчит", main._speakers_of(2).is_empty() and main._speakers_of(5).size() == 3)
	main.set_radio.rpc(3)
	main.request_signal.rpc_id(1, 2)
	check("сигнал поставлен", main.signal_speaker == 2)
	m2.state = m2.State.WANDER
	m2._timer = 60.0
	m2.global_position = w.Camp.SPEAKERS[2] + Vector3(-20, 0.1, 0)
	m2.goal = m2.global_position
	main.signal_at = main.clock + 0.2
	await wait(0.4)
	check("сигнал сработал и отвлёк монстра", main.signal_speaker < 0 and m2.state == m2.State.HUNT)
	m2.set_physics_process(false)
	m2.global_position = Vector3(90, 0.1, -90)
	m2.state = m2.State.WANDER
	await use.call()
	check("встал из-за пульта", p.radio == -1 and not main.ui.radio.visible)
	for step in [1, 2, 3]:
		var i: int = steps[step]
		p.global_position = w.item_pos[i] * Vector3(1, 0, 1) + Vector3(0.9, 0.1, 0)
		await wait(0.3)
		if step == 1:
			await shot("item.png")
		await use.call()
		check("след %d найден: %s" % [step, w.Camp.place_at(w.item_pos[i])], main.found.size() == step)
		if step < 3:
			var hint: String = w.RollCall.HINTS[w.Camp.place_at(w.item_pos[steps[step + 1]])]
			check("подсказка ведёт к следующему", main.objective().contains(hint))
	p.global_position = w.console * Vector3(1, 0, 1) + Vector3(1.6, 0.1, -1.2)
	await wait(0.2)
	await use.call()
	check("пульт просит ответить", p.radio == 0 and main.ready_to_answer())
	Input.action_press("use")
	await wait(0.8)
	check("молча ответить нельзя", not main.answered)
	Input.action_press("shout")
	await wait(0.8)
	Input.action_release("shout")
	Input.action_release("use")
	check("голос засчитан, но ворота закрыты: впереди ещё имена", main.round == 1 and not main.answered and not main.gate_open)
	check("вещи снова на местах", main.found.is_empty() and w._items.all(func(it): return it.visible))
	check("монстр идёт к рубке", main.monster.state == main.monster.State.HUNT)
	await wait(0.2)
	if p.radio >= 0:
		await use.call()
	check("можно встать и бежать", p.radio == -1)
	main.monster.set_physics_process(false)
	p.strikes = 1
	var names := [main.World.RollCall.CHILDREN[w.rounds[0].child].name]
	while not main.answered and main.playing:
		var r: int = main.round
		main.clock = maxf(main.clock, main._next_call)
		await wait(0.3)
		check("назвали имя %d: %s" % [r + 1, main.missing().name], main.called and not names.has(main.missing().name))
		names.append(main.missing().name)
		for i in w.night.things.size():
			if w.night.things[i].step > 0:
				p.global_position = w.item_pos[i] * Vector3(1, 0, 1) + Vector3(0.9, 0.1, 0)
				main.request_take.rpc_id(1, i)
		p.global_position = w.console * Vector3(1, 0, 1) + Vector3(1.6, 0.1, -1.2)
		main.request_answer.rpc_id(1)
		if main.round == r and not main.answered:
			check("имя %d не засчитано" % (r + 1), false)
			break
	check("после третьего имени ворота открыты", main.answered and main.gate_open and names.size() == 3)
	check("за найденных вернулась попытка", p.strikes == 0)
	p.global_position = main.world.GATE + Vector3(0, 0.1, 4)
	p.rotation.y = 0.0
	await wait(3.2)
	await shot("gate.png")
	Input.action_press("forward")
	await wait(3.0)
	Input.action_release("forward")
	print("побег: позиция %s, фокус %s, мышь %s" % [p.global_position, root.has_focus(), Input.mouse_mode])
	check("побег: победа", p.escaped and not main.playing)
	for law: String in main.World.RollCall.RULES:
		main.force_rule = law
		main.back_to_lobby()
		await wait(0.4)
		check("правило ночи работает: %s" % law, main.playing and main.rule == law and (law != "night" or main.night_factor() > 0.4) and (law != "fog" or main.world.fog_scale > 1.2))
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
