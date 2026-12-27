extends SceneTree
## Двери, вещи в руках, записки и справочник.
## godot --headless --fixed-fps 60 --path . -s tests/things_test.gd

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


func tap(action: String) -> void:
	Input.action_press(action)
	await wait(0.05)
	Input.action_release(action)
	await wait(0.1)


## Встать рядом и посмотреть на точку.
func face(from: Vector3, at: Vector3) -> void:
	var p = main.local_player()
	p.global_position = from
	p.velocity = Vector3.ZERO
	await wait(0.15)
	var d: Vector3 = at - p.camera.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p._pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.camera.rotation.x = p._pitch
	await wait(0.1)


func _run() -> void:
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	await process_frame
	main.mic.muted = true
	main.play_solo()
	var s = main.story
	var t = main.things
	var p = main.local_player()
	await wait(0.4)
	check("подсказка в машине: %s" % p.hint, p.hint.contains("Пробел"))
	Input.action_press("jump")
	await wait(0.9)
	Input.action_release("jump")
	await wait(0.1)
	check("дорога пропущена, стоим у станции", s.step == s.Step.CANTEEN and not main.world.riding and not s._radio.playing)
	await wait(1.5)
	check("дверей %d, вещей %d, записок %d" % [t.doors.size(), t.items.size(), t.notes.size()], t.doors.size() == 16 and t.items.size() > 40 and t.notes.size() == 13)
	# Дверь столовой
	var d: Dictionary = t.doors[0]
	await face(d.mid + Vector3(1.5, 0.1, 0), d.mid + Vector3.UP * 1.3)
	check("подсказка у двери: %s" % p.hint, p.hint == "E: открыть дверь")
	var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
	var through := func() -> bool: return space.intersect_ray(PhysicsRayQueryParameters3D.create(d.mid + Vector3(1.2, 1.2, 0), d.mid + Vector3(-1.2, 1.2, 0), 1)).is_empty()
	check("закрытая не пускает", not through.call())
	await tap("use")
	await wait(1.0)
	check("открылась", d.open and through.call())
	# Каждая дверь поворачивается и не застревает в закрытом виде
	for i in t.doors.size():
		t._door(i, true, true)
	await wait(1.3)
	check("все открываются", t.doors.all(func(x): return x.open and absf(x.root.rotation.y - x.yaw - x.swing) < 0.01))
	# Взять, бросить, разбить
	var n: int = t.find("bottle")
	var b: RigidBody3D = t.items[n]
	await face(b.global_position + Vector3(1.0, -b.global_position.y + 0.1, 0.6), b.global_position)
	check("подсказка у вещи: %s" % p.hint, p.hint == "E: взять бутылку")
	await tap("use")
	check("бутылка в руке", t.holding(1) == "bottle")
	t._door(0, false, true)
	await wait(0.4)
	await face(d.mid + Vector3(1.5, 0.1, 0), d.mid + Vector3.UP * 1.3)
	await tap("use")
	check("дверь открывается и с вещью в руке", d.open and t.holding(1) == "bottle")
	await wait(0.6)
	var hand: Vector3 = p.hands._right.global_position
	var shown: Vector3 = p.hands._item.global_position       # на экране вещь в той же ладони
	check("вещь видна в руке и одна", p.hands._item.visible and not b.get_child(1).visible)
	check("она лежит в кисти, %.2f м" % hand.distance_to(shown), hand.distance_to(shown) < 0.1)
	# Створка не проходит сквозь человека: стоим на её пути вплотную
	var clean := func() -> bool:
		var at: Vector3 = d.root.global_transform.affine_inverse() * p.global_position
		return at.x < -0.36 or at.x > d.root.wide + 0.34 or absf(at.z - 0.045 * signf(d.swing)) > 0.33
	for trial in [[false, Vector3(0.9, 0.1, 0.0)], [true, Vector3(0.62, 0.1, 0.3)], [false, Vector3(1.0, 0.1, -0.5)], [true, Vector3(0.7, 0.1, -0.6)]]:
		t._door(0, not trial[0], true)
		p.global_position = Vector3(-26, 0.1, 27)
		await wait(1.2)
		p.global_position = d.mid + trial[1]
		p.velocity = Vector3.ZERO
		t._door(0, trial[0], trial[1].z < 0.0)
		var ok := true
		for i in 100:
			await physics_frame
			ok = ok and (clean.call() or i < 2)
		check("дверь %s и не прошла сквозь меня" % ("открылась" if trial[0] else "закрылась"), ok)
		p.global_position = Vector3(-26, 0.1, 27)
		await wait(1.4)
		check("доехала, когда отошёл", not d.root.moving() and absf(d.root._k - (1.0 if trial[0] else 0.0)) < 0.01)
	await face(d.mid + Vector3(1.5, 0.1, 0), d.mid + Vector3.UP * 1.3)
	p.global_position = Vector3(-33, 0.1, 25)
	await tap("throw")
	var seen := false
	for i in 16:
		await wait(0.1)
		seen = seen or main.world._waves.any(func(x): return x.kind == main.Kind.IMPACT if x.has("kind") else true) and not b.visible
	check("разбилась о стену", not b.visible and t.holding(1) == "")
	check("грохот видно волной", seen)
	# Все вещи берутся и кладутся
	for kind: String in t.KINDS:
		var i: int = t.find(kind)
		t._taken(i, 1)
		await wait(0.12)
		var ok: bool = t.holding(1) == kind and p.hands._grips.has(kind) and p.hands.SHOW.has(kind)
		t.release(p, false)
		await wait(0.1)
		check("взять и поставить: %s" % kind, ok and t.holding(1) == "" and t.items[i].collision_layer != 0)
	await wait(1.5)
	for x in t.items:
		if x.global_position.y < -0.3:
			print("  провалилось: ", x.get_meta("kind"), " ", x.global_position, " стоит ", x.freeze)
	check("ничего не провалилось", t.items.all(func(x): return x.global_position.y > -0.3))
	# Записка и справочник
	var note: Dictionary = t.notes[1]
	await face(note.node.global_position + Vector3(0.9, -note.node.global_position.y + 0.1, 0.3), note.node.global_position)
	check("подсказка у записки: %s" % p.hint, p.hint == "E: прочитать")
	await tap("use")
	check("записка на экране и в справочнике", main.ui._paper.visible and t.read == [1])
	main.ui._toggle_book()
	for page in ["Задание", "Что известно", "Записки", "Управление"]:
		main.ui._page = page
		main.ui._fill_book()
		check("страница «%s»" % page, main.ui._pages["text"].text.length() > 60)
	check("пока читаем, не ходим", not main.controls_on)
	main.ui._toggle_book()
	check("закрыли, ходим", main.controls_on and not main.ui._book.visible)
	# Монстр вышибает дверь
	t._door(0, false, true)
	await wait(0.4)
	main.monster.visible = true
	main.monster.set_physics_process(true)
	main.monster.global_position = d.mid + Vector3(1.0, 0.1, 0)
	await wait(0.4)
	check("монстр вышиб дверь", d.open)
	main.leave()
	await wait(0.2)
	check("в меню чисто", t.items.is_empty() and t.doors.is_empty())
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
