extends SceneTree
## Первый уровень втроём по сети: шаги, машина, тьма и лифт видны всем одинаково.
## godot --headless --path . -s tests/story_net_test.gd -- host|join

var count := 3               # сколько игроков, вторым словом: host 4, join 4
var main: Node
var fails := 0
var role := ""
var half := ""


func _initialize() -> void:
	role = OS.get_cmdline_user_args()[0]
	count = int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 3
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	half = OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 else ""      # early или late: половина главы
	main.port = 7777 + count * 2 + (1 if half == "late" else 0)
	root.add_child(main)
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s [%s] %s   %.0f с" % ["OK  " if ok else "FAIL", role, what, Time.get_ticks_msec() / 1000.0])
	if not ok:
		fails += 1


func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call() and t < limit:
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


var hand: RefCounted


## Шаг делаем вместе: каждый берёт своё дело из списка, вещи находит и приносит сам.
func work(me: Node3D, s: Node, now: int, first: int, ids: Array, count: int) -> void:
	var t := 0.0
	while main.playing and s.step == now and t < 55.0:
		var left: Array = main.work.now()
		if left.is_empty():
			await create_timer(0.1).timeout
			t += 0.1
			continue
		var id: String = left[(ids.find(me.id) + first) % left.size()]
		if left[0].begins_with("knife"):                 # рубильники опускает один, по порядку
			if ids.find(me.id) != first or s.knob >= main.gear.order.size():
				await create_timer(0.2).timeout
				t += 0.2
				continue
			id = "knife%d" % main.gear.order[s.knob]
		elif ids.find(me.id) >= left.size() and count > left.size() and not left.any(func(x): return main.work.parts[x].pair != ""):      # на всех дел не хватает
			await create_timer(0.2).timeout
			t += 0.2
			continue
		var both: Array = left.filter(func(x): return main.work.parts[x].pair != "")
		if both.size():                                  # дело для двоих: первый держит, второй делает
			var mate: String = main.work.parts[both[0]].pair
			var place := (ids.find(me.id) - first + count) % count
			if place > 1:
				await create_timer(0.2).timeout
				t += 0.2
				continue
			id = mate if place == 0 else both[0]
			if place == 1 and main.work.parts[mate].value < 0.6:
				await create_timer(0.1).timeout
				t += 0.1
				if me.global_position.distance_to(hand.front(id)) > 0.6:
					me.global_position = hand.front(id)
				continue
		var part = main.work.parts[id]
		if part.need != "" and main.things.holding(me.id) != part.need:
			for n in main.things.items.size():
				var b: RigidBody3D = main.things.items[n]
				if b.get_meta("kind") == part.need and b.visible and not main.things.held.values().has(n):
					me.global_position = b.global_position + Vector3(0.9, 0.1, 0.0)
					await create_timer(0.35).timeout
					main.things.request_take.rpc_id(1, n)
					await until(func(): return main.things.held.values().has(n), 2.0)
					break
			t += 0.6
			if main.things.holding(me.id) != part.need:      # друг уже отнёс: подождать, а не крутиться без паузы
				await create_timer(0.1).timeout
				continue
		me.global_position = hand.front(id)
		me.velocity = Vector3.ZERO
		await create_timer(0.35).timeout
		if main.work.now().has(id):
			await hand.do(id, 9.0)
		t += 1.0
		await create_timer(0.15).timeout


