extends Node
## Главный узел: сеть, лобби, ход игры. Все RPC живут здесь, потому что этот
## узел есть у каждого игрока всегда. Сервер (хост) решает всё важное.

const World = preload("res://scripts/world.gd")
const StationWorld = preload("res://scripts/station_world.gd")
const Story = preload("res://scripts/story.gd")
const Things = preload("res://scripts/things.gd")
const Gear = preload("res://scripts/gear.gd")
const Fear = preload("res://scripts/fear.gd")
const Other = preload("res://scripts/other.gd")
const Work = preload("res://scripts/work.gd")
const Score = preload("res://scripts/score.gd")
const Acoustics = preload("res://scripts/acoustics.gd")
const Player = preload("res://scripts/player.gd")
const Monster = preload("res://scripts/monster.gd")
const QuietOne = preload("res://scripts/quiet_one.gd")
const Director = preload("res://scripts/director.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mic = preload("res://scripts/mic.gd")
const UI = preload("res://scripts/menu.gd")
const SteamNet = preload("res://scripts/steam_net.gd")
const VoiceOut = preload("res://scripts/voice_out.gd")
const Codec = preload("res://scripts/voice_codec.gd")

const PORT := 7777
var port := PORT              # проверки играют на разных, чтобы идти разом
const MAX_PLAYERS := 5
const REACH := 3.0
const JOIN_TIMEOUT := 20.0
const REVIVE_TIME := 4.0

# Длительность фаз, секунды
const DAY := 150.0
const DUSK := 15.0
const NIGHT := 240.0
const DAWN := 15.0
const CYCLE := DAY + DUSK + NIGHT + DAWN

const FIRST_CALL := 6.0      # первая перекличка, потом каждые сумерки
const ANSWER_REACH := 3.2
const NEXT_NAME := 16.0      # пауза между ответом и следующим именем

# Вожатый
const MAX_STRIKES := 3        # на третий раз из кровати уже не встать
const WAKE_TIME := 6.0        # встать самому, молча
const CALL_GRACE := 3.0       # финал: после имени есть секунда замолчать
const CALL_LISTEN := 8.0      # и столько надо молчать
const PHRASES := 8            # сколько своих фраз помним, только в памяти
const MONSTER_VOICE := -1     # под этим номером звучит монстр
const GHOST_VOICE := -2       # чужой голос из столба или из-за спины

# Радиорубка
const SPEAKER_RADIUS := 60.0  # докуда слышно громкоговоритель, м
const BROKEN_TIME := 60.0     # монстр сорвал громкоговоритель, с
const SIGNAL_DELAY := 15.0
const PHANTOM_VOICE := -3     # голос фантома
const VIA_HEADPHONES := 9     # голос со столба в наушники диктора

enum Kind { STEP, VOICE, MONSTER, ITEM, GATE, SPEAKER, IMPACT }

var my_name := "Игрок"
var volume := 0.3:         # звуки игры 0..1, на слух монстра не влияет
	set(v):
		volume = v
		_set_bus("Game", v)
var voice_volume := 0.6:   # голоса друзей 0..1
	set(v):
		voice_volume = v
		_set_bus("Voice", v)
const Graphics = preload("res://scripts/graphics.gd")
var quality := 1:            # картинка: 0 низкая, 1 средняя, 2 высокая
	set(v):
		quality = clampi(v, 0, 2)
		if is_inside_tree():
			Graphics.apply(self)
var sway := 1.0             # насколько качает камеру при ходьбе, 0..1
var last_ip := ""
var settings_path := "user://settings.cfg"   # в тестах пусто, чтобы не портить настройки
var voices := {}           # id -> VoiceOut, 0 = проверка своего голоса
var hear_myself := false
var names := {}            # id -> имя
var players := {}          # id -> узел Player
var world: Node3D
var monster: CharacterBody3D
var quiet: Node3D            # Тихий
var _hush := 0.0             # насколько он приглушил мир вокруг меня, 0..1
var mic: Node
var ui: CanvasLayer
var steam: Node
var story: Node              # сюжет, есть всегда
var things: Node             # двери, вещи, записки, есть всегда
var gear: Node               # роли: рация, лампа, микрофон, план
var fear: Node               # режиссёр страха
var work: Node               # дела руками
var other: Node              # та сторона, куда попадают пойманные
var acoustics: Node          # эхо комнат и звук за стеной
var score: Node              # музыка по напряжению
var mode := "story"          # story: «Скважина», camp: старый лагерь
var room_code := ""         # код комнаты Steam, пусто при игре без Steam
var _join_wait := 0.0       # сколько ещё ждать ответа хоста
var _seq := 0
var _voice_n := 0            # номера моих пакетов голоса
var _last_seq := {}
var playing := false
var controls_on := false     # false в меню и на паузе
var grab_mouse := true       # тесты выключают, чтобы не отбирать мышь
var clock := 0.0
var called := false          # перекличка уже была, имя известно
var board_read := false      # прочитали, из какого он домика
var found: Array[int] = []   # найденные следы, номера вещей
var answered := false        # ответили за всех, ворота открыты
var round := 0               # какое по счёту имя, с нуля. Чем дальше, тем страшнее
var last_clue := ""
var broken_until: Array[float] = [0.0, 0.0, 0.0, 0.0]
var signal_speaker := -1     # где сработает отложенный сигнал
var signal_at := 0.0
var _phrases: Array = []     # мои недавние фразы: [[пакеты], ...]
var _phrase: Array[PackedByteArray] = []
var _phrase_sum := 0.0
var _phrase_loud: Array = []     # громкость каждой фразы
var _phrase_used := {}
var _lend: Array[PackedByteArray] = []     # фраза, которую сейчас «говорит» монстр
var _lend_time := 0.0
var _lend_wave := 0.0
var _lend_kind := "monster"  # monster, speaker или whisper
var _lend_to := 0            # номер столба или игрока
var director: RefCounted     # нежданчики, только у хоста
var extra_pending := false
var rule := ""               # правило этой ночи, см. roll_call.gd
var force_rule := ""         # для тестов
var _next_call := FIRST_CALL
var gate_open := false
var campaign := Campaign.new()   # у хоста: кого нашли за все ночи
var campaign_path := "user://campaign.cfg"
var progress: Array = []         # то же самое, но у всех, на начало этой ночи
var finale := false              # последняя ночь: ворота открыты сразу
var last_loss := -1              # кого забрали обратно в конце ночи
var _called_id := 0              # кого только что назвал громкоговоритель
var _called_at := 0.0
var _tick := 0.0
var _item_timer := 0.0


func _ready() -> void:
	_setup_input()
	_setup_audio()
	mic = Mic.new()
	mic.name = "Mic"
	add_child(mic)
	mic.voice.connect(_on_my_voice)
	load_settings()
	if settings_path != "":
		campaign.load_from(campaign_path)
	steam = SteamNet.new()
	steam.name = "SteamNet"
	add_child(steam)
	steam.opened.connect(_on_room_open)
	steam.found.connect(_on_room_found)
	steam.failed.connect(func(text): leave(text))
	things = Things.new()
	things.name = "Things"
	things.main = self
	add_child(things)
	gear = Gear.new()
	gear.name = "Gear"
	gear.main = self
	add_child(gear)
	fear = Fear.new()
	fear.name = "Fear"
	fear.main = self
	add_child(fear)
	work = Work.new()
	work.name = "Work"
	work.main = self
	add_child(work)
	other = Other.new()
	other.name = "Other"
	other.main = self
	add_child(other)
	acoustics = Acoustics.new()
	acoustics.name = "Acoustics"
	acoustics.main = self
	add_child(acoustics)
	score = Score.new()
	score.name = "Score"
	score.main = self
	add_child(score)
	story = Story.new()
	story.name = "Story"
	story.main = self
	add_child(story)
	ui = UI.new()
	ui.name = "UI"
	ui.main = self
	add_child(ui)
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): leave("Не удалось подключиться"))
	multiplayer.server_disconnected.connect(func(): leave("Хост отключился"))


