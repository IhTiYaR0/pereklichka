extends Node
## Микрофон: шумодав, подавление эха, порог, настройка под голос и нарезка на пакеты.
## loudness 0..1 одинаков для всех микрофонов: 0.4 это твоя обычная речь,
## меньше шёпот, 1.0 крик.

const Codec = preload("res://scripts/voice_codec.gd")

signal voice(data: PackedByteArray, loudness: float)
signal calibrated(ok: bool, message: String)

enum Mode { BY_VOICE, BY_BUTTON }
enum Calib { OFF, SILENCE, SPEECH }

const FRAME_TIME := Codec.FRAME_TIME
const NORMAL := 0.4
const SHOUT_DB := 14.0          # крик громче обычной речи на столько дБ
const WHISPER_DB := 8.0         # настолько тише обычной речи: шёпот, монстру его не слышно
const GAP := 6.0                # обычная речь всегда громче порога хотя бы на столько
const LEARN := 150              # первые 3 с речи к голосу привыкаем быстро, потом медленно
const HYSTERESIS := 4.0         # закрываемся чуть ниже порога, чтобы голос не рвался
const OPEN_FRAMES := 3          # щелчок короче 60 мс не считается голосом
const PREROLL := 6              # столько дошлём из начала слова, до открытия
const HOLD := 0.35              # держим открытым между словами
const PEAK := 0.85              # выше не пускаем: крик не хрипит
const TARGET_DB := -21.0        # к такой громкости приводим речь для друзей
const SILENCE_TIME := 2.5
const SPEECH_TIME := 4.0

var threshold_db := -38.0
var normal_db := -26.0
var mode := Mode.BY_VOICE
var muted := false
var denoise := true:            # убирать вентилятор и гул
	set(v):
		denoise = v
		_configure()
var echo_cancel := true:        # не ловить друзей и игру из колонок
	set(v):
		echo_cancel = v
		_configure()
var tuned := false:             # настроен вручную; иначе подстраивается сам
	set(v):
		if tuned and not v:
			_heard = 0                # подстраиваемся заново
		tuned = v
var level_db := -100.0          # что слышно прямо сейчас, для шкалы
var loudness := 0.0
var is_open := false
var calib := Calib.OFF

var _cleaner: RefCounted         # шумодав и эхо из плагина TwoVoip
var _master: AudioEffectCapture  # что сейчас играет в колонках
var _need := 882                 # отсчётов на один кусочек
var _encoder: RefCounted
var _gain := 1.0
var _noise := -60.0
var _steady := 0                 # сколько подряд слышен ровный голос
var _above := 0
var _slow := -100.0              # громкость без скачков от «п» и «т»
var _heard := -1                 # сколько кусочков речи уже учли
var _hold := 0.0
var _target := 0.0
var _preroll: Array[PackedVector2Array] = []
var _calib_time := 0.0
var _silence: Array[float] = []
var _speech: Array[float] = []
var _said: Array[PackedVector2Array] = []   # что сказали при настройке
var name_clip: Array[PackedByteArray] = []  # первая фраза оттуда, только в памяти


func _ready() -> void:
	_encoder = Codec.make_encoder()
	_master = AudioEffectCapture.new()
	_master.buffer_length = 0.5
	AudioServer.add_bus_effect(0, _master)
	_make_cleaner()
	AudioServer.set_input_device_active(true)


func _make_cleaner() -> void:
	var rate := int(AudioServer.get_input_mix_rate())
	_need = int(rate * FRAME_TIME)
	_cleaner = null
	if not Codec.available():
		push_error("Голосовой чат не загрузился: папка addons/twovoip скопирована не целиком")
		return
	for kind in ["TwoVoipWebRTCConditioner", "TwoVoipConditioner"]:
		var c: RefCounted = ClassDB.instantiate(kind)
		if c.initialize(int(FRAME_TIME * 1000.0), rate, Codec.RATE, 1) == OK:
			_cleaner = c
			_need = c.get_input_chunk_size()
			break
	_configure()


func _configure() -> void:
	if _cleaner and _cleaner.has_method("set_denoising_level"):
		_cleaner.set_denoising_level(3 if denoise else 0)
		_cleaner.set_echo_cancel_enabled(echo_cancel)
		_cleaner.set_agc_enabled(false)       # громкость нужна игре честной


func set_device(device: String) -> void:
	AudioServer.set_input_device_active(false)
	AudioServer.input_device = device
	AudioServer.set_input_device_active(true)
	_heard = mini(_heard, 0)          # у другого микрофона своя громкость
	_make_cleaner()