func _run() -> void:
	var s = main.story
	s.speed = 0.1
	main.mic.muted = true
	if role == "host":
		main.host_game(true)
		await until(func(): return main.names.size() == count, 25.0)
		main.start_match()
	else:
		await create_timer(1.0).timeout
		main.join_game("127.0.0.1")
	check("все в машине", await until(func(): return main.playing and main.world.riding and main.players.size() == count, 30.0))
	var ids: Array = main.players.keys()
	ids.sort()
	var me = main.local_player()
	if count == 2:                       # вдвоём проверяем ещё и пропуск дороги: ждём обоих
		if role == "host":
			s.request_skip.rpc_id(1)
			await create_timer(0.4).timeout
			check("одного мало", s.step == s.Step.DRIVE and s._skips.size() == 1)
		else:
			await create_timer(1.2).timeout
			s.request_skip.rpc_id(1)
		check("дорогу пропустили вместе", await until(func(): return s.step == s.Step.CANTEEN, 3.0))
	check("приехали", await until(func(): return s.step == s.Step.CANTEEN, 15.0))
	await create_timer(1.5).timeout
	# Дверь открывает второй, бутылку бросает третий
	var d: Dictionary = main.things.doors[0]
	if me.id == ids[1]:
		me.global_position = d.mid + Vector3(1.5, 0.2, 0)
		await create_timer(0.5).timeout
		main.things.request_door.rpc_id(1, 0, false)
	check("дверь открылась у всех", await until(func(): return d.open, 6.0))
	var b: int = main.things.find("bottle")
	if me.id == ids[2 % count]:
		me.global_position = main.things.items[b].global_position + Vector3(1.2, -0.5, 0)
		await create_timer(0.5).timeout
		main.things.request_take.rpc_id(1, b)
		await until(func(): return main.things.holding(me.id) == "bottle", 4.0)
		await create_timer(0.4).timeout
		main.things.request_release.rpc_id(1, Transform3D(Basis.IDENTITY, me.global_position + Vector3(0, 1.4, 0)), Vector3(9, 2, 0))
	check("бутылка разбилась у всех", await until(func(): return not main.things.items[b].visible, 7.0))
	if main.things.items[b].visible:
		print("DBG держит ", main.things.held, " я ", me.id, " бутылка ", main.things.items[b].global_position, " v ", main.things.items[b].linear_velocity, " стоит ", main.things.items[b].freeze, " игрок ", main.players[ids[2 % count]].global_position)
	await create_timer(0.7).timeout
	# Дела делают разные игроки, видят все
	check("роли розданы у всех", main.gear.owner_of.size() >= 4 and main.gear.order.size() == 4)
	hand = load("res://tests/worker.gd").new(main)
	# Аккумулятор: один еле тащит, вдвоём нормально
	var heavy: int = main.things.find("battery")
	if role == "host":
		main.things._taken.rpc(heavy, ids[0])
	check("аккумулятор у всех в руках у первого", await until(func(): return main.things.holding(ids[0]) == "battery", 4.0))
	check("одному тяжело", main.things.burden(ids[0]) < 0.4)
	if me.id == ids[1]:
		me.global_position = main.players[ids[0]].global_position + Vector3(1.2, 0, 0)
		await create_timer(0.3).timeout
		Input.action_press("use")
		main.things.request_help.rpc_id(1, ids[0])
	check("друг взялся, пошло легче", await until(func(): return main.things.burden(ids[0]) > 0.8 and main.things.burden(ids[1]) > 0.8, 4.0))
	await create_timer(0.8).timeout
	Input.action_release("use")
	if role == "host":
		main.things._released.rpc(ids[0], main.things.items[heavy].get_meta("home"), Vector3.ZERO)
		main.things.helpers.clear()
	await create_timer(0.3).timeout
	if half == "late" and role == "host":
		s._chosen.rpc(true)
		s.go(s.Step.TAPE)
	if half == "late":
		check("вторая половина", await until(func(): return s.step == s.Step.TAPE, 6.0))
	var k := 0
	while s.step < (s.Step.TAPE if half == "early" else s.Step.BREAK) and k < 9:
		var now: int = s.step
		var turn: bool = me.id == ids[k % count]
		if now == s.Step.STORE:
			if turn:
				me.global_position = Vector3(-37.0, 0.1, -1.0)
			check("за дверью спросили", await until(func(): return s._asked, 10.0))
			check("замок у всех", await until(func(): return main.work.now().has("store_lock") or s.grisha.let_out, 12.0))
		await work(me, s, now, k % count, ids, count)
		check("шаг %d пройден у всех" % now, await until(func(): return s.step > now, 60.0))
		if s.step == now:
			print("   застряло [%s]: " % role, main.work.now().map(func(x): return [x, snappedf(main.work.parts[x].value, 0.01)]), " в руках ", main.things.held, " помощь ", main.things.helpers, " я ", me.global_position, " держу «", main.work.grab, "» ", me.hint)
		if now == s.Step.STORE:
			check("вышел у всех", s.grisha.let_out)
		await create_timer(0.6).timeout
		k += 1
	if half == "early":
		await create_timer(1.0).timeout
		print("ИТОГ [%s]: ошибок %d" % [role, fails])
		quit(fails)
		return
	# Фантом виден у всех на одном месте
	if role == "host":
		main.fear._phantom_go.rpc(ids[1 % count], ids[0], Vector3(20, 0.3, 30))
	check("фантом у всех", await until(func(): return is_instance_valid(main.fear.phantom), 4.0))
	await create_timer(0.8).timeout
	if role == "host":
		main.fear.phantom_end.rpc(0)
	check("топливо потрачено у всех", main.things.held.is_empty())
	check("темнота у всех", await until(func(): return not s.torches and s.dark == 1.0, 12.0))
	check("машина пропала у всех", await until(func(): return s.step >= s.Step.VAN and not main.world.van.visible, 12.0))
	me.global_position = Vector3(me.index * 0.9 - 2.5, 0.3, 42)
	check("дорога", await until(func(): return s.step >= s.Step.ROAD, 8.0))
	if me.id == ids[1]:
		me.global_position = Vector3(0, 0.6, 81)
	# Ползун у всех в одном месте, прыжок гасит фонарь у жертвы
	check("ползун проснулся у всех", await until(func(): return main.fear.crawler.is_physics_processing(), 8.0))
	if role == "host":
		main.fear.crawler.global_position = Vector3(10, 0.1, 5)
		main.fear.crawler.prey = ids[0]
		main.fear.crawler._time = 0.0
		main.fear.crawler.act = main.fear.crawler.Act.STALK
	check("ползун виден у всех", await until(func(): return main.fear.crawler.visible and main.fear.crawler.global_position.distance_to(Vector3(10, 0, 5)) < 12.0, 5.0))
	# Поймали второго: он на той стороне, стучит, первый его будит
	if role == "host":
		main.fear.crawler.set_physics_process(false)
		main.catch_player(ids[1], 2)
	check("лежит у всех", await until(func(): return main.players[ids[1]].downed, 5.0))
	if me.id == ids[1]:
		check("на той стороне", await until(func(): return main.other.on, 3.0))
		await create_timer(0.6).timeout
		main.other.request_haunt.rpc_id(1, -1, main.other.body.global_position)
	await create_timer(1.2).timeout
	if me.id == ids[0]:
		me.global_position = main.world.bedside(main.world.beds[2])
		await create_timer(0.5).timeout
		main.request_revive.rpc_id(1, ids[1])
	check("разбудили", await until(func(): return not main.players[ids[1]].downed and not main.other.on, 8.0))
	check("он вышел у всех", await until(func(): return main.monster.visible, 8.0))
	if role == "host":
		main.monster.set_physics_process(false)
		s.go(s.Step.INSIDE)
	check("лифт ждёт", await until(func(): return s.step == s.Step.INSIDE, 5.0))
	me.global_position = Vector3(me.index % 4 * 0.6 - 1.0, 0.1, -41.8 + me.index / 4 * 0.9)
	await create_timer(1.2).timeout
	if role == "host":
		hand.aim("cage_door")
		main.work.request_drive(  "cage_door", 1.0)
	check("едут вниз вместе", await until(func(): return s.step == s.Step.DOWN and main.players.values().all(func(p): return p.global_position.y < -3.0), 10.0))
	check("конец у всех", await until(func(): return not main.playing and main.ui._end.visible, 12.0))
	await create_timer(1.0).timeout
	print("ИТОГ [%s]: ошибок %d" % [role, fails])
	quit(fails)