func _setup_input() -> void:
	var keys := {
		"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
		"run": KEY_SHIFT, "crouch": KEY_CTRL, "use": KEY_E, "shout": KEY_V, "torch": KEY_F, "journal": KEY_J, "plan": KEY_TAB, "listen": KEY_Q, "give": KEY_G,
		"jump": KEY_SPACE, "mic_mute": KEY_M, "talk": KEY_T, "signal": KEY_R,
		"ch0": KEY_0, "ch1": KEY_1, "ch2": KEY_2, "ch3": KEY_3, "ch4": KEY_4, "ch5": KEY_5, "ch6": KEY_6,
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[action]
		InputMap.action_add_event(action, ev)
	if not InputMap.has_action("throw"):
		InputMap.add_action("throw")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("throw", click)


func _setup_audio() -> void:
	for bus_name in ["Game", "Voice"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	# Ограничитель: даже крик друга не ударит по ушам
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -8.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Voice"), limiter)
	# Рация: голос через столб и в наушниках диктора звучит как из старого динамика
	if AudioServer.get_bus_index("Radio") == -1:
		AudioServer.add_bus()
		var radio := AudioServer.bus_count - 1
		AudioServer.set_bus_name(radio, "Radio")
		AudioServer.set_bus_send(radio, "Voice")
		var low_cut := AudioEffectHighPassFilter.new()
		low_cut.cutoff_hz = 480
		AudioServer.add_bus_effect(radio, low_cut)
		var high_cut := AudioEffectLowPassFilter.new()
		high_cut.cutoff_hz = 2700
		AudioServer.add_bus_effect(radio, high_cut)
		var rasp := AudioEffectDistortion.new()
		rasp.mode = AudioEffectDistortion.MODE_OVERDRIVE
		rasp.drive = 0.25
		rasp.post_gain = -4.0
		AudioServer.add_bus_effect(radio, rasp)
	# Голос монстра чуть ниже, чем у друга
	if AudioServer.get_bus_index("Beast") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Beast")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Voice")
		var low := AudioEffectPitchShift.new()
		low.pitch_scale = 0.93
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, low)
	volume = volume
	voice_volume = voice_volume


func _set_bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i != -1:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))


# --- Полный экран: F11 или Alt+Enter ---------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_F11 or event.keycode == KEY_ENTER and event.alt_pressed):
		set_fullscreen(not is_fullscreen())
		save_settings()
		get_viewport().set_input_as_handled()


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


func set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


# --- Настройки -----------------------------------------------------------

func load_settings() -> void:
	var c := ConfigFile.new()
	if settings_path == "" or c.load(settings_path) != OK:
		return
	last_ip = c.get_value("player", "ip", "")
	if c.get_value("video", "fullscreen", false):
		set_fullscreen(true)
	sway = c.get_value("video", "sway", sway)
	quality = c.get_value("video", "quality", quality)
	volume = c.get_value("audio", "game", volume)
	voice_volume = c.get_value("audio", "voice", voice_volume)
	mic.threshold_db = c.get_value("mic", "threshold", mic.threshold_db)
	mic.normal_db = c.get_value("mic", "normal", mic.normal_db)
	mic.mode = c.get_value("mic", "mode", mic.mode)
	mic.tuned = c.get_value("mic", "tuned2", false)      # старые настройки были для микрофона без шумодава
	mic.denoise = c.get_value("mic", "denoise", true)
	mic.echo_cancel = c.get_value("mic", "echo", true)
	var device: String = c.get_value("mic", "device", "Default")
	if device != "Default" and device in AudioServer.get_input_device_list():
		mic.set_device(device)


func save_settings() -> void:
	if settings_path == "":
		return
	var c := ConfigFile.new()
	c.set_value("player", "ip", last_ip)
	c.set_value("video", "fullscreen", is_fullscreen())
	c.set_value("video", "sway", sway)
	c.set_value("video", "quality", quality)
	c.set_value("audio", "game", volume)
	c.set_value("audio", "voice", voice_volume)
	c.set_value("mic", "threshold", mic.threshold_db)
	c.set_value("mic", "normal", mic.normal_db)
	c.set_value("mic", "mode", mic.mode)
	c.set_value("mic", "tuned2", mic.tuned)
	c.set_value("mic", "denoise", mic.denoise)
	c.set_value("mic", "echo", mic.echo_cancel)
	c.set_value("mic", "device", AudioServer.input_device)
	c.save(settings_path)


