extends Node
## Сюжет первого уровня «Станция». Шаги решает хост, показывает каждый у себя.
## Узел есть у всех всегда: /root/Main/Story. Полный сценарий в Сюжет.md.

const Scares = preload("res://scripts/scares.gd")
const Station = preload("res://scripts/station.gd")
const Grisha = preload("res://scripts/grisha.gd")
const Sfx = preload("res://scripts/sfx.gd")
const DIR := "res://assets/story/"
const REACH := 3.0
const NAME_TIME := 6.0        # сколько ждём, пока все назовутся
const LIFT_TIME := 38.0
const DUSK := 0.66            # вечер до того, как всё сломается

enum Step { DRIVE, CANTEEN, COATS, STORE, POWER, BREAKER, TAPE, BREAK, VAN, ROAD, RESTART, LEVER, WAIT, INSIDE, DOWN, DONE }

const GOAL := {
	Step.DRIVE: "Слушайте Веру", Step.CANTEEN: "Осмотрите столовую в жилом корпусе", Step.COATS: "Осмотрите спальню: по коридору налево",
	Step.STORE: "Кто-то стучит из склада, в том же коридоре", Step.POWER: "Заведите генератор: котельная", Step.BREAKER: "Включите щит: котельная", Step.TAPE: "Прослушайте запись: радиорубка на холме", Step.BREAK: "Слушайте запись",
	Step.VAN: "Бегите к машине", Step.ROAD: "Уходите по дороге", Step.RESTART: "Снова запустите генератор. Он слышит шум",
	Step.LEVER: "Вызовите лифт: буровой корпус", Step.WAIT: "Продержитесь, пока едет лифт", Step.INSIDE: "Все в кабину лифта",
	Step.DOWN: "", Step.DONE: "",
}
# Дела руками: цепочки. Внутри одной скобки можно делать разом, это работа для нескольких человек. Сами вещи в station.gd
const JOBS := {
	Step.CANTEEN: [["kettle", "card", "knob"]], Step.COATS: [["pocket1", "pocket2", "pocket3", "pocket4"]],
	Step.POWER: [["battery_in", "fuel_cap", "crank_in"], ["fuel_in"], ["fuel_valve"], ["crank"]],        # crank идёт, только пока другой качает primer
	Step.BREAKER: [["fuse1", "fuse2", "fuse3"], ["knife1", "knife2", "knife3", "knife4", "knife5", "knife6"]],
	Step.TAPE: [["rack_power", "reel_on"], ["reel_thread"], ["play"]], Step.RESTART: [["fuel_valve"], ["crank"]],
	Step.LEVER: [["water_valve"], ["lever"]], Step.INSIDE: [["cage_door"]],
}
const AGAIN := ["fuel_valve", "primer", "crank"]      # генератор во второй раз
const TEXT := {
	"drive1": "Машина, я диспетчер Вера. Как слышно? Повторяю задачу.", "drive2": "Станция «Скважина». Четырнадцать человек. Связи с ними нет седьмой день.",
	"drive3": "Найдите людей и возвращайтесь. Больше от вас ничего не нужно.", "drive4": "Проверка связи. Пусть каждый назовёт себя. Говорите сейчас.",
	"hear2": "Приняла. Слышу вас обоих.", "hear3": "Приняла. Слышу всех троих.", "hear4": "Приняла. Слышу всех четверых.", "hear5": "Приняла. Слышу всех пятерых.", "hear6": "Приняла. Слышу всех шестерых.", "hear7": "Приняла. Слышу всех семерых.", "hear8": "Приняла. Слышу всех восьмерых.", "hear9": "Приняла. Слышу всех девятерых.",
	"drive5": "Дальше дороги нет. Приехали. Я буду с вами на связи.", "arrive": "Начните со столовой. Там горит свет. Возможно, люди там.",
	"tea": "Чай горячий? Странно. Они молчат уже неделю. Посмотрите спальню, она дальше по коридору.", "coats": "Четырнадцать курток, и все на месте. Значит, никто не уходил.",
	"power": "Хорошо. Теперь вас видно. На холме радиорубка, там магнитофон. Они записывали звук со дна. Послушайте последнюю запись.",
	"run": "Что у вас случилось? Уходите оттуда. Немедленно. К машине.", "van": "Машины нет? Этого не может быть. Идите по дороге. Она там одна.",
	"loop": "Вы опять на станции. Дорога больше никуда не ведёт.", "lift": "Слушайте меня. Остался только лифт. Запустите генератор ещё раз. И тише. Оно идёт на звук.",
	"lever": "Есть ток. Теперь вызовите лифт. Он в буровом корпусе.", "wait": "Лифт поднимается. Он громкий. Продержитесь.", "inside": "Все в кабину. Быстрее.",
	"down": "Молодцы. Спускайтесь. Я вас жду внизу.", "ask": "И ещё одно. Ответьте вслух на вопрос, который видите. Мне нужно запомнить ваш голос.", "many": "Кто это с вами говорит? У меня в списке его нет.", "fuel": "Вам нужен свет. Канистры во дворе, у грузовика. Генератор в котельной.", "plan": "Порядок на щите есть на плане. Читайте вслух тому, кто у щита.", "mute": "Вы давно молчите. Скажите что-нибудь. Пожалуйста.", "lost": "Один из вас пропал. Я его больше не слышу.", "back": "Всё. Слышу его снова.",
	"tape": "Запись сорок один. Глубина двенадцать тысяч метров. Опускаем микрофон. Тишина. Нет. Подождите. Там кто-то говорит.",
}

