extends SceneTree
## Проверка прохождения: ночи складываются, проигрыш забирает последнего, финал работает.
## godot --headless --fixed-fps 60 --path . -s tests/campaign_test.gd

const FILE := "user://campaign_test.cfg"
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


## Телепортом собирает следы и отвечает за одно имя.
func answer_one() -> void:
	var w = main.world
	var p = main.local_player()
	main.clock = maxf(main.clock, main._next_call)
	await wait(0.2)
	for i in w.night.things.size():
		if w.night.things[i].step > 0:
			p.global_position = w.item_pos[i] * Vector3(1, 0, 1) + Vector3(0.9, 0.1, 0)
			main.request_take.rpc_id(1, i)
	p.global_position = w.console * Vector3(1, 0, 1) + Vector3(1.6, 0.1, -1.2)
	main.request_answer.rpc_id(1)
	await wait(0.1)


func go_home() -> void:
	main.local_player().global_position = main.world.GATE + Vector3(0, 0.1, -2.5)
	await wait(0.3)


func start() -> void:
	main.back_to_lobby()
	main.monster.set_physics_process(false)
	await wait(0.2)


func _run() -> void:
	seed(3)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	main.force_rule = "none"
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	main.campaign.load_from(FILE)
	check("новое прохождение пустое", main.campaign.saved.is_empty())
	var RC = main.World.RollCall
	# Любой остаток детей даёт правильную ночь
	var places: Array[String] = ["Спальня", "Столовая", "Генератор", "Домик 1", "Домик 2", "Домик 3", "Домик 4", "Клуб", "Медпункт", "Баня", "Детская площадка", "Озеро"]
	var bad := 0
	for n in 400:
		var pool := range(12)
		pool.shuffle()
		var had: Array = pool.slice(0, n % 13)
		var night: Dictionary = RC.make_night(n, places, had)
		if night.rounds.size() != (1 if had.size() == 12 else mini(3, 12 - had.size())):
			bad += 1
		var seen := []
		for r in night.rounds:
			if had.has(r.child) or seen.has(r.child) or r.things.filter(func(t): return t.step > 0).size() != 3:
				bad += 1
			seen.append(r.child)
	check("ночь собирается при любом остатке, никто не повторяется", bad == 0)

	main.play_solo()
	main.monster.set_physics_process(false)
	await answer_one()
	await answer_one()
	check("двоих нашли", main.campaign.saved.size() == 2 and main.playing)
	var last: int = main.campaign.saved[1]
	main.local_player().strikes = main.max_strikes() - 1
	main.catch_player(1)
	await wait(0.2)
	check("никто не ушёл: последнего забрали обратно", not main.playing and main.campaign.saved.size() == 1 and main.last_loss == last)
	check("на экране сказано, кого забрали", main.ui._end_label.text.contains(RC.CHILDREN[last].name))
	var nights := 0
	while main.campaign.saved.size() < 12 and nights < 6:
		nights += 1
		await start()
		var before: int = main.campaign.saved.size()
		check("ночь %d: всего найдено %d, страх %d" % [nights, before, main.level()], main.playing and main.level() == mini(before / 3, 3))
		while main.playing and not main.answered:
			await answer_one()
		await go_home()
		check("ночь %d пройдена, найдено %d" % [nights, main.campaign.saved.size()], not main.playing and main.campaign.saved.size() == mini(before + 3, 12))
	var again = main.Campaign.new()
	again.load_from(FILE)
	check("прохождение сохранилось на диск", again.saved.size() == 12)
	main.ui.show_menu()
	main.ui._open_squad(main.ui._menu)
	check("в отряде видны записки всех", main.ui._squad_list.text.contains(RC.CHILDREN[11].note) and main.ui._squad_list.text.contains("Тринадцатый"))
	main.ui._close_squad()

	# Финал: можно уйти сразу
	await start()
	check("последняя ночь: темно и ворота открыты", main.finale and main.gate_open and main.night_factor() > 0.4 and main.world.rounds.size() == 1)
	await go_home()
	check("ушли сразу: плохой конец, финал остаётся", not main.playing and main.ui._end_label.text.contains("новые имена") and main.campaign.saved.size() == 12)

	# Финал: он зовёт игрока
	await start()
	var m = main.monster
	var p = main.local_player()
	m.global_position = Vector3(-80, 0.1, -80)
	m.state = m.State.WANDER
	main.call_player(1, 0)
	await wait(0.5)
	main.make_noise(p.global_position, 8.0, main.Kind.VOICE)
	check("первые секунды прощаются", m.state == m.State.WANDER and main.must_be_silent(1))
	await wait(main.CALL_GRACE)
	main.make_noise(p.global_position, 8.0, main.Kind.VOICE)
	check("отозвался: он идёт с другого конца лагеря", m.state == m.State.HUNT)
	m.state = m.State.WANDER
	main.call_player(1, 0)
	await wait(main.CALL_GRACE + main.CALL_LISTEN + 0.5)
	check("промолчал: он прошёл мимо", m.state == m.State.WANDER and not main.must_be_silent(1))
	check("тринадцатый это вожатый", main.missing().name == "Arthur Grey" and main.world.night.home == "Медпункт")
	p.strikes = 1
	m.global_position = main.world.console * Vector3(1, 0, 1) + Vector3(0, 0.1, 5)
	await answer_one()
	check("за него ответили", main.is_over() and m.state == m.State.LEAVE)
	m.set_physics_process(true)
	check("светает", main.night_factor() <= 1.0 and main.clock >= main.DAY + main.DUSK + main.NIGHT)
	await wait(1.0)
	p.global_position = m.global_position + Vector3(1.2, 0, 0)
	await wait(3.0)
	check("он больше никого не трогает", not p.grabbed and p.is_active())
	var t := 0.0
	while not m._gone and t < 130.0:
		await wait(0.5)
		t += 0.5
	check("он дошёл до озера (%.0f с)" % t, m._gone)
	await wait(6.5)
	check("ушёл под воду", m._body.position.y < -3.0)
	check("день", main.night_factor() == 0.0)
	await go_home()
	check("хороший конец", not main.playing and main.ui._end_label.text.contains("Все тринадцать"))
	check("дальше прохождение с начала", main.campaign.saved.is_empty() and main.campaign.wins == 1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