func _process(delta: float) -> void:
	if _cleaner:
		while AudioServer.get_input_frames_available() >= _need:
			var raw := AudioServer.get_input_frames(_need)
			if raw.size() != _need:
				break
			var clean: PackedVector2Array = _cleaner.condition(raw, _from_speakers())
			if clean.size() == Codec.FRAME:
				process_frame(clean)
	var want := _target
	if Input.is_action_pressed("shout") and calib == Calib.OFF:
		want = maxf(want, 0.6)            # клавиша V вместо голоса
	# Быстро вверх, плавно вниз
	loudness = want if want > loudness else move_toward(loudness, want, delta * 3.0)


## Кусочек того, что играет в колонках, чтобы вычесть его из микрофона.
func _from_speakers() -> PackedVector2Array:
	var need := roundi(_need * AudioServer.get_mix_rate() / AudioServer.get_input_mix_rate())
	var ready := _master.get_frames_available()
	if ready > need * 5:
		_master.get_buffer(ready - need * 2)      # отстали, догоняем
	var out := _master.get_buffer(need) if _master.can_get_buffer(need) else PackedVector2Array()
	if out.is_empty():
		out.resize(_need)
	elif out.size() != _need:                     # частоты колонок и микрофона разные
		var same := PackedVector2Array()
		same.resize(_need)
		for i in _need:
			var at := float(i) * out.size() / _need
			same[i] = out[int(at)].lerp(out[mini(int(at) + 1, out.size() - 1)], at - int(at))
		out = same
	return out


## Один чистый кусочек звука в 20 мс: решаем, голос это или шум.
func process_frame(samples: PackedVector2Array) -> void:
	level_db = _measure(samples)
	if calib != Calib.OFF:
		_target = 0.0
		is_open = false
		if calib == Calib.SPEECH:
			_said.append(samples)
		_calibrate()
		return
	_settle()
	if not tuned:
		_tune_itself()
	elif level_db >= threshold_db and is_open:
		_learn()
	var was_open := is_open
	_update_gate()
	_slow = level_db if is_open and not was_open else lerpf(_slow, level_db, 0.25)
	_target = 0.0
	if is_open:                       # шёпот слышат друзья рядом, но не монстр
		_target = 0.02 if _slow < normal_db - WHISPER_DB else loudness_from_db(_slow)
	if is_open:
		if not was_open:
			if _encoder:
				_encoder.reset()
			_gain = 0.0
			# Дошлём начало слова, которое было до открытия
			for i in _preroll.size():
				_send(_preroll[i], Codec.START if i == 0 else 0)
			_preroll.clear()
		_send(samples, 0)
	else:
		if was_open:
			_send(samples, Codec.END)     # плавно гасим, без щелчка
		_preroll.append(samples)
		if _preroll.size() > PREROLL:
			_preroll.pop_front()


## Обычная речь не бывает тише порога. Если записано так, любой звук выше порога считался бы криком.
func _settle() -> void:
	if _heard < 0:
		_heard = 0 if normal_db == -26.0 else LEARN
	if normal_db < threshold_db + GAP:
		normal_db = threshold_db + GAP
		_heard = 0


## Привыкаем к голосу. Сначала быстро, потом медленно и по громкой четверти речи:
## иначе после минуты шёпота он сам стал бы «обычной речью».
func _learn() -> void:
	_heard += 1
	if _heard < LEARN:
		normal_db += (level_db - normal_db) * (0.012 if level_db < normal_db else 0.02)
	else:
		normal_db += 0.006 if level_db > normal_db else -0.0015


## Пока игрок не нажал «Настроить», порог и обычная громкость находятся сами.
## Голосом считаем только звук дольше 0,2 с: стук и шорох не сбивают.
func _tune_itself() -> void:
	if level_db <= -95.0:
		return
	_steady = mini(_steady + 1, 25) if level_db > _noise + 18.0 else maxi(_steady - 2, 0)
	if _steady >= 10:
		if level_db > _noise + 18.0:              # паузы между словами не речь
			_learn()
	elif _steady == 0:
		_noise = lerpf(_noise, level_db, 0.05 if level_db < _noise else 0.004)
	normal_db = clampf(normal_db, -48.0, -12.0)
	threshold_db = clampf(maxf(_noise + 14.0, normal_db - 16.0), -58.0, -32.0)


func _update_gate() -> void:
	if muted:
		is_open = false
		_above = 0
		return
	if mode == Mode.BY_BUTTON:
		is_open = Input.is_action_pressed("talk")
		return
	if level_db >= threshold_db:
		_above += 1
		if _above >= OPEN_FRAMES:
			is_open = true
	else:
		_above = 0
	if level_db >= threshold_db - HYSTERESIS:
		_hold = HOLD
	else:
		_hold -= FRAME_TIME
		if _hold <= 0.0:
			is_open = false