var main: Node
var active := false
var step := Step.DRIVE
var time := 0.0               # сколько идёт шаг
var dark := DUSK              # темнота, 0..1
var torches := true           # фонари ещё работают
var scares: Node3D
var naming := false           # сейчас Вера ждёт имена
var speed := 1.0              # тесты ускоряют речь
var _cue := 0                 # номер сценки: новая обрывает старую
var _radio: AudioStreamPlayer
var _clips := {}
var _name_clip: Array[PackedByteArray] = []
var _hum := 0.0
var _looped := false
var _inside := 0.0
var _hold := 0.0
var _skips: Array = []        # кто хочет пропустить дорогу
# Вопросы из машины: каждому свой, отвечают вслух
const QUESTIONS := ["Чего ты боялся маленьким?", "Кому ты так и не позвонил?", "Что ты взял бы из горящего дома?", "Какой запах напоминает тебе дом?", "За что тебе до сих пор стыдно?", "Кого ты позовёшь, если станет страшно?"]
var question := ""             # мой вопрос
var grisha: Node3D
var knob := 0                  # сколько рубильников включено верно
var _choice := 0.0             # Гриша уже спросил, ждёт решения
var _asked := false
var _still := 0.0              # сколько никто ничего не делает
var taken := {}                # игрок: сколько слов у него забрали
var stuck := false             # лифт застрял, ждёт рычага лебёдки
var _jammed := false
var _told := false            # куртку уже пересчитали второй раз


func _ready() -> void:
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Game"
	_radio.volume_db = 3.0
	add_child(_radio)
	main.mic.voice.connect(_on_voice)


## Матч построен, игроки стоят. Дальше история.
func begin() -> void:
	active = true
	torches = true
	dark = DUSK
	_looped = false
	_told = false
	stuck = false
	_jammed = false
	_name_clip.clear()
	_skips = []
	question = ""
	knob = 0
	_choice = 0.0
	_asked = false
	_still = 0.0
	taken.clear()
	grisha = Grisha.new()
	grisha.name = "Grisha"
	grisha.main = main
	main.world.add_child(grisha)
	grisha.global_position = Vector3(-32.4, 0.05, -1.0)
	_lock_store(true)
	_dress()
	scares = Scares.new()
	scares.name = "Scares"
	scares.main = main
	main.world.add_child(scares)
	main.fear.begin()
	main.monster.visible = false
	main.monster.set_physics_process(false)
	main.quiet.set_physics_process(false)
	_play(Step.DRIVE)


func stop() -> void:
	active = false
	_cue += 1
	if _radio:
		_radio.stop()


func goal() -> String:
	if naming:
		return question if question != "" else "Назови себя вслух"
	if main.work.busy():
		return "%s\n%s" % [GOAL[step], main.work.goal()]
	return GOAL[step]


## Куда вести игрока: метка на экране.
func target() -> Vector3:
	if main.work.busy():
		var at: Vector3 = main.work.target()
		if at != Vector3.INF:
			return at
	match step:
		Step.STORE: return main.world.spots["store"]
		Step.BREAKER: return main.world.spots["breaker"]
		Step.VAN: return main.world.spots["van"]
		Step.ROAD: return main.world.spots["road"]
		Step.WAIT, Step.INSIDE: return main.world.spots["lift"] + Vector3.UP * 1.4
	return Vector3.INF


func level() -> int:
	return 1 if step >= Step.WAIT else 0       # под конец он зовёт вашими голосами


# --- Справочник -------------------------------------------------------------

const DONE_TEXT := {
	Step.CANTEEN: "Столовая. Чай на столе горячий, радио играет. Людей нет.", Step.COATS: "Спальня. Четырнадцать курток на вешалке. Ушли без них?", Step.STORE: "На складе кто-то живой.",
	Step.POWER: "Генератор заправлен.", Step.BREAKER: "Щит включён. На станции есть свет.", Step.TAPE: "Радиорубка. Нашли магнитофон с записью № 41.",
	Step.VAN: "Машины на месте нет.", Step.ROAD: "Дорога приводит обратно на станцию.", Step.RESTART: "Генератор снова запущен.", Step.LEVER: "Лифт вызван.",
}
const HOW := {
	Step.CANTEEN: "Жилой корпус слева от ворот, длинный, кирпичный. Дверь под лампой. Столовая сразу за ней.", Step.COATS: "Из столовой дверь в коридор. Спальня налево, дверь открыта.",
	Step.POWER: "Красные канистры на складе ГСМ и у грузовика посреди двора. Возьмите одну (E) и отнесите в котельную: кирпичный дом с трубой, справа. Ещё нужны пусковая рукоятка из мастерской и аккумулятор из гаража, он тяжёлый: несите вдвоём. Потом один качает насос и держит давление, а другой в это время быстро крутит рукоятку.", Step.STORE: "Коридор жилого корпуса, дверь с надписью «Склад», напротив душевой.", Step.BREAKER: "Щит на стене котельной, слева от генератора. Сначала вставьте три предохранителя: они в гараже, лаборатории, мастерской и на проходной. Потом опустите четыре рубильника в верном порядке: держите E и тяните мышь вниз. Порядок написан на плане (Tab), но у самого щита темно и план не прочесть. Пусть один читает издалека, а другой включает. Ошибка бьёт током и гремит.", Step.TAPE: "Рубка стоит на холме справа, за котельной. Бобина № 41 в лаборатории. Подайте питание, поставьте бобину, заправьте плёнку и включите.",
	Step.VAN: "К воротам, туда, где оставили машину.", Step.ROAD: "Через ворота и прямо по дороге.", Step.RESTART: "Котельная. Один качает насос, другой крутит рукоятку. Всё гремит. Если вас больше двух, остальные отвлекают.",
	Step.LEVER: "Буровой корпус: огромный цех с красными буквами. Разделитесь. Один крутит задвижку в насосной, но давление видно только на манометре у лифта: пусть друг говорит, крутить ещё или хватит. Потом один держит тормоз лебёдки, другой опускает рычаг.", Step.WAIT: "Лифт едет почти минуту и гремит. Держитесь подальше от того, кто идёт на звук.", Step.INSIDE: "Все должны встать в кабину. Потом опустите решётку изнутри.",
}