# --- Голос ---------------------------------------------------------------

## Докуда долетает голос, м: шёпот около 6, речь 18, крик 45.
## Одно правило на всё: и волна, и слух друзей, и слух монстра.
static func voice_radius(loud: float) -> float:
	if loud < 0.4:
		return remap(loud, 0.0, 0.4, 5.0, 18.0)
	return remap(loud, 0.4, 1.0, 18.0, 45.0)


func _on_my_voice(data: PackedByteArray, loud: float) -> void:
	_phrase.append(data)
	_phrase_sum += loud
	_voice_n += 1
	if hear_myself:
		_voice_of(0).receive(_voice_n, data, 45.0, VoiceOut.FLAT)
	if names.size() < 2:
		return
	var me := multiplayer.get_unique_id()
	var n := _voice_n
	if not playing:                       # лобби и итоги: слышат все
		for id in names:
			if id != me:
				_voice.rpc_id(id, n, data, 0)
		return
	var from: Node3D = players.get(me)
	if not from or from.escaped or from.is_mute():
		return
	for id in players:
		if id != me:
			var via := voice_route(from, players[id], loud)
			if via >= 0:
				_voice.rpc_id(id, n, data, via)


## Как голос дойдёт до друга: -1 никак, 0 напрямую, 1-4 через столб, 9 в наушники диктора.
func voice_route(from: Node3D, to: Node3D, loud: float) -> int:
	if from.radio > 0:
		var best := -1
		var near := SPEAKER_RADIUS
		for i in _speakers_of(from.radio):
			var d: float = to.global_position.distance_to(world.Camp.SPEAKERS[i])
			if d < near:
				near = d
				best = i + 1
		if best > 0:
			return best
		return 0 if to.global_position.distance_to(from.global_position) < 5.0 else -1
	var radius := voice_radius(loud)
	if to.global_position.distance_to(from.global_position) <= radius:
		return 0
	if to.radio > 0:
		for i in _speakers_of(to.radio):
			if from.global_position.distance_to(world.Camp.SPEAKERS[i]) <= radius + 8.0:
				return VIA_HEADPHONES
	return -1


## Исправные громкоговорители выбранного канала. 5 это все сразу.
func _speakers_of(channel: int) -> Array:
	var list := range(4) if channel == 5 else [channel - 1]
	return list.filter(func(i): return i >= 0 and not is_broken(i))