## Выравниваем громкость и не даём крику хрипеть: усиление меняется плавно.
func _send(samples: PackedVector2Array, flags: int) -> void:
	var want := db_to_linear(clampf(TARGET_DB - normal_db, -12.0, 24.0))
	var top := 0.0001
	for i in range(0, samples.size(), 2):
		top = maxf(top, absf(samples[i].x))
	want = minf(want, PEAK / top)
	var from := minf(_gain, PEAK / top)
	_gain = 0.0 if flags & Codec.END else want
	var step := (_gain - from) / samples.size()
	var out := PackedVector2Array()
	out.resize(samples.size())
	for i in samples.size():
		out[i] = samples[i] * (from + step * i)
	var loud := loudness_from_db(_slow)
	var data := Codec.encode(_encoder, out, loud, flags)
	if data.size():
		voice.emit(data, loud)


static func _measure(samples: PackedVector2Array) -> float:
	var sum := 0.0
	var n := 0
	for i in range(0, samples.size(), 3):
		sum += samples[i].x * samples[i].x
		n += 1
	return linear_to_db(maxf(sqrt(sum / n), 0.00001))


func loudness_from_db(db: float) -> float:
	if db < normal_db:
		var from := minf(threshold_db, normal_db - 6.0)
		return clampf(remap(db, from, normal_db, 0.05, NORMAL), 0.05, NORMAL)
	return clampf(remap(db, normal_db, normal_db + SHOUT_DB, NORMAL, 1.0), NORMAL, 1.0)


func loudness_name() -> String:
	if loudness < 0.03:
		return "Шёпот" if is_open else "Тишина"
	if loudness < 0.25:
		return "Шёпот"
	return "Речь" if loudness < 0.7 else "Крик"


# --- Настройка: сначала тишина, потом обычная речь -----------------------

func start_calibration() -> void:
	_silence.clear()
	_speech.clear()
	_said.clear()
	_calib_time = 0.0
	_preroll.clear()
	calib = Calib.SILENCE


func cancel_calibration() -> void:
	calib = Calib.OFF


func calibration_left() -> float:
	return (SILENCE_TIME if calib == Calib.SILENCE else SPEECH_TIME) - _calib_time


func _calibrate() -> void:
	_calib_time += FRAME_TIME
	if _calib_time > 0.4:                 # пропускаем щелчок мыши
		(_silence if calib == Calib.SILENCE else _speech).append(level_db)
	if calibration_left() > 0.0:
		return
	_calib_time = 0.0
	if calib == Calib.SILENCE:
		calib = Calib.SPEECH
		return
	calib = Calib.OFF
	_finish_calibration()


func _finish_calibration() -> void:
	var noise := _percentile(_silence, 0.9)
	var words: Array[float] = _speech.filter(func(db): return db > noise + 6.0)
	if _speech.max() <= -95.0:
		calibrated.emit(false, "Микрофон молчит. Выбери другой или разреши доступ в Windows")
		return
	if words.size() < 24:
		calibrated.emit(false, "Голос почти не слышен за шумом. Говори ближе к микрофону")
		return
	normal_db = clampf(_percentile(words, 0.6), -55.0, -12.0)
	# Порог выше шума, но ниже обычной речи, чтобы проходил и шёпот
	threshold_db = clampf(minf(maxf(noise + 10.0, normal_db - 16.0), normal_db - GAP), -62.0, -18.0)
	tuned = true
	_heard = LEARN
	_cut_name(noise + 6.0)
	if normal_db - noise < 14.0:
		calibrated.emit(true, "Готово, но вокруг шумно: шёпот может не пройти")
	else:
		calibrated.emit(true, "Готово! Порог подобран")


## Первая фраза после «скажи своё имя»: от начала голоса до паузы, не длиннее двух секунд.
func _cut_name(level: float) -> void:
	name_clip.clear()
	var from := -1
	var quiet := 0
	var part: Array[PackedVector2Array] = []
	for i in _said.size():
		var loud := _measure(_said[i]) > level
		if from < 0 and loud:
			from = i
			for k in range(maxi(0, i - 3), i):
				part.append(_said[k])
		if from >= 0:
			part.append(_said[i])
			quiet = 0 if loud else quiet + 1
			if part.size() >= 100 or quiet >= 16 and part.size() > 28:
				break
	_said.clear()
	var gain := db_to_linear(clampf(TARGET_DB - normal_db, -12.0, 24.0))
	var encoder := Codec.make_encoder()
	for frame in part:
		var out := frame.duplicate()
		for k in out.size():
			out[k] = (out[k] * gain).clampf(-PEAK, PEAK)
		name_clip.append(Codec.encode(encoder, out, NORMAL))


static func _percentile(values: Array[float], k: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[int((sorted.size() - 1) * k)]
