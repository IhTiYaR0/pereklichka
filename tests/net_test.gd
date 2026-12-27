extends SceneTree
## Автопроверка кооператива: запускается тремя копиями (host, join, join).
## godot --headless --path . -s tests/net_test.gd -- host|join

var main: Node
var fails := 0
var role := ""


func _initialize() -> void:
	role = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	main.force_rule = "none"
	root.add_child(main)
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s [%s] %s" % ["OK  " if ok else "FAIL", role, what])
	if not ok:
		fails += 1


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call() and t < limit:
		await wait(0.05)
		t += 0.05
	return cond.call()


## Вместо микрофона подаёт искусственный голос (или шум) заданной громкости.
func speak(db: float, sec: float) -> void:
	var until_t := Time.get_ticks_msec()
	for n in int(sec / 0.02):
		var s := PackedVector2Array()
		for i in 960:
			var v := sin(TAU * 200.0 * (n * 960 + i) / 48000.0) * db_to_linear(db) * sqrt(2.0)
			s.append(Vector2(v, v))
		main.mic.process_frame(s)
		until_t += 20
		while Time.get_ticks_msec() < until_t:
			await process_frame


func heard(id: int) -> int:
	return main.voices[id].packets if main.voices.has(id) else 0


func _run() -> void:
	main.mic.set_process(false)
	main.mic.tuned = true
	main.my_name = role
	if role == "host":
		main.host_game(true)
		check("сервер создан", main.names.size() == 1)
		check("оба друга в лобби", await until(func(): return main.names.size() == 3, 15.0))
		await wait(0.3)
		await speak(-26.0, 0.6)
		await speak(-90.0, 0.6)
		main.start_match()
		main.monster.set_physics_process(false)
	else:
		await wait(1.0)
		main.join_game("127.0.0.1")
	check("матч начался", await until(func(): return main.playing, 20.0))
	check("видно троих", main.players.size() == 3)
	if role == "join":
		check("голос слышно в лобби", heard(1) > 5)
	print("SEED [%s] %s" % [role, main.world.item_pos[0]])
	var me = main.local_player()
	me.global_position += Vector3(0, 0, -3)
	await wait(1.5)
	var moved := 0
	for p in main.players.values():
		if absf(p.global_position.z - 87.0) < 0.3:
			moved += 1
	check("движение всех видно по сети", moved == 3)
	me.main.make_noise(me.global_position, 30.0, main.Kind.VOICE)
	check("волны друзей доходят", await until(func(): return main.world._waves.size() >= 3, 1.5))
	await wait(1.0)

	var ids: Array = main.players.keys()
	ids.sort()
	var victim: int = ids[2]
	# Рядом слышно всем, издалека никому, шум ниже порога не передаётся
	var talker: int = ids[1]
	if me.id == talker:
		await speak(-26.0, 0.8)
		await speak(-60.0, 0.7)
	else:
		check("друга рядом слышно", await until(func(): return heard(talker) > 5, 3.0))
		await wait(1.5)
	if role == "host":
		me.global_position.z -= 100.0
	await wait(1.0)
	var before := heard(talker)
	if me.id == talker:
		await speak(-60.0, 0.6)
		await speak(-26.0, 0.8)
		await speak(-90.0, 0.6)
	else:
		await wait(2.4)
		var got := heard(talker) - before
		print("получено пакетов: %d" % got)
		check("далеко не слышно" if role == "host" else "рядом слышно, а шум отсечён", got == 0 if role == "host" else got > 10 and got < 90)
	# Рация: диктор в рубке говорит через столб 2, друг у столба слышит и отвечает, третий далеко
	var pole: Vector3 = main.world.Camp.SPEAKERS[1]
	var home: Vector3 = me.global_position + (Vector3(0, 0, 100) if role == "host" else Vector3.ZERO)
	if role == "host":
		me.global_position = main.world.console * Vector3(1, 0, 1) + Vector3(1.6, 0.1, -1.2)
		main.set_radio.rpc(2)
	elif me.id == talker:
		me.global_position = pole + Vector3(3, 0.1, 3)
	await wait(1.0)
	check("видно, кто за пультом", main.operator() == main.players[ids[0]] and main.players[ids[0]].radio == 2)
	var h0 := heard(ids[0])
	if role == "host":
		await speak(-26.0, 0.8)
		await speak(-90.0, 0.6)
	else:
		await wait(1.8)
		var via := heard(ids[0]) - h0
		check("из столба слышно диктора" if me.id == talker else "далеко от столба диктора не слышно", via > 5 if me.id == talker else via == 0)
	await wait(0.6)
	h0 = heard(talker)
	if me.id == talker:
		await speak(-26.0, 0.8)
		await speak(-90.0, 0.6)
	else:
		await wait(1.8)
		if role == "host":
			check("диктор слышит ответ в наушниках", heard(talker) - h0 > 5 and main.voices[talker]._mode == main.VoiceOut.HEADPHONES)
	if role == "host":
		main.set_radio.rpc(-1)
	me.global_position = home
	await wait(1.0)
	if role == "host":
		main.monster._body.show_pose(main.monster.Body.Pose.RUN, 4.0)
		main.sync_monster.rpc(main.next_seq(), Vector3(5, 0, 40), 1.0, main.monster._body.pose, 4.0)
		main.grab_player(victim)
	check("захват видно всем", await until(func(): return main.players[victim].grabbed, 3.0))
	check("движение монстра видно всем", await until(func(): return main.monster._body.pose == main.monster.Body.Pose.RUN, 2.0))
	await wait(1.2)
	if role == "host":
		main.catch_player(victim)
	check("падение видно всем", await until(func(): return main.players[victim].downed, 3.0))
	check("игра не кончилась, пока есть живые", main.playing)
	await wait(0.5)
	if me.id == ids[1]:
		main.request_revive.rpc_id(1, victim)
	check("друга подняли", await until(func(): return not main.players[victim].downed, 4.0))
	# Монстр говорит голосом второго игрока, слышат все
	if role == "host":
		main.monster.global_position = Vector3(6, 0.1, 80)
		main.mimic(talker)
	check("монстр говорит голосом друга у всех", await until(func(): return heard(main.MONSTER_VOICE) > 8, 4.0))
	await wait(1.0)
	if role == "host":
		main.carry_player(victim, true)
	check("видно, что друга несут", await until(func(): return main.players[victim].carried, 3.0))
	await wait(1.2)
	if role == "host":
		main.catch_player(victim, 4)
	check("друг лежит в спальне у всех", await until(func(): return main.players[victim].downed and main.world.Camp.place_at(main.players[victim].global_position) == "Спальня", 3.0))
	check("пока есть друзья, сам не встанет", not main.can_wake_alone(main.players[victim]))
	await wait(1.2)
	if me.id == talker:
		me.global_position = main.world.bedside(main.world.beds[4])
		await wait(0.6)
		main.request_revive.rpc_id(1, victim)
	check("друга разбудили в спальне", await until(func(): return not main.players[victim].downed, 5.0))
	# Тихий идёт к хосту: свой голос его только останавливает, голос друга прогоняет
	await wait(0.6)
	if role == "host":
		main.round = 2
		main.quiet._rest = 0.0
		main.quiet.silence[1] = 500.0
	check("Тихого видят все", await until(func(): return main.quiet.visible and main.quiet.target == 1, 4.0))
	await wait(0.6)
	if role == "host":
		main.make_noise(me.global_position, 18.0, main.Kind.VOICE)
		await wait(0.2)
		check("от своего голоса он замер, но не ушёл", main.quiet.target == 1 and main.quiet._freeze > 0.0)
	else:
		await wait(0.2)
	await wait(0.8)
	if me.id == talker:
		main.make_noise(main.players[1].global_position + Vector3(4, 0, 0), 18.0, main.Kind.VOICE)
	check("голос друга прогнал его у всех", await until(func(): return not main.quiet.visible, 3.0))
	await wait(0.5)
	check("перекличка дошла до всех", await until(func(): return main.called, 8.0))
	var clue := 0
	for i in main.world.night.things.size():
		if main.world.night.things[i].step == 1:
			clue = i
	print("NIGHT [%s] %d %s %d" % [role, main.world.night.child, main.world.night.home, clue])
	if me.id == ids[1]:
		me.global_position = main.world.item_pos[clue] * Vector3(1, 0, 1) + Vector3(0.9, 0.1, 0)
		await wait(1.0)
		main.request_take.rpc_id(1, clue)
	check("предмет, взятый клиентом, исчез у всех", await until(func(): return main.found.has(clue), 5.0))
	await wait(0.5)
	var my_id: int = me.id
	if my_id == victim:
		main.leave()
		check("выход в меню", not main.playing)
	else:
		check("выход друга не ломает игру", await until(func(): return main.players.size() == 2, 12.0) and main.playing)
	await wait(0.5)
	if role == "host":
		for id in main.players.keys():
			main.players[id].strikes = main.max_strikes()
			main.catch_player(id)
	if my_id != victim:
		check("все пойманы: конец игры", await until(func(): return not main.playing, 3.0))
		await wait(1.0)
	print("ИТОГ [%s]: ошибок %d" % [role, fails])
	quit(fails)
