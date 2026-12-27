extends SceneTree
## Проверка лагеря: всюду можно пройти, монстр находит дорогу через двери.
## godot --headless --fixed-fps 60 --path . -s tests/camp_test.gd -- <номер леса>

var main: Node
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() else 1)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	main.force_rule = "none"
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	var t0 := Time.get_ticks_usec()
	main.play_solo()
	print("мир построен за %d мс" % ((Time.get_ticks_usec() - t0) / 1000))
	var w = main.world
	var m = main.monster
	var p = main.local_player()
	p.set_physics_process(false)
	var goals := {"ворота": w.GATE + Vector3(0, 0, 2)}
	for i in w.item_pos.size():
		goals["предмет %d (%s)" % [i, w.Camp.place_at(w.item_pos[i])]] = w.item_pos[i]
	for n: String in w.Camp.PLACES:
		var c: Vector2 = w.Camp.PLACES[n].get_center()
		goals[n] = Vector3(c.x, 0, c.y)
	for n: String in goals:
		var path: PackedVector2Array = w.nav.find_path(w.SPAWN, goals[n])
		var gap := 99.0 if path.is_empty() else path[-1].distance_to(Vector2(goals[n].x, goals[n].z))
		check("дойти можно: %s" % n, gap < 2.0)
	t0 = Time.get_ticks_usec()
	for i in 20:
		w.nav.find_path(w.monster_spawn, w.SPAWN)
	print("поиск пути: %.1f мс" % ((Time.get_ticks_usec() - t0) / 20000.0))
	# Монстр сам идёт на шум внутрь каждого здания
	p.global_position = Vector3(92, 0.1, 94)
	var from := Vector3(0, 0.1, 12)
	for n in ["Спальня", "Столовая", "Радиорубка", "Домик 1", "Домик 3", "Генератор", "Клуб", "Медпункт", "Баня"]:
		var c: Vector2 = w.Camp.PLACES[n].get_center()
		var goal := Vector3(c.x, 0, c.y)
		m.global_position = from
		m.state = m.State.WANDER
		m._timer = 99.0
		m._path_goal = Vector3.INF
		m.hear(goal, 200.0)
		m._timer = 60.0
		var t := 0.0
		while m.state == m.State.HUNT and t < 40.0:
			await physics_frame
			t += 1.0 / 60.0
		var inside: bool = w.Camp.PLACES[n].has_point(Vector2(m.global_position.x, m.global_position.z))
		check("монстр вошёл: %s (%.0f с)" % [n, t], inside)
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