@rpc("any_peer", "unreliable")
func _voice(n: int, data: PackedByteArray, via: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not names.has(id) or not Codec.is_valid(data):
		return
	var out := _voice_of(id)
	if not playing:
		out.receive(n, data, 45.0, VoiceOut.FLAT)
	elif via == VIA_HEADPHONES:
		out.receive(n, data, 45.0, VoiceOut.HEADPHONES)
	elif via >= 1 and via <= 4:
		out.speaker_at = world.Camp.SPEAKERS[via - 1] + Vector3.UP * 5.2
		out.receive(n, data, SPEAKER_RADIUS, VoiceOut.SPEAKER)
	else:
		out.receive(n, data, voice_radius(Codec.loudness_of(data)), VoiceOut.WORLD)


func _voice_of(id: int) -> Node:
	if not voices.has(id):
		voices[id] = VoiceOut.new()
		add_child(voices[id])
	return voices[id]


func _drop_voice(id: int) -> void:
	if voices.has(id):
		voices[id].queue_free()
		voices.erase(id)


func is_speaking(id: int) -> bool:
	if id == multiplayer.get_unique_id():
		return mic.is_open
	return voices.has(id) and voices[id].is_speaking()


func _process(delta: float) -> void:
	if _join_wait > 0.0:
		_join_wait -= delta
		if _join_wait <= 0.0:
			leave("Друг не отвечает. Проверь код и попробуй ещё раз")
	for id in players:
		if voices.has(id):
			voices[id].move_to(players[id].global_position + Vector3.UP * 1.5)
	if voices.has(MONSTER_VOICE) and monster:
		voices[MONSTER_VOICE].move_to(monster.global_position + Vector3.UP * 2.2)
	_update_hush(delta)
	if not mic.is_open and _phrase.size() > 0:
		_keep_phrase()
	_lend_voice_step(delta)


# --- Монстр говорит вашими голосами --------------------------------------
# Каждый хранит свои фразы у себя в памяти и отдаёт одну, когда хост попросит.
# На диск ничего не пишется, после выхода из игры всё забывается.

## Чистая недавняя фраза: не слишком длинная, громкая и ещё не звучавшая.
func good_phrase() -> Array:
	var best := []
	var top := -1.0
	for i in _phrases.size():
		var f: Array = _phrases[i]
		if f.size() > 100:
			continue
		var v: float = _phrase_loud[i] if i < _phrase_loud.size() else 0.3
		v = v * randf_range(0.7, 1.3) - (0.5 if _phrase_used.has(f.hash()) else 0.0)
		if v > top:
			top = v
			best = f
	if best.size():
		_phrase_used[best.hash()] = true
	return best


func _keep_phrase() -> void:
	if _phrase.size() >= 25:                  # короче полсекунды это не слова
		_phrases.append(_phrase.slice(0, 124))
		_phrase_loud.append(_phrase_sum / _phrase.size())
		if _phrase_loud.size() > PHRASES:
			_phrase_loud.pop_front()
		if _phrases.size() > PHRASES:
			_phrases.pop_front()
	_phrase = []
	_phrase_sum = 0.0


## Хост: пусть монстр скажет что-нибудь голосом этого игрока.
func mimic(id: int) -> void:
	lend(id, "monster", "any", 0)


## Хост просит игрока отдать фразу: монстру, столбу или шёпотом кому-то за спину.
func lend(id: int, kind: String, which: String, to: int) -> void:
	_lend_voice.rpc_id(id, kind, which, to)


@rpc("authority", "call_local", "reliable")
func _lend_voice(kind: String, which: String, to: int) -> void:
	if not playing or _lend.size():
		return
	if which == "name" and mic.name_clip.size():
		_lend.assign(mic.name_clip)
	elif _phrases.size():
		_lend.assign(_phrases[0] if which == "first" else _phrases.pick_random())
	_lend_kind = kind
	_lend_to = to
	_lend_time = 0.0
	_lend_wave = 0.0


func _lend_voice_step(delta: float) -> void:
	if _lend.is_empty():
		return
	if not playing:
		_lend.clear()
		return
	_lend_time -= delta
	_lend_wave -= delta
	while _lend_time <= 0.0 and _lend.size():
		_lend_time += Codec.FRAME_TIME
		var data: PackedByteArray = _lend.pop_front()
		var wave := _lend_wave <= 0.0
		if wave:
			_lend_wave = 0.35
		match _lend_kind:
			"monster":
				_monster_voice.rpc(data)
				if wave:
					_monster_talk.rpc(maxf(22.0, voice_radius(Codec.loudness_of(data))))
			"speaker":
				_ghost_voice.rpc(data, _lend_to, wave)
			"whisper":
				if players.has(_lend_to):
					_whisper.rpc_id(_lend_to, data)


## Чужой или твой собственный голос из громкоговорителя.
@rpc("any_peer", "call_local", "reliable")
func _ghost_voice(data: PackedByteArray, speaker: int, wave: bool) -> void:
	if not playing or not Codec.is_valid(data) or speaker < 0 or speaker > 3:
		return
	var at: Vector3 = world.Camp.SPEAKERS[speaker] + Vector3.UP * 5.2
	var out := _voice_of(GHOST_VOICE)
	out.keep_all = true
	out.speaker_at = at
	out.move_to(at)
	out.receive(-1, data, 90.0, VoiceOut.SPEAKER)
	if wave:
		world.add_wave(at, 42.0, Kind.SPEAKER)


## Шёпот за спиной слышит только тот, кому он предназначен. Волны нет.
@rpc("any_peer", "call_local", "reliable")
func _whisper(data: PackedByteArray) -> void:
	var me = local_player()
	if not playing or not me or not Codec.is_valid(data):
		return
	var out := _voice_of(GHOST_VOICE)
	out.keep_all = true
	out.speaker_at = me.global_position + me.global_transform.basis.z * 1.1 + Vector3.UP * 1.6
	out.move_to(out.speaker_at)
	out.receive(-1, data, 7.0, VoiceOut.PLACE)


## Шаг, которого никто не делал. Монстр его не слышит, пульт показывает.
@rpc("authority", "call_local", "reliable")
func false_step(pos: Vector3) -> void:
	if playing:
		world.add_wave(pos + Vector3.UP * 0.1, 8.0, Kind.STEP)
		ui.radio.add_sound(pos, 8.0)


@rpc("authority", "call_local", "reliable")
func count_children() -> void:
	if playing:
		world.announce([["count", "Десять. Одиннадцать. Двенадцать. Тринадцать..."]], ui.subtitle)


@rpc("authority", "call_local", "reliable")
func _show_extra(pos: Vector3, look_at_pos: Vector3, color: int) -> void:
	if playing:
		world.show_extra(pos, look_at_pos, Player.COLORS[color % Player.COLORS.size()])


@rpc("any_peer", "call_local", "reliable")
func _monster_voice(data: PackedByteArray) -> void:
	if not playing or not monster or not Codec.is_valid(data):
		return
	var out := _voice_of(MONSTER_VOICE)
	out.keep_all = true
	out.deep = true
	out.receive(-1, data, maxf(30.0, voice_radius(Codec.loudness_of(data))), VoiceOut.WORLD)


## Волна от его слов белая, как от друга. На пульте тоже не отличить.
@rpc("any_peer", "call_local", "reliable")
func _monster_talk(radius: float) -> void:
	if playing and monster:
		world.add_wave(monster.global_position + Vector3.UP * 1.5, radius, Kind.VOICE)
		ui.radio.add_sound(monster.global_position, radius)


# --- Подключение ---------------------------------------------------------

func play_solo() -> void:
	leave()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	names = {1: my_name}
	start_match()


## lan: без Steam, для компьютеров в одной сети.
func host_game(lan := false) -> void:
	leave("Создаю комнату...")
	if not lan:
		steam.open_room(MAX_PLAYERS)
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS - 1) != OK:
		ui.show_menu("Не удалось создать игру: порт %d занят" % PORT)
		return
	_on_room_open(peer, "")


func _on_room_open(peer: MultiplayerPeer, code: String) -> void:
	multiplayer.multiplayer_peer = peer
	room_code = code
	names = {1: _public_name()}
	progress = campaign.saved.duplicate()
	ui.show_lobby()


## text: код комнаты Steam (6 цифр) или адрес вроде 192.168.0.5
func join_game(text: String) -> void:
	text = text.replace(" ", "")
	if text.contains("."):
		var peer := ENetMultiplayerPeer.new()
		if peer.create_client(text, port) != OK:
			ui.show_menu("Неправильный адрес")
			return
		leave("Подключаюсь к %s..." % text)
		_on_room_found(peer)
	elif text.length() == 6 and text.is_valid_int():
		leave("Ищу комнату...")
		steam.enter_room(text)
	else:
		ui.show_menu("Введи код друга, в нём 6 цифр")