func journal_tasks() -> String:
	var text := "СЕЙЧАС\n%s\n" % goal()
	if HOW.has(step):
		text += "\n%s\n" % HOW[step]
	text += "\n\nУЖЕ СДЕЛАНО\n"
	var any := false
	for s in DONE_TEXT:
		if s < step:
			text += "•  %s\n" % DONE_TEXT[s]
			any = true
	return text if any else text + "Пока ничего."


func journal_facts() -> String:
	var text := "•  Станция «Скважина». Четырнадцать человек, связи нет седьмой день.\n•  Диспетчер Вера ведёт нас по рации.\n•  Вещи можно брать и бросать. Всё, что падает, гремит.\n"
	if step > Step.BREAK:
		text += "\nОНО\n•  Не видит. Идёт на звук: шаги, голос, двери, упавшие вещи.\n•  Брошенная бутылка уведёт его в сторону.\n•  Красться (Ctrl) можно прямо рядом с ним.\n•  За закрытой дверью оно вас не заметит, но дверь его не остановит.\n•  Гром заглушает шаги.\n•  Если оно схватит друга, крикните рядом: может бросить. Иначе ищите друга на койке в спальне.\n•  Оно говорит нашими голосами. Проверяйте, кто зовёт.\n"
		text += "\nТЕМНОТА\n•  Фонари не работают. Звук показывает, что вокруг: скажите что-нибудь или топните.\n"
	return text


# --- Хост: переходы ---------------------------------------------------------

func go(next: int) -> void:
	_go.rpc(next)


@rpc("authority", "call_local", "reliable")
func _go(next: int) -> void:
	if active:
		_play(next)


func tick(delta: float) -> void:
	time += delta
	var here: Array = main.players.values().filter(func(p): return p.is_active())
	main.fear.tick(delta)
	main.work.tick(delta)
	match step:
		Step.DRIVE:                           # кто вышел из игры, того не ждём
			if main.players.keys().all(func(id): return _skips.has(id)):
				go(Step.CANTEEN)
		Step.CANTEEN, Step.COATS, Step.STORE, Step.POWER, Step.BREAKER, Step.TAPE:
			_hint_step(delta, here)
		Step.VAN:
			if time > 3.0 and here.any(func(p): return p.global_position.distance_to(Station.VAN) < 9.0):
				go(Step.ROAD)
		Step.ROAD:
			if _looped or time > 75.0:
				go(Step.RESTART)
		Step.RESTART, Step.LEVER:
			_wake_monster()
		Step.WAIT:
			_wake_monster()
			_hum -= delta
			if _hum <= 0.0:                    # лифт гремит: волна показывает двор, но он тоже слышит
				_hum = 2.2
				main.make_noise(Station.LIFT + Vector3.UP * 2.0, 34.0, main.Kind.SPEAKER)
				if int(time) % 9 < 2:
					main.monster.hear(Station.LIFT, 1000.0)
			if stuck:
				time -= delta
			elif not _jammed and time > LIFT_TIME * 0.45 * speed:
				_jam.rpc()
			if time > LIFT_TIME * speed:
				_inside = 0.0
				go(Step.INSIDE)
		Step.INSIDE:
			_wake_monster()
			var up: Array = main.players.values().filter(func(p): return not p.escaped)
			_inside = _inside + delta if up.all(in_cage) else 0.0


func in_cage(p: Node3D) -> bool:
	var d := (p.global_position - Station.LIFT).abs()
	return p.is_active() and d.x < Station.LIFT_HALF and d.z < Station.LIFT_HALF


func _wake_monster() -> void:
	var m = main.monster
	if m.visible:
		return
	# Выходит там, где дальше всего от людей
	var best := Vector3.ZERO
	var far := -1.0
	for at in [Vector3(-25, 0.3, 45), Vector3(24, 0.3, 40), Vector3(-30, 0.3, -30), Vector3(26, 0.3, -44)]:
		var d := 999.0
		for p in main.players.values():
			d = minf(d, p.global_position.distance_to(at))
		if d > far:
			far = d
			best = at
	_show_monster.rpc(best)


