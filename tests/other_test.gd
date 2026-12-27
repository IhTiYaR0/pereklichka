extends SceneTree
## Пойманный из любого места станции доходит до любой койки и просыпается.
## godot --headless --fixed-fps 60 --path . -s tests/other_test.gd

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	seed(5)
	main.mic.muted = true
	main.names = {1: "Я"}
	main._start(4242, main.names, [], "story")
	var w = main.world
	var s = main.story
	var p = main.players[1]
	var o = main.other
	s.go(s.Step.CANTEEN)
	await create_timer(0.6).timeout
	s.go(s.Step.LEVER)
	await create_timer(0.4).timeout
	s._lock_store(false)
	main.monster.set_physics_process(false)
	main.monster.global_position = Vector3(60, 0, 60)
	var bad := 0
	var places := {"двор": Vector3(0, 0.1, 10), "ворота": Vector3(0, 0.1, 47), "котельная": Vector3(30.5, 0.1, 19), "рубка": Vector3(37, 3.8, -12), "буровая": Vector3(0, 0.1, -32), "у лифта": Vector3(4, 0.1, -37), "лаборатория": Vector3(-37, 0.1, -45.5), "гараж": Vector3(-34, 0.1, -28), "столовая": Vector3(-35.4, 0.1, 29), "душевая": Vector3(-41, 0.1, -1), "кабинет": Vector3(-33.5, 0.1, 21), "склад": Vector3(-33, 0.1, -1), "спальня": Vector3(-40.4, 0.1, 9), "за буровой": Vector3(28, 0.1, -48)}
	var n := 0
	for name_ in places:
		n += 1
		var half := OS.get_cmdline_user_args()             # -- 0 или -- 1: половина мест, чтобы гонять разом
		if half.size() and n % 2 != int(half[0]):
			continue
		s.time = 0.0
		p.global_position = places[name_]
		main._set_downed(1, true, n % w.beds.size())
		await physics_frame
		var from: Vector3 = o.body.global_position
		var way := PackedVector2Array()
		var t := 0.0
		var next := 0
		var stuck := 0.0
		var last := from
		if is_instance_valid(o._shade):                # без преследователя: проверяем только дорогу
			o._shade.queue_free()
		while p.downed and t < 75.0:
			if int(t * 60.0) % 45 == 0:
				way = w.nav.find_path(o.body.global_position, p.global_position)
				next = 0
			var here := Vector2(o.body.global_position.x, o.body.global_position.z)
			while next < way.size() - 1 and here.distance_to(way[next]) < 0.6:
				next += 1
			var d := (way[next] - here) if way.size() else Vector2(p.global_position.x, p.global_position.z) - here
			p.rotation.y = atan2(-d.x, -d.y)
			if o.hint.begins_with("Держи"):
				Input.action_release("forward")
				Input.action_press("use")
			else:
				Input.action_press("forward")
				Input.action_release("use")
				stuck = stuck + 1.0 / 60.0 if o.body.global_position.distance_to(last) < 0.2 else 0.0
				if stuck == 0.0:
					last = o.body.global_position
				if stuck > 0.5 and o.hint == "E: открыть дверь" and int(t * 60.0) % 60 == 0:
					await process_frame
					Input.action_press("use")
				if stuck > 6.0:
					break
			await physics_frame
			t += 1.0 / 60.0
		Input.action_release("forward")
		Input.action_release("use")
		if p.downed:
			bad += 1
			print("FAIL  %s: застрял в %s, шёл %.0f с, до койки %.1f, точка пути %s, подсказка «%s»" % [name_, o.body.global_position.snapped(Vector3.ONE * 0.1), t, o.body.global_position.distance_to(p.global_position), way[next] if way.size() else null, o.hint])
			main._set_downed(1, false, -1)
		else:
			print("OK    %s: из %s за %.0f с" % [name_, from.snapped(Vector3.ONE * 0.1), t])
		await physics_frame
	print("ИТОГ: ошибок ", bad)
	quit(bad)