func _on_room_found(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	_join_wait = JOIN_TIMEOUT


## Ник берём из Steam. Без Steam хост просто нумерует игроков.
func _public_name() -> String:
	var nick: String = steam.persona()
	return nick if nick != "" else my_name


## Пакеты движения и голоса идут без гарантий, чтобы не копить задержку.
## Опоздавшие узнаём по номеру и выбрасываем.
func next_seq() -> int:
	_seq += 1
	return _seq


func _is_fresh(kind: String, id: int, n: int) -> bool:
	var key := kind + str(id)
	if n <= _last_seq.get(key, 0):
		return false
	_last_seq[key] = n
	return true


func leave(message := "") -> void:
	steam.close()
	room_code = ""
	_join_wait = 0.0
	_last_seq.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	names = {}
	for id in voices.keys():
		_drop_voice(id)
	_clear_match()
	ui.show_menu(message)


func _on_connected() -> void:
	_register.rpc_id(1, _public_name())


func _on_peer_left(id: int) -> void:
	_drop_voice(id)
	names.erase(id)
	if players.has(id):
		players[id].queue_free()
		players.erase(id)
	if playing and story.active:
		things.peer_left(id)
		gear.peer_left(id)
	if not playing:
		ui.refresh_lobby()
	elif multiplayer.is_server():
		_check_end()


@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not multiplayer.is_server() or playing:
		return
	var nick := player_name.strip_edges().left(16)
	if nick == "" or nick == "Игрок":
		nick = "Игрок %d" % (names.size() + 1)
	names[multiplayer.get_remote_sender_id()] = nick
	_lobby.rpc(names, campaign.saved)


@rpc("authority", "call_local", "reliable")
func _lobby(new_names: Dictionary, new_progress: Array) -> void:
	_join_wait = 0.0
	progress = new_progress.duplicate()
	names = new_names
	_clear_match()
	ui.show_lobby()


func back_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		start_match()
		return
	multiplayer.multiplayer_peer.refuse_new_connections = false
	steam.set_open(true)
	_lobby.rpc(names, campaign.saved)


# --- Начало и конец матча ------------------------------------------------

func start_match() -> void:
	if not multiplayer.is_server():
		return
	multiplayer.multiplayer_peer.refuse_new_connections = true
	steam.set_open(false)
	_start.rpc(randi(), names, campaign.saved, mode)


@rpc("authority", "call_local", "reliable")
func _start(world_seed: int, all_names: Dictionary, new_progress: Array, new_mode := "camp") -> void:
	_clear_match()
	mode = new_mode
	progress = new_progress.duplicate()
	finale = mode == "camp" and Campaign.is_finale(progress)
	last_loss = -1
	_called_id = 0
	names = all_names
	world = StationWorld.new() if mode == "story" else World.new()
	world.name = "World"
	if mode == "story":
		world.main = self
	add_child(world)
	world.build(world_seed, progress)
	Graphics.apply(self)
	called = false
	board_read = false
	found.clear()
	answered = false
	round = 0
	last_clue = ""
	_lend.clear()
	broken_until = [0.0, 0.0, 0.0, 0.0]
	signal_speaker = -1
	rule = force_rule if force_rule != "" and not finale else world.rule
	_next_call = (DAY + DUSK * 0.6 if rule == "night" else 0.0) + FIRST_CALL
	gate_open = finale
	if finale:
		world.open_gate()
	world.fog_scale = 1.4 if rule == "fog" else 1.0
	clock = DAY + DUSK * 0.6 if rule == "night" else 0.0
	extra_pending = false
	_item_timer = 0.0
	var ids := names.keys()
	ids.sort()
	for i in ids.size():
		var p := Player.new()
		p.main = self
		p.id = ids[i]
		p.index = i
		p.player_name = names[ids[i]]
		world.add_child(p)
		p.global_position = world.spawn + place_in_row(i)
		players[ids[i]] = p
	monster = Monster.new()
	monster.main = self
	world.add_child(monster)
	monster.global_position = world.monster_spawn
	quiet = QuietOne.new()
	quiet.main = self
	world.add_child(quiet)
	director = Director.new(self) if multiplayer.is_server() else null
	playing = true
	ui.show_game()
	if mode == "story":
		rule = ""
		story.begin()


## Кто где стоит в строю: по четыре в ряд, сколько бы ни пришло.
static func place_in_row(i: int) -> Vector3:
	return Vector3((i % 4 - 1.5) * 1.3, 0.1, -(i / 4) * 1.4)


func _clear_match() -> void:
	playing = false
	if story:
		story.stop()
		things.clear()
		gear.clear()
		fear.clear()
		other.clear()
		work.clear()
		score.clear()
	players.clear()
	monster = null
	quiet = null
	_hush = 0.0
	volume = volume
	if world:
		remove_child(world)
		world.queue_free()
		world = null


func _check_end() -> void:
	if not playing:
		return
	var escaped := 0
	for p in players.values():
		if p.escaped:
			escaped += 1
		elif not p.is_lost():
			return
	var loss := -1
	if finale and answered:
		campaign.restart(true)
	elif not finale and escaped == 0 and round > 0:
		loss = world.rounds[round - 1].child
		campaign.lose(loss)
	_end.rpc(escaped, players.size(), loss, campaign.saved)


@rpc("authority", "call_local", "reliable")
func _end(escaped: int, total: int, loss: int, new_progress: Array) -> void:
	playing = false
	last_loss = loss
	progress = new_progress.duplicate()
	ui.show_end(escaped, total)


## Насколько всё плохо, 0..3: растёт и за ночь, и от ночи к ночи.
## Решает, что уже умеет приходить: с 1 он зовёт голосами, с 2 выходит Тихий.
## Слух и погони от номера ночи не зависят, иначе поздние ночи не пройти.
func level() -> int:
	if story.active:
		return story.level()
	return mini(round + Campaign.stage(progress), 3)


## Перекличка окончена совсем: он уходит, бояться больше некого.
func is_over() -> bool:
	return finale and answered


# --- Ход игры ------------------------------------------------------------

func local_player() -> Node:
	return players.get(multiplayer.get_unique_id())


## 0 = день, 1 = глубокая ночь
func night_factor() -> float:
	if story.active:
		return story.dark
	var t := fmod(clock, CYCLE)
	if t < DAY:
		return 0.0
	if t < DAY + DUSK:
		return (t - DAY) / DUSK
	if t < DAY + DUSK + NIGHT:
		return 1.0
	return 1.0 - (t - DAY - DUSK - NIGHT) / DAWN


func _physics_process(delta: float) -> void:
	if not playing:
		return
	clock += delta
	world.set_night(night_factor())
	if story.active:
		world.dread = monster.global_position if monster.visible else Vector3(0, -999, 0)
		if multiplayer.is_server():
			story.tick(delta)
		return
	if not multiplayer.is_server():
		return
	_tick += delta
	if _tick >= 1.0:
		_tick = 0.0
		_sync_clock.rpc(clock)
	if clock >= _next_call and not answered:
		_next_call = floorf(clock / CYCLE) * CYCLE + DAY + DUSK * 0.5
		if _next_call <= clock:
			_next_call += CYCLE
		_roll_call.rpc()
	director.tick(delta)
	if signal_speaker >= 0 and clock >= signal_at:
		_signal_go.rpc(signal_speaker)
	_item_timer -= delta
	if _item_timer <= 0.0:
		_item_timer = 6.0
		if not answered:
			for i in world.item_pos.size():
				if not found.has(i):
					_noise.rpc(world.item_pos[i], 9.0, Kind.ITEM)
		if gate_open:
			_noise.rpc(World.GATE + Vector3.UP, 70.0, Kind.GATE)
	if gate_open:
		for id in players:
			var p: Node3D = players[id]
			if p.is_active() and p.global_position.z < World.GATE.z - 1.5:
				_set_escaped.rpc(id)
				_check_end()
				if not playing:
					return


@rpc("authority", "unreliable")
func _sync_clock(t: float) -> void:
	clock = t


@rpc("any_peer", "unreliable")
func sync_player(n: int, pos: Vector3, yaw: float, pitch: float, crouching: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	var p = players.get(id)
	if p and _is_fresh("p", id, n):
		p.set_remote_state(pos, yaw, pitch, crouching)


@rpc("authority", "unreliable")
func sync_monster(n: int, pos: Vector3, yaw: float, pose: int, pace: float) -> void:
	if monster and _is_fresh("m", 1, n):
		monster.set_remote_state(pos, yaw, pose, pace)


## Любой звук в игре: рисует волну у всех, а на сервере его слышит монстр.
func make_noise(pos: Vector3, radius: float, kind: int) -> void:
	_noise.rpc(pos, radius, kind)


@rpc("any_peer", "call_local", "reliable")
func _noise(pos: Vector3, radius: float, kind: int) -> void:
	if not playing:
		return
	world.add_wave(pos, radius, kind)
	if kind == Kind.STEP or kind == Kind.VOICE or kind == Kind.MONSTER:
		ui.radio.add_sound(pos, radius)
	if multiplayer.is_server() and (kind == Kind.STEP or kind == Kind.VOICE or kind == Kind.IMPACT):
		monster.hear(pos, radius * (world.quieted() if story.active else 1.0))
		if kind == Kind.VOICE:
			quiet.heard(_sender(), pos, radius)
			_check_called(_sender())
			var who = players.get(_sender())
			if extra_pending and who and who.is_active() and who.radio < 0:
				extra_pending = false
				var side: Vector3 = (-who.global_transform.basis.z * 3.2).rotated(Vector3.UP, [-0.75, 0.75].pick_random())
				_show_extra.rpc(who.global_position + side, who.global_position, randi() % maxi(1, players.size()))


# --- Тихий ---------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func quiet_comes(id: int, pos: Vector3) -> void:
	if not playing or not quiet:
		return
	quiet.appear(id, pos)
	if id == multiplayer.get_unique_id():
		ui.flash("Стало слишком тихо", 4.0)


@rpc("authority", "unreliable")
func sync_quiet(pos: Vector3) -> void:
	if quiet:
		quiet.set_remote(pos)


## Хост: Тихий дошёл и забрал голос.
func take_voice(id: int) -> void:
	_take_voice.rpc(id, clock + QuietOne.MUTE)


@rpc("authority", "call_local", "reliable")
func _take_voice(id: int, until: float) -> void:
	if not players.has(id):
		return
	players[id].mute_until = until
	if id == multiplayer.get_unique_id():
		ui.flash("Он забрал твой голос. Никто тебя не услышит", 7.0)


## Чем он ближе, тем тише для жертвы становится весь мир.
func _update_hush(delta: float) -> void:
	var want := 0.0
	if playing and quiet and quiet.target != 0 and quiet.target == multiplayer.get_unique_id():
		var me = local_player()
		if me:
			want = 1.0 - clampf(quiet.global_position.distance_to(me.global_position) / QuietOne.START, 0.0, 1.0)
	if absf(want - _hush) > 0.001:
		_hush = move_toward(_hush, want, delta * 0.5)
		_set_bus("Game", volume * (1.0 - 0.92 * _hush))


func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


# --- Перекличка: имя, доска, три следа, ответ из рубки -------------------

func missing() -> Dictionary:
	return World.RollCall.CHILDREN[world.night.child]


## Что делать сейчас, одной строкой.
func objective() -> String:
	if story.active:
		return story.goal()
	if is_over():
		return "Перекличка окончена. Идите домой, на север"
	if answered:
		return "Ворота открыты! Бегите на север"
	if finale and not called:
		return "Ворота открыты. Можно уйти сразу. Или дослушать"
	if not called:
		return "Идите к лагерю" if round == 0 else "За %s ответили. Слушайте, кого назовут дальше" % World.RollCall.CHILDREN[world.rounds[round - 1].child].name
	var who: String = "Тринадцатый: %s. Ворота открыты, уйти можно всегда" % missing().name if finale else "%d из %d: %s" % [round + 1, world.rounds.size(), missing().name]
	if found.size() >= World.RollCall.TRACES:
		return "%s\nОтветьте из радиорубки: «Здесь»" % who
	if not board_read and found.is_empty():
		return "%s\nПрочитайте список отряда на площади" % who
	var text := "%s. Следы: %d из %d" % [who, found.size(), World.RollCall.TRACES]
	return text + ("" if last_clue == "" else "\n" + last_clue)


@rpc("authority", "call_local", "reliable")
func _roll_call() -> void:
	if not playing:
		return
	called = true
	if finale:
		world.announce([["count", "Десять. Одиннадцать. Двенадцать..."], ["last", "Двенадцать на месте. Нет тринадцатого"], ["name_12", "%s..." % missing().name], ["end", "Не вижу. Кто видел?"]], ui.subtitle)
		return
	world.announce([["start", "Внимание. Вечерняя перекличка"], ["name_%02d" % world.night.child, "%s..." % missing().name], ["end", "Не вижу. Кто видел?"]], ui.subtitle)


## Игрок рядом с местом и может что-то делать? Проверяет сервер.
func _can_use(pos: Vector3, reach: float) -> bool:
	var p = players.get(_sender())
	return multiplayer.is_server() and playing and p and p.is_active() and p.global_position.distance_to(pos * Vector3(1, 0, 1)) < reach + 1.0


@rpc("any_peer", "call_local", "reliable")
func request_board() -> void:
	if called and not board_read and _can_use(world.board, REACH):
		_board_read.rpc()


@rpc("authority", "call_local", "reliable")
func _board_read() -> void:
	board_read = true
	last_clue = "%s, %s. %s" % [missing().name, missing().age, world.night.home]
	ui.flash("Список отряда: " + last_clue, 7.0)


@rpc("any_peer", "call_local", "reliable")
func request_take(i: int) -> void:
	if i < 0 or i >= world.item_pos.size() or found.has(i) or world.night.things[i].step == 0:
		return
	if called and _can_use(world.item_pos[i], REACH):
		_trace_found.rpc(i)


@rpc("authority", "call_local", "reliable")
func _trace_found(i: int) -> void:
	if not world or found.has(i):
		return
	found.append(i)
	world.remove_item(i)
	last_clue = _best_clue()
	ui.flash(world.night.things[i].text, 10.0)


## Подсказка к самому раннему следу, который ещё не нашли.
func _best_clue() -> String:
	var have := found.map(func(k): return world.night.things[k].step)
	for step in [1, 2, 3]:
		if have.has(step):
			continue
		if step == 1:
			return "Начните с места, где он жил: %s" % world.night.home
		for thing in world.night.things:
			if thing.step == step - 1:
				return thing.text if have.has(step - 1) else "Подсказка в другом следе"
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_answer() -> void:
	if not answered and found.size() >= World.RollCall.TRACES and _can_use(world.console, ANSWER_REACH) and not players[_sender()].is_mute():
		monster.hear(world.console, 1000.0)     # на весь лес: он идёт к рубке
		if round < world.rounds.size() - 1:
			_next_call = clock + NEXT_NAME
		campaign.add(world.night.child)
		_answered.rpc()
		if is_over():
			_let_go()


## За одного ответили: либо следующее имя, либо ворота.
@rpc("authority", "call_local", "reliable")
func _answered() -> void:
	var clip := "name_%02d" % world.night.child
	var who: String = missing().name
	for p in players.values():
		if not p.is_lost():
			p.strikes = maxi(0, p.strikes - 1)
	if round < world.rounds.size() - 1:
		round += 1
		called = false
		board_read = false
		found.clear()
		last_clue = ""
		world.set_round(round)
		world.announce([[clip, "%s..." % who], ["next", "Есть. Следующий"]], ui.subtitle)
		ui.flash("Он слышал ответ. Уходите из рубки! Попытка вернулась", 7.0)
		return
	answered = true
	if finale:
		clock = DAY + DUSK + NIGHT          # светает
		world.announce([[clip, "%s..." % who], ["over", "Есть. Все на месте. Отбой"]], ui.subtitle)
		ui.flash("Он услышал своё имя", 9.0)
		return
	gate_open = true
	world.open_gate()
	world.announce([[clip, "%s..." % who], ["answer", "Есть. Отряд, спать"]], ui.subtitle)
	ui.flash("Все найдены. Бегите к северным воротам!", 8.0)


# --- Последняя ночь: он называет вас, и отзываться нельзя -----------------

## Хост: громкоговоритель зовёт игрока его же голосом.
func call_player(id: int, speaker: int) -> void:
	_called_id = id
	_called_at = clock
	_player_called.rpc(id, speaker)
	lend(id, "speaker", "name", speaker)


@rpc("authority", "call_local", "reliable")
func _player_called(id: int, speaker: int) -> void:
	if not playing:
		return
	world.speak_at(speaker, "you")
	var who: String = names.get(id, "?")
	ui.subtitle("%s... Отзовись" % who, 5.0)
	ui.flash("Он назвал тебя. Молчи!" if id == multiplayer.get_unique_id() else "Он назвал: %s. Отзываться нельзя" % who, 6.0)


func must_be_silent(id: int) -> bool:
	return id == _called_id and clock < _called_at + CALL_GRACE + CALL_LISTEN


## Назвали, а он заговорил: монстр точно знает, где он.
func _check_called(id: int) -> void:
	if not must_be_silent(id) or clock < _called_at + CALL_GRACE or not players.has(id):
		return
	_called_id = 0
	monster.hear(players[id].global_position, 1000.0)
	_player_replied.rpc(id)


@rpc("authority", "call_local", "reliable")
func _player_replied(id: int) -> void:
	if playing:
		ui.flash("Ты отозвался. Он идёт" if id == multiplayer.get_unique_id() else "%s отозвался. Он идёт" % names.get(id, "?"), 6.0)


## Хост: он отпускает всех, даже тех, кто уже уснул.
func _let_go() -> void:
	for id in players:
		if players[id].carried or players[id].grabbed:
			_set_carried.rpc(id, false)
		elif players[id].downed:
			_set_downed.rpc(id, false, -1)
	monster.leave_forever()


## Он дошёл до озера и ушёл под воду.
@rpc("authority", "call_local", "reliable")
func monster_gone() -> void:
	if playing and monster:
		monster.sink()


# --- Радиорубка ----------------------------------------------------------

func is_broken(i: int) -> bool:
	return clock < broken_until[i]


func signal_left() -> float:
	return signal_at - clock if signal_speaker >= 0 else 0.0


func ready_to_answer() -> bool:
	return called and not answered and found.size() >= World.RollCall.TRACES


## Кто сейчас за пультом, или null.
func operator() -> Node:
	for p in players.values():
		if p.radio >= 0:
			return p
	return null


## channel: -1 встал, 0 сидит молча, 1-4 громкоговоритель, 5 все сразу.
@rpc("any_peer", "call_local", "reliable")
func set_radio(channel: int) -> void:
	var p = players.get(_sender())
	if not p or not playing or channel < -1 or channel > 5:
		return
	var now = operator()
	if channel >= 0 and now and now != p:
		return
	p.radio = channel
	if p.is_local():
		ui.show_radio(channel >= 0)


## Голос диктора звучит у столбов: там же его слышит и монстр.
func speaker_noise(channel: int, loud: float) -> void:
	for i in _speakers_of(channel):
		make_noise(world.Camp.SPEAKERS[i] + Vector3.UP * 5.2, maxf(28.0, voice_radius(loud) * 1.3), Kind.VOICE)


@rpc("any_peer", "call_local", "reliable")
func request_signal(i: int) -> void:
	var p = players.get(_sender())
	if multiplayer.is_server() and playing and p and p.radio >= 0 and i >= 0 and i < 4 and not is_broken(i) and signal_speaker < 0:
		_signal_set.rpc(i, clock + SIGNAL_DELAY)


@rpc("authority", "call_local", "reliable")
func _signal_set(i: int, at: float) -> void:
	signal_speaker = i
	signal_at = at


@rpc("authority", "call_local", "reliable")
func _signal_go(i: int) -> void:
	signal_speaker = -1
	if not playing or is_broken(i):
		return
	world.speak_at(i, "start")
	if multiplayer.is_server():
		monster.hear(world.Camp.SPEAKERS[i], SPEAKER_RADIUS)


## Монстр дошёл до столба, а там никого: срывает громкоговоритель.
func check_speaker(goal: Vector3) -> void:
	for i in world.Camp.SPEAKERS.size():
		var at: Vector3 = world.Camp.SPEAKERS[i]
		if Vector2(goal.x - at.x, goal.z - at.z).length() < 2.0 and not is_broken(i):
			_break_speaker.rpc(i, clock + BROKEN_TIME)


@rpc("authority", "call_local", "reliable")
func _break_speaker(i: int, until: float) -> void:
	broken_until[i] = until
	if playing:
		world.add_wave(world.Camp.SPEAKERS[i] + Vector3.UP * 5.0, 20.0, Kind.MONSTER)
		if local_player() and local_player().radio >= 0:
			ui.flash("Он сорвал громкоговоритель %d" % (i + 1))


@rpc("any_peer", "call_local", "reliable")
func request_revive(id: int) -> void:
	var p = players.get(_sender())
	var target = players.get(id)
	if not multiplayer.is_server() or not p or not target:
		return
	if p.is_active() and target.downed and not target.is_lost() and p.global_position.distance_to(target.global_position) < REACH + 1.0:
		_set_downed.rpc(id, false, -1)


## Монстр схватил: игрок не может вырваться и смотрит ему в лицо.
func grab_player(id: int) -> void:
	_set_grabbed.rpc(id)


@rpc("authority", "call_local", "reliable")
func _set_grabbed(id: int) -> void:
	if players.has(id):
		players[id].set_grabbed()


## Взвалил на плечо и понёс. false: бросил по дороге.
func carry_player(id: int, value: bool) -> void:
	_set_carried.rpc(id, value)


@rpc("authority", "call_local", "reliable")
func _set_carried(id: int, value: bool) -> void:
	if players.has(id):
		players[id].set_carried(value)
		ui.flash("%s %s" % [names.get(id, "?"), "у него! Он несёт в спальню. Крикните рядом, чтобы бросил" if value else "вырвался!"], 6.0)


## Уложил в кровать. bed: номер кровати, -1 там, где стоял.
func catch_player(id: int, bed := -1) -> void:
	_set_downed.rpc(id, true, bed)
	_check_end()


## Один играешь: будить некому, поэтому на одну попытку больше.
func max_strikes() -> int:
	if story.active:
		return 999                        # в сюжете поймали: полежал и встал
	return MAX_STRIKES + (1 if names.size() == 1 else 0)


func free_bed() -> int:
	var busy := players.values().filter(func(p): return p.downed).map(func(p): return p.bed)
	var free := range(world.beds.size()).filter(func(i): return not busy.has(i))
	return free.pick_random() if free.size() else 0


## Может ли встать сам: только когда больше некому прийти.
func can_wake_alone(p: Node) -> bool:
	if story.active and p.downed and p.down_time > Other.ALONE_AFTER:      # друзья не дошли: вернётся сам
		return true
	return p.downed and not p.is_lost() and not players.values().any(func(o): return o.is_active() or o.carried)


@rpc("any_peer", "call_local", "reliable")
func request_wake() -> void:
	var p = players.get(_sender())
	if multiplayer.is_server() and playing and p and can_wake_alone(p):
		_set_downed.rpc(_sender(), false, -1)


@rpc("authority", "call_local", "reliable")
func _set_downed(id: int, value: bool, bed: int) -> void:
	if not players.has(id):
		return
	var from: Vector3 = players[id].global_position
	players[id].set_downed(value, bed)
	if story.active and id == multiplayer.get_unique_id():
		if value:
			other.enter(from)
		else:
			other.leave()
	var who: String = names.get(id, "?")
	if not value:
		ui.flash("%s снова на ногах" % who)
	elif players[id].is_lost():
		ui.flash("%s уснул. Его уже не разбудить" % who, 7.0)
	else:
		ui.flash("%s в кровати, в спальне. Разбудите (E)" % who, 7.0)


@rpc("authority", "call_local", "reliable")
func _set_escaped(id: int) -> void:
	if players.has(id):
		players[id].set_escaped()
		ui.flash("%s сбежал из леса!" % names.get(id, "?"))