@rpc("authority", "call_local", "reliable")
func _show_monster(at: Vector3) -> void:
	if not active:
		return
	var m = main.monster
	m.global_position = at
	m.visible = true
	m._target_pos = at
	m.goal = at
	m._calm = 0.0
	m.set_physics_process(true)
	if multiplayer.is_server():
		main.make_noise.call_deferred(at + Vector3.UP * 2.0, 30.0, main.Kind.MONSTER)


# --- Дела руками: что из них следует ------------------------------------------

## Хост: вещь доделали.
func part_done(id: String, _who: int) -> void:
	if id == main.work._loot:                      # ключ нашёлся, остальные карманы не нужны
		main.work.skip.rpc(["pocket1", "pocket2", "pocket3", "pocket4"])


## Хост: цепочка шага пройдена.
func chain_done() -> void:
	match step:
		Step.STORE:
			_chosen.rpc(true)
		Step.WAIT:
			_unjam.rpc()
		Step.INSIDE:
			if _inside > 0.15:
				go(Step.DOWN)
			else:
				_early.rpc()
		Step.BREAKER:
			pass
		_:
			_later(0.8 * speed, func(): go(step + 1))


@rpc("authority", "call_local", "reliable")
func _early() -> void:
	main.ui.flash("Решётка не закроется: внутри не все", 4.0)
	main.work.start(JOBS[Step.INSIDE], ["cage_door"])


@rpc("authority", "call_local", "reliable")
func _aim(v: float) -> void:
	main.work.parts["water_valve"].aim = v


@rpc("authority", "call_local", "reliable")
func _hide_key(n: int) -> void:
	main.work._loot = "pocket%d" % n


## Что увидел тот, кто это сделал.
func part_seen(id: String, who: int) -> void:
	var mine: bool = who == multiplayer.get_unique_id()
	var text := ""
	match id:
		"kettle": text = "Чайник горячий. Его кипятили только что"
		"card": text = "На карточке твоё имя: %s" % main.names.get(who, "")
		"knob":
			scares.hit("radio", -10.0)
			main.world.music(false)
			_later(2.2, func(): main.world.music(true))
			text = "На всех волнах одно и то же"
		"fuel_in": text = "Полный бак"
		"water_valve":
			main.ui.flash("Давление держится", 4.0)
	if id.begins_with("pocket"):
		text = "Ключ с биркой «Склад»" if id == main.work._loot else ["Пусто", "Спички. Отсырели", "Фотография. Лица стёрты пальцем"][int(id.right(1)) % 3]
	if mine and text != "":
		main.ui.flash(text, 4.5)


## Лифт застрял на полпути. Кто-то должен дёрнуть рычаг лебёдки.
@rpc("authority", "call_local", "reliable")
func _jam() -> void:
	_jammed = true
	stuck = true
	main.world.lift_hold(true)
	main.world.sound_at("slam", Station.LIFT, 3.0, 90.0, 0.8)
	main.work.start([["jam"]], ["jam"])
	main.ui.flash("Лифт застрял! Рычаг лебёдки у шахты", 6.0)


@rpc("authority", "call_local", "reliable")
func _unjam() -> void:
	stuck = false
	main.world.lift_hold(false)
	main.world.sound_at("latch", Station.LIFT, 2.0, 90.0)


@rpc("any_peer", "call_local", "reliable")
func request_looped() -> void:
	if multiplayer.is_server() and step == Step.ROAD:
		_looped = true


## Расстояние по земле: рубка стоит на холме.
static func _flat(p: Node3D, at: Vector3) -> float:
	return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()


# --- Игрок ------------------------------------------------------------------

## Подсказка и действие рядом с нужной вещью. Зовёт player.gd у своего игрока.
func search(p: Node3D, delta: float) -> void:
	if step == Step.DRIVE:
		_skip_step(p, delta)
	elif step == Step.STORE:
		_door_step(p)
	elif step == Step.BREAKER and main.work.now().has("knife%d" % 6) and _flat(p, main.world.spots["breaker"]) < REACH:
		p.hint = "Верно %d из %d" % [knob, main.gear.order.size()]
	if p.hint == "" and step < Step.VAN and step > Step.COATS:
		_recount(p)


## Дорогу можно пропустить: каждый держит Пробел. Едем дальше, только если согласны все.
func _skip_step(p: Node3D, delta: float) -> void:
	if _skips.has(p.id):
		p.hint = "Ждём остальных: %d из %d" % [_skips.size(), main.players.size()]
		return
	p.hint = "Держи Пробел, чтобы пропустить"
	_hold = _hold + delta if Input.is_action_pressed("jump") and main.controls_on else 0.0
	p.revive_progress = _hold / 0.6
	if _hold > 0.6:
		_hold = 0.0
		p.revive_progress = 0.0
		request_skip.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_skip() -> void:
	if multiplayer.is_server() and active and step == Step.DRIVE and not _skips.has(main._sender()):
		_skipped.rpc(_skips + [main._sender()])


@rpc("authority", "call_local", "reliable")
func _skipped(who: Array) -> void:
	_skips = who


