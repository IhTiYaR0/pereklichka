extends Node
## Воспроизводит голос одного друга: в лесу из его головы, в лобби просто так.
## Сеть приносит пакеты рывками, поэтому держим маленький запас. Он сам растёт
## на плохой связи и уменьшается на хорошей. Потерянный кусочек восстанавливаем.

const Codec = preload("res://scripts/voice_codec.gd")
const MIN_LAG := 0.1           # запас, с
const MAX_LAG := 0.22
const LOW := 0.05              # осталось меньше: дальше ждать пропавшее нельзя
const EMPTY := 0.03            # почти пусто, а следующего ещё нет
const PAUSE := 0.3             # столько тишины в сети, и реплика закончена

enum { FLAT, WORLD, SPEAKER, HEADPHONES, PLACE }  # лобби, из головы друга, из столба, в наушниках, из точки

var speaker_at := Vector3.ZERO
var deep := false                         # голос монстра, чуть ниже
var keep_all := false                     # готовая фраза: пакеты идут подряд, без номеров
var packets := 0                          # сколько пакетов пришло
var lost := 0                             # сколько пришлось восстановить
var stretched := 0                        # сколько раз тянули звук, дожидаясь опоздавшего
var _flat: AudioStreamPlayer
var _spatial: AudioStreamPlayer3D
var _wait := {}                           # номер: пакет
var _next := -1                           # какой номер играть следующим
var _own := 0                             # свои номера для готовых фраз
var _play: Object                         # текущая реплика
var _last := PackedByteArray()
var _lag := MIN_LAG
var _first_at := 0.0                      # сколько ждёт первый пакет реплики
var _guessed := 0
var _mode := FLAT
var _since := 10.0
var _radius := 5.0


func _ready() -> void:
	_flat = AudioStreamPlayer.new()
	_spatial = AudioStreamPlayer3D.new()
	_spatial.set_meta("voice", true)              # за стеной голос глуше, см. acoustics.gd
	_spatial.add_to_group("heard")
	_spatial.attenuation_filter_cutoff_hz = 5000   # издалека чуть глуше
	_spatial.attenuation_filter_db = -14.0
	_spatial.max_db = 0.0
	for p in [_flat, _spatial]:
		if Codec.available():
			p.stream = ClassDB.instantiate("AudioStreamOpus")
		p.max_polyphony = 2       # хвост прошлой реплики доигрывает сам
		p.bus = "Voice"
		add_child(p)


func is_speaking() -> bool:
	return _since < 0.3


## n: номер пакета у говорящего. radius: докуда долетает этот голос, м.
func receive(n: int, data: PackedByteArray, radius: float, mode: int) -> void:
	packets += 1
	if mode != _mode:
		_finish()
		_mode = mode
		_radius = radius
		_flat.bus = "Radio" if mode == HEADPHONES else "Voice"
		_spatial.bus = "Radio" if mode == SPEAKER else ("Beast" if deep else "Voice")
	elif deep:
		_spatial.bus = "Beast"
	_radius = radius if radius > _radius else lerpf(_radius, radius, 0.05)
	_spatial.max_distance = _radius
	_spatial.unit_size = _radius * 0.3
	if keep_all:
		if _since > PAUSE:
			_own += 100
		n = _own
		_own += 1
	_since = 0.0
	if _next >= 0 and (n > _next + 50 or n < _next - 50):
		_finish()                 # это уже другая реплика
	if _next >= 0 and n < _next:
		return                    # опоздал, вместо него уже сыграли другое
	if _wait.is_empty() and not _play:
		_first_at = 0.0
	_wait[n] = data


func move_to(pos: Vector3) -> void:
	_spatial.global_position = speaker_at if _mode == SPEAKER or _mode == PLACE else pos


func _process(delta: float) -> void:
	_since += delta
	if not _play:
		if _wait.is_empty():
			return
		_first_at += delta
		if _wait.size() * Codec.FRAME_TIME < _lag and _first_at < _lag:
			return
		_begin()
	if _play:
		_pump()


func _begin() -> void:
	var numbers := _wait.keys()
	numbers.sort()
	_next = numbers[0]
	_guessed = 0
	var player: Node = _spatial if _mode in [WORLD, SPEAKER, PLACE] else _flat
	if not player.stream:
		_wait.clear()
		return
	player.play()
	_play = player.get_stream_playback()
	if not _play or _play.initialize(Codec.RATE, 1, Codec.FRAME, 2.0, 2.0) != OK:
		_play = null
		_wait.clear()


## Отдаём проигрывателю всё, что идёт подряд. Дырку закрываем, только когда ждать уже нельзя.
func _pump() -> void:
	while true:
		if _wait.has(_next):
			_last = _wait[_next]
			_wait.erase(_next)
			_play.push_opus_packet(_last, Codec.HEADER, 0)
			_next += 1
			_guessed = 0
			if Codec.flags_of(_last) & Codec.END:
				_finish()
				return
			continue
		var left := float(_play.queue_length_frames()) / Codec.RATE
		if _wait.is_empty():
			# Следующий ещё в пути. Чуть тянем звук и ждём его, а не выбрасываем слово
			if left < EMPTY and _last.size() and _guessed < 3 and _since < 0.12:
				_play.push_opus_packet(_last, Codec.HEADER, 2)
				_guessed += 1
				stretched += 1
				_lag = minf(MAX_LAG, _lag + 0.015)
			break
		if left > LOW:
			break
		# Следующий пропал, а те, что после него, уже здесь
		if _wait.has(_next + 1) and Codec.has_copy(_wait[_next + 1]):
			_play.push_opus_packet(_wait[_next + 1], Codec.HEADER, 1)
		elif _last.size() and _guessed < 4:
			_play.push_opus_packet(_last, Codec.HEADER, 2)      # Opus продолжит звук сам и плавно погасит
		else:                                 # пропало много: перескакиваем
			var numbers := _wait.keys()
			numbers.sort()
			_next = numbers[0]
			continue
		_guessed += 1
		lost += 1
		_next += 1
	_adapt()
	if _since > PAUSE:
		_finish()


## Запас вырос из-за рывков: когда связь выровнялась, незаметно догоняем.
func _adapt() -> void:
	_lag = maxf(MIN_LAG, _lag - 0.00003)
	var extra := float(_play.queue_length_frames()) / Codec.RATE - _lag
	if extra > 0.08 and not keep_all and _play.get_playout_recovery_remaining_frames() <= 0:
		_play.configure_playout_recovery(int(_lag * Codec.RATE), 1.12)
		_play.request_playout_recovery(int(extra * Codec.RATE))


func _finish() -> void:
	if _play:
		_play.finish_episode()
	_play = null
	_next = -1
	_wait.clear()
	_last = PackedByteArray()
