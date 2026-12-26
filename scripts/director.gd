extends RefCounted
## Нежданчики. Думает только хост. За ночь случается лишь часть из них,
## в случайном порядке, с большими паузами и только когда они к месту.

const EVENTS := ["name", "echo", "whisper", "extra", "steps", "count"]
const PER_NIGHT := 5
const FIRST := Vector2(80.0, 120.0)
const PAUSE := Vector2(85.0, 150.0)
const CALLS := Vector2(50.0, 80.0)     # последняя ночь: как часто зовёт игроков

var main: Node
var deck: Array = []
var _next := 0.0
var _steps_left := 0          # сколько ещё чужих шагов за спиной
var _step_time := 0.0
var _step_who := 0


func _init(owner_main: Node) -> void:
	main = owner_main
	deck = EVENTS.duplicate()
	deck.shuffle()
	deck.resize(PER_NIGHT)
	_next = main.clock + randf_range(FIRST.x, FIRST.y)
	if main.finale:                          # тут пугает другое: он зовёт вас
		deck.clear()
		_next = main.clock + 40.0


func tick(delta: float) -> void:
	_walk_behind(delta)
	if main.finale:
		_call_someone()
		return
	if main.clock < _next or deck.is_empty():
		return
	_next = main.clock + 8.0                 # не подошёл момент, попробуем скоро
	for e in deck:
		if run(e):
			deck.erase(e)
			_next = main.clock + randf_range(PAUSE.x, PAUSE.y)
			return


## Возвращает false, если сейчас не к месту.
func run(event: String) -> bool:
	var active: Array = main.players.values().filter(func(p): return p.is_active())
	if active.is_empty():
		return false
	var p: Node3D = active.pick_random()
	var alone: Array = active.filter(func(a): return not active.any(func(o): return o != a and o.global_position.distance_to(a.global_position) < 10.0))
	match event:
		"name":           # громкоговоритель зовёт тебя твоим же голосом
			main.lend(p.id, "speaker", "name", _nearest_speaker(p))
		"echo":           # повторяет сказанное давно, может, ещё в лобби
			main.lend(p.id, "speaker", "first", _nearest_speaker(p))
		"whisper":        # друг далеко, но шепчет у тебя за спиной
			if alone.is_empty():
				return false
			var victim: Node3D = alone.pick_random()
			var others: Array = main.players.values().filter(func(o): return o != victim)
			main.lend(others.pick_random().id if others.size() else victim.id, "whisper", "any", victim.id)
		"extra":          # волна показывает на одного больше
			if main.night_factor() < 0.8:
				return false
			main.extra_pending = true
		"steps":          # шаги за спиной, которые замолкают вплотную
			if alone.is_empty():
				return false
			_step_who = alone.pick_random().id
			_steps_left = 7
			_step_time = 0.0
		"count":          # считает отряд и ошибается на одного
			main.count_children.rpc()
	return true


func _call_someone() -> void:
	if main.clock < _next or main.answered:
		return
	var active: Array = main.players.values().filter(func(p): return p.is_active() and p.radio < 0)
	if active.is_empty():
		_next = main.clock + 5.0
		return
	var p: Node3D = active.pick_random()
	main.call_player(p.id, _nearest_speaker(p))
	_next = main.clock + randf_range(CALLS.x, CALLS.y)


func _nearest_speaker(p: Node3D) -> int:
	var best := 0
	for i in 4:
		if p.global_position.distance_to(main.World.Camp.SPEAKERS[i]) < p.global_position.distance_to(main.World.Camp.SPEAKERS[best]):
			best = i
	return best


func _walk_behind(delta: float) -> void:
	if _steps_left <= 0:
		return
	_step_time -= delta
	if _step_time > 0.0:
		return
	_step_time = 0.62
	_steps_left -= 1
	var p: Node3D = main.players.get(_step_who)
	if not p or not p.is_active():
		_steps_left = 0
		return
	var back := p.global_transform.basis.z * Vector3(1, 0, 1)
	main.false_step.rpc(p.global_position + back.normalized() * (1.6 + _steps_left * 0.9))