## Дверь склада. Открывать или нет, решают игроки.
func _door_step(p: Node3D) -> void:
	if _flat(p, main.world.spots["store"]) > REACH:
		return
	if not _asked:
		p.hint = "Из-за двери кто-то говорит"
		request_ask.rpc_id(1)
	elif _choice > 0.0 and time > _choice:
		p.hint = "Отпереть замок ключом        2: не открывать"
		if Input.is_action_just_pressed("ch2"):
			request_choice.rpc_id(1, false)


@rpc("any_peer", "call_local", "reliable")
func request_ask() -> void:
	if multiplayer.is_server() and active and step == Step.STORE and not _asked:
		_ask.rpc()


@rpc("authority", "call_local", "reliable")
func _ask() -> void:
	_asked = true
	_choice = time + 6.0 * speed
	_later(6.0 * speed, func(): main.work.start([["store_lock"]]))
	_line_at("g_ask", main.world.spots["store"] + Vector3(1.0, 0, 0))


@rpc("any_peer", "call_local", "reliable")
func request_choice(open: bool) -> void:
	if multiplayer.is_server() and active and step == Step.STORE and _choice > 0.0 and time > _choice:
		_chosen.rpc(open)


@rpc("authority", "call_local", "reliable")
func _chosen(open: bool) -> void:
	_choice = 0.0
	grisha.let_out = open
	if open:
		_lock_store(false)
		main.world.sound_at("latch", main.world.spots["store"], 0.0, 30.0)
		if multiplayer.is_server():
			main.things._door.rpc(_store_door(), true, false)
			grisha.follow()
			grisha.say("g_out")
	else:
		_line_at("g_left", main.world.spots["store"] + Vector3(1.0, 0, 0))
	if multiplayer.is_server():
		_later(5.5 * speed, func(): go(Step.POWER))


func _store_door() -> int:
	for i in main.things.doors.size():
		if main.things.doors[i].mid.distance_to(Vector3(-35.4, 0, -1.0)) < 0.6:
			return i
	return 0


func _lock_store(on: bool) -> void:
	main.things.doors[_store_door()].locked = on


func _knocks() -> void:
	if step != Step.STORE or _asked:
		return
	for i in 3:
		_later(i * 0.5, func(): main.world.sound_at("knock_%d" % (i % 2), main.world.spots["store"], 3.0, 50.0, 1.1))
	_later(1.8, func():
		if not _asked:
			_line_at("g_knock", main.world.spots["store"] + Vector3(1.0, 0, 0), 60.0))
	_later(14.0, _knocks)


## Щит: четыре рубильника из шести в нужном порядке. Считает хост.
@rpc("any_peer", "call_local", "reliable")
func request_knife(i: int) -> void:
	var p = main.players.get(main._sender())
	if multiplayer.is_server() and p and p.is_active() and _flat(p, main.world.spots["breaker"]) < REACH + 1.0:
		knife(i, p)


func knife(i: int, p: Node3D) -> void:
	if not active or step != Step.BREAKER or knob >= main.gear.order.size() or not main.work.now().has("knife%d" % i):
		return
	var right: bool = main.gear.order[knob] == i
	_knife.rpc(i, right, knob + 1 if right else 0, p.id)
	if right and knob >= main.gear.order.size():
		_later(0.9 * speed, func(): go(Step.TAPE))


@rpc("authority", "call_local", "reliable")
func _knife(i: int, right: bool, count: int, who: int) -> void:
	knob = count
	var at: Vector3 = main.world.spots["breaker"]
	if right:
		main.work.parts["knife%d" % i].finish()
	else:
		for n in range(1, 7):
			main.work.parts["knife%d" % n].reset()
	if main.work.grab.begins_with("knife"):
		main.work.grab = ""
	main.world.sound_at("breaker", at, 2.0, 40.0, randf_range(0.95, 1.1))
	if right:
		return
	main.world.sound_at("shock", at, 4.0, 60.0)
	main.world.pulses.add(at, 16.0, 6)
	if who == multiplayer.get_unique_id():
		scares.shake(0.9)
		scares._dark = 0.8
		main.ui.flash("Ударило током. Порядок сбился, сначала", 3.0)
	if multiplayer.is_server():
		main.make_noise(at, 26.0, main.Kind.IMPACT)
		main.fear.stir(who, 0.5)


## Далеко за забором кто-то идёт и поёт. Подойти нельзя, он уходит в лес.
func _parade() -> void:
	if grisha.let_out:
		_later(2.5, func(): grisha.say("g_see"))
	scares.parade(Vector3(49.5, 0, 34), Vector3(49.5, 0, -6))


## Подсказать, если долго стоят без дела.
func _hint_step(delta: float, here: Array) -> void:
	var moved := here.any(func(p): return p.velocity.length() > 1.0 or p._pace.length() > 1.0)
	_still = _still + delta * (0.3 if moved else 1.0) if time > 20.0 else 0.0
	if _still > 55.0:
		_still = 0.0
		if grisha.let_out and here.size():
			grisha.say("g_idle")


## Мелочи, от которых не по себе: таблички с вашими именами, чужая куртка.
func _dress() -> void:
	var ids: Array = main.names.keys()
	ids.sort()
	for i in ids.size():
		var card := Label3D.new()
		card.text = main.names[ids[i]]
		card.font_size = 40
		card.pixel_size = 0.0016
		card.modulate = Color(0.10, 0.07, 0.05)
		card.outline_size = 0
		card.shaded = true
		main.world.add_child(card)
		var at := Vector3(-34.4 + (i % 3) * 0.95, 0.845, 26.86 + (i / 3) * 1.08)
		card.position = at
		card.rotation = Vector3(-PI / 2.0 + 0.35, 0.0 if i < 3 else PI, 0)
		main.things.paper_at(at + Vector3(0, -0.012, 0))
	# На куртке у каждого своё имя: друзья будут спорить, чья она
	var coat: MeshInstance3D = main.world.plan.coats[5]
	var tag := Label3D.new()
	tag.text = main.names.get(multiplayer.get_unique_id(), "")
	tag.font_size = 44
	tag.pixel_size = 0.0014
	tag.modulate = Color(0.75, 0.7, 0.55)
	tag.outline_modulate = Color(0.08, 0.06, 0.04)
	tag.outline_size = 10
	tag.shaded = true
	coat.add_child(tag)
	tag.position = Vector3(0.0, -0.30, 0.125)


# --- Реплики на месте --------------------------------------------------------

func _line_at(line: String, at: Vector3, far := 24.0) -> void:
	play_line(line, at, "Гриша", far)


## Голос из точки мира: Гриша, плёнка. Слышно только рядом, подпись тоже.
func play_line(line: String, at: Vector3, who: String, far := 20.0) -> AudioStreamPlayer3D:
	var path := DIR + line + ".wav"
	if not _clips.has(path) and FileAccess.file_exists(path):
		_clips[path] = AudioStreamWAV.load_from_file(path)
	if not _clips.has(path):
		return null
	var a: AudioStreamPlayer3D = main.world._player_at(_clips[path], at, 5.0, far)
	a.finished.connect(a.queue_free)
	a.play()
	var me = main.local_player()
	if me and me.global_position.distance_to(at) < far * 0.8:
		var text: String = Grisha.LINES.get(line, "")
		if text != "":
			main.ui.subtitle(text, _clips[path].get_length() + 0.8, who)
	return a


@rpc("authority", "call_local", "reliable")
func grisha_says(line: String) -> void:
	if active and is_instance_valid(grisha):
		var a := play_line(line, grisha.global_position + Vector3.UP * 1.6, "Гриша")
		if a:
			a.reparent(grisha)


@rpc("authority", "unreliable")
func grisha_at(pos: Vector3, yaw: float, crouch: bool) -> void:
	if active and is_instance_valid(grisha):
		grisha.sync(pos, yaw, crouch)


## Что услышит микрофон, кроме него самого.
func voices_around() -> Array:
	var list := []
	if step <= Step.STORE and not grisha.let_out:
		list.append([main.world.spots["store"] + Vector3(2.5, 0, 0), "sob", 45.0])
	for n in main.things.notes:
		if n.sound != "" and not main.things.read.has(main.things.notes.find(n)):
			list.append([n.node.global_position, "waltz", 40.0])
	if step >= Step.TAPE:
		list.append([Station.LIFT + Vector3.DOWN * 6.0, "other", 70.0])
	return list


## Куртки можно пересчитать ещё раз.
func _recount(p: Node3D) -> void:
	if _flat(p, main.world.spots["coats"]) > REACH - 0.5:
		return
	p.hint = "E: пересчитать куртки"
	if Input.is_action_just_pressed("use"):
		var n: int = main.world.plan.coats.filter(func(c): return c.visible).size()
		main.ui.flash("Четырнадцать курток" if n == 14 else "Тринадцать. Их было четырнадцать", 5.0)
		if n < 14 and not _told:
			_told = true
			scares.hit("breath", -7.0)


## Туман разворачивает: уйдёшь по дороге и выйдешь к станции с другой стороны.
func edge(p: Node3D) -> void:
	var at: Vector3 = p.global_position
	var far := maxf(absf(at.x), absf(at.z))
	if step < Step.VAN:
		if far > 66.0:
			p.global_position = Vector3(clampf(at.x, -66, 66), at.y, clampf(at.z, -66, 66))
			main.ui.flash("Там только лес. Люди могут быть на станции", 3.0)
	elif far > main.world.EDGE:
		var back := Vector3(-at.x, 0, -at.z) * 0.93
		back.y = main.world.height(back.x, back.z) + 0.3
		p.global_position = back
		scares.hit("deep", -14.0, 1.6)
		request_looped.rpc_id(1)


func _later(sec: float, what: Callable) -> void:
	var cue := _cue
	get_tree().create_timer(sec).timeout.connect(func():
		if active and cue == _cue:
			what.call())


# --- Сценки. Идут у каждого сами, начинаются по команде хоста ----------------

func _play(next: int) -> void:
	step = next
	time = 0.0
	_hold = 0.0
	naming = false
	_cue += 1
	var w = main.world
	main.work.start(JOBS.get(step, []), AGAIN if step == Step.RESTART else [])
	match step:
		Step.DRIVE: _drive(_cue)
		Step.CANTEEN:
			_radio.stop()                     # дорогу могли пропустить на полуслове
			main.ui.subtitle("", 0.0, "")
			_arrive(_cue)
		Step.COATS:
			_say(["tea"])
			if multiplayer.is_server():
				_hide_key.rpc(randi() % 4 + 1)
		Step.STORE:
			_say(["coats"])
			_later(3.0, func(): _knocks())
		Step.POWER: _say(["", "many", "fuel"] if grisha.let_out else ["", "fuel"], 6.0)
		Step.BREAKER:
			w.motor(true)
			w.sound_at("latch", w.spots["generator"], 0.0, 60.0)
			knob = 0
			_say(["", "plan"], 1.6)
			if grisha.let_out:
				_later(7.0, func(): grisha.say("g_power"))
		Step.TAPE:
			w.power(true, 2.6, w.spots["generator"])
			_say(["", "power"], 3.4)
			_later(5.0, func(): _parade())
		Step.BREAK: _break(_cue)
		Step.VAN:
			_say(["run"])
			if grisha.let_out:
				_later(2.0, func(): grisha.say("g_dark"))
		Step.ROAD: _say(["van"])
		Step.RESTART: _say(["loop", "lift"])
		Step.LEVER:
			w.motor(true)
			w.beacon = true
			w.power(true, 0.0, Vector3.ZERO, func(at): return Vector2(at.x - Station.LIFT.x, at.z - Station.LIFT.z).length() < 17.0)
			_say(["lever"])
			if multiplayer.is_server():
				_aim.rpc(randf_range(0.34, 0.82))
			if multiplayer.is_server():              # свет вспыхнул, и он стоит рядом
				var near: Array = main.players.values().filter(func(p): return p.is_active() and _flat(p, w.spots["generator"]) < 9.0)
				if near.size():
					var f: Vector3 = -near[0].global_transform.basis.z
					main.fear.doorway.rpc(near[0].global_position + Vector3(f.x, 0, f.z).normalized().rotated(Vector3.UP, 0.7) * 4.0)
			if multiplayer.is_server() and not grisha.let_out:      # сам выбрался и догоняет у лифта
				_later(4.0, func():
					grisha.follow(Vector3(-13.0, 0.1, -46.0))
					_later(16.0, func(): grisha.say("g_back")))
		Step.WAIT:
			w.lift_up(LIFT_TIME * speed)
			w.sound_at("latch", Station.LIFT, 4.0, 90.0)
			w._player_at(Sfx.get_sound("lift", true), Station.LIFT, -7.0, 80.0).play()
			_say(["wait"])
		Step.INSIDE:
			w.sound_at("latch", Station.LIFT, 4.0, 90.0, 0.8)
			_say(["inside"])
		Step.DOWN: _down(_cue)


func _pause(sec: float) -> void:
	await get_tree().create_timer(maxf(0.02, sec * speed)).timeout


func _alive(cue: int) -> bool:
	return is_inside_tree() and active and cue == _cue


## Вера по рации. Возвращает, когда договорила. Пустая строка это пауза.
func _say(lines: Array, gap := 0.0) -> void:
	var cue := _cue
	var mine: bool = step == Step.DRIVE or main.gear.mine("radio")      # в машине слышат все, дальше только хозяин рации
	for name_: String in lines:
		if name_ == "":
			await _pause(gap)
			if not _alive(cue):
				return
			continue
		var path := DIR + name_ + ".wav"
		if not _clips.has(path) and FileAccess.file_exists(path):
			_clips[path] = AudioStreamWAV.load_from_file(path)
		main.ui.journal_news()
		scares.hit("radio", -8.0 if mine else -24.0)
		await _pause(0.35)
		if not _alive(cue):
			return
		var sec := 4.0
		if _clips.has(path):
			sec = _clips[path].get_length()
			if mine:
				_radio.stream = _clips[path]
				_radio.play()
		if mine:
			main.ui.subtitle(TEXT[name_], sec + 0.6, "Вера")
		await _pause(sec + 0.4)
		if not _alive(cue):
			return


func _drive(cue: int) -> void:
	var w = main.world
	w.start_ride()
	dark = 0.80
	await _pause(3.5)
	if not _alive(cue):
		return
	await _say(["drive1", "drive2", "drive3", "drive4"])
	if not _alive(cue):
		return
	naming = true
	_name_clip.clear()
	await _pause(NAME_TIME)
	naming = false
	if not _alive(cue):
		return
	if _name_clip.size() > 24:
		main.mic.name_clip = _name_clip.duplicate()
	await _say(["ask"])
	if not _alive(cue):
		return
	question = QUESTIONS[(main.local_player().index * 5 + randi() % 6) % QUESTIONS.size()] if main.local_player() else ""
	naming = true
	await _pause(NAME_TIME + 1.0)
	naming = false
	question = ""
	if not _alive(cue):
		return
	# Слышит на одного больше, чем сидит в машине
	await _say(["hear%d" % clampi(main.players.size() + 1, 2, 9)])
	await _pause(1.6)
	if not _alive(cue):
		return
	await _say(["drive5"])
	if _alive(cue) and multiplayer.is_server():
		go(Step.CANTEEN)


func _on_voice(data: PackedByteArray, _loud: float) -> void:
	if naming and _name_clip.size() < 125:
		_name_clip.append(data)


func _arrive(cue: int) -> void:
	var w = main.world
	main.ui.fade(1.0)
	w.stop_ride()
	dark = DUSK
	w.music(true)
	w.power(true, 0.0, Vector3.ZERO, func(at): return Station.PLACES["Столовая"].grow(1.6).has_point(Vector2(at.x, at.z)))
	var me = main.local_player()
	if me:
		me.global_position = w.spawn + main.place_in_row(me.index)
		me.rotation.y = 0.0
	await _pause(1.6)
	if multiplayer.is_server():
		main.gear.give_out()
	if _alive(cue):
		await _say(["arrive"])


## Перелом. Запись, твой голос, свет гаснет, тишина и удар.
func _break(cue: int) -> void:
	var w = main.world
	var at: Vector3 = w.spots["tape"]
	var hiss: AudioStreamPlayer3D = w._player_at(Sfx.get_sound("tape", true), at, -9.0, 24.0)
	hiss.play()
	var path := DIR + "tape.wav"
	if not _clips.has(path) and FileAccess.file_exists(path):
		_clips[path] = AudioStreamWAV.load_from_file(path)
	var talk: AudioStreamPlayer3D = w._player_at(_clips.get(path), at, 3.0, 34.0)
	talk.play()
	var sec: float = _clips[path].get_length() if _clips.has(path) else 12.0
	main.ui.subtitle(TEXT["tape"], sec, "Запись")
	await _pause(sec + 0.8)
	if not _alive(cue):
		return
	# Со дна отвечает твой собственный голос: то, что ты сказал в машине
	if multiplayer.is_server():
		_answer_from_below.rpc_id(main.players.keys().pick_random())
	main.ui.subtitle("...", 3.0, "Запись")
	await _pause(3.4)
	if not _alive(cue):
		return
	scares.hit("deep", 0.0)
	w.power(false, 4.6, at)
	w.music(false)
	await _pause(5.6)
	if not _alive(cue):
		return
	w.motor(false)
	talk.queue_free()
	hiss.queue_free()
	torches = false
	w.beacon = false
	dark = 1.0
	w.van.process_mode = Node.PROCESS_MODE_DISABLED
	for c in w.van.find_children("*", "CollisionShape3D", true, false):
		c.set_deferred("disabled", true)
	w.van.visible = false                             # машины больше нет, никто этого не видел
	scares.hit("slam", -4.0)
	await _pause(4.4)                                 # полная тишина
	if not _alive(cue):
		return
	scares.hit("breath", -3.0)
	await _pause(1.9)
	if not _alive(cue):
		return
	scares.lunge()
	await _pause(3.6)
	if _alive(cue) and multiplayer.is_server():
		go(Step.VAN)


@rpc("authority", "call_local", "reliable")
func _answer_from_below() -> void:
	var cue := _cue
	var clip: Array = main.mic.name_clip
	if clip.is_empty() and main._phrases.size():
		clip = main._phrases[0]
	if clip.is_empty():                               # молчал всю дорогу: отвечает голос Веры из машины
		_vera_below.rpc()
		return
	for data in clip.duplicate():
		if not active or cue != _cue:
			return
		_below.rpc(data)
		await get_tree().create_timer(main.Codec.FRAME_TIME).timeout


@rpc("any_peer", "call_local", "reliable")
func _below(data: PackedByteArray) -> void:
	if not active or not main.Codec.is_valid(data):
		return
	var out = main._voice_of(main.GHOST_VOICE)
	out.keep_all = true
	out.speaker_at = main.world.spots["tape"]
	out.move_to(out.speaker_at)
	out.receive(-1, data, 40.0, main.VoiceOut.SPEAKER)


@rpc("any_peer", "call_local", "reliable")
func _vera_below() -> void:
	var path := DIR + "drive4.wav"
	if active and _clips.has(path):
		var a: AudioStreamPlayer3D = main.world._player_at(_clips[path], main.world.spots["tape"], 2.0, 34.0)
		a.pitch_scale = 0.8
		a.play()


func _down(cue: int) -> void:
	var w = main.world
	main.monster.set_physics_process(false)
	w.sound_at("slam", Station.LIFT, 4.0, 90.0)
	w.lift_down(15.0 * speed)
	await _pause(4.2)
	if not _alive(cue):
		return
	# Удар по крыше кабины: он прыгнул следом
	scares.hit("slam", 3.0, 0.8)
	scares.hit("scream_1", 0.0)
	scares.shake(1.0)
	w.cage.get_node("Lamp").light_energy = 0.0
	await _pause(0.9)
	if not _alive(cue):
		return
	w.cage.get_node("Lamp").light_energy = 1.2
	await _pause(4.0)
	if not _alive(cue):
		return
	if multiplayer.is_server():
		grisha.say("g_lift")
	await _pause(5.0)
	if not _alive(cue):
		return
	await _say(["down"])
	main.ui.fade_out(1.6)
	await _pause(2.4)
	if _alive(cue) and multiplayer.is_server():
		_finish.rpc()


@rpc("authority", "call_local", "reliable")
func _finish() -> void:
	step = Step.DONE
	main.playing = false
	main.ui.show_story_end()
	stop()
