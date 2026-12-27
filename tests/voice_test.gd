extends SceneTree
## Проверка порога, настройки и сжатия голоса на искусственном звуке.
## godot --headless --path . -s tests/voice_test.gd

const Codec = preload("res://scripts/voice_codec.gd")
var main: Node
var mic: Node
var fails := 0
var sent := 0
var result := ""
var ok_result := false


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


## "Речь": несколько гармоник с заданной громкостью, плюс немного шума.
func sound(db: float, n := 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in Codec.FRAME:
		var t := float(n * Codec.FRAME + i) / Codec.RATE
		var v := sin(TAU * 160 * t) + 0.6 * sin(TAU * 480 * t) + 0.4 * sin(TAU * 1250 * t) + randf_range(-0.2, 0.2)
		out.append(Vector2(v, v))
	var k: float = db_to_linear(db - mic._measure(out))
	for i in out.size():
		out[i] *= k
	return out


func feed(db: float, frames: int) -> int:
	var before := sent
	for n in frames:
		mic.process_frame(sound(db, n))
	return sent - before


## Настоящий приём: пакеты идут через «сеть» с задержками и потерями.
func network(title: String, jitter: float, loss: float, max_lost: float, max_dry: float) -> void:
	var out = main.VoiceOut.new()
	main.add_child(out)
	await process_frame
	var phrase := Codec.test_phrase(150)
	var line := []                         # [когда придёт, номер]
	for i in phrase.size():
		if i < 3 or randf() >= loss:
			line.append([i * Codec.FRAME_TIME + randf() * jitter, i])
	line.sort_custom(func(a, b): return a[0] < b[0])
	var t0 := Time.get_ticks_usec()
	var play: Object = null
	var dry := 0
	while line.size():
		var t := (Time.get_ticks_usec() - t0) / 1e6
		while line.size() and line[0][0] <= t:
			var i: int = line.pop_front()[1]
			out.receive(i, phrase[i], 45.0, out.FLAT)
		if out._play:
			play = out._play
			dry = play.get_underflow_frames()
		await process_frame
	var gaps := float(dry) / AudioServer.get_mix_rate() / (phrase.size() * Codec.FRAME_TIME)
	print("%s: восстановлено %d из %d, растянуто %d, тишины %.1f%%, запас %.0f мс, ошибок %d" % [title, out.lost, phrase.size(), out.stretched, gaps * 100.0, out._lag * 1000.0, play.get_decode_errors() if play else -1])
	check("%s: голос не рвётся" % title, play != null and gaps <= max_lost and out.lost <= phrase.size() * (loss + max_dry) and play.get_decode_errors() == 0)
	out.queue_free()


func calibrate(noise: float, speech: float) -> void:
	result = ""
	mic.start_calibration()
	while mic.calib == mic.Calib.SILENCE:
		feed(noise + randf_range(-2, 2), 1)
	while mic.calib == mic.Calib.SPEECH:
		feed(speech + randf_range(-3, 3) if randf() < 0.6 else noise, 1)


func _run() -> void:
	seed(1)
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	root.add_child(main)
	mic = main.mic
	mic.set_process(false)
	mic.voice.connect(func(_d, _l): sent += 1)
	mic.calibrated.connect(func(ok, text): ok_result = ok; result = text)

	mic.tuned = true
	check("плагин голоса загрузился, шумодав и эхо есть", Codec.available() and mic._cleaner and mic._cleaner.is_class("TwoVoipWebRTCConditioner"))
	var bytes := 0
	var phrase := Codec.test_phrase(100)
	for d in phrase:
		bytes += d.size()
	print("поток: %.0f кбит/с" % (bytes * 8 / (100 * Codec.FRAME_TIME) / 1000.0))
	check("пакеты маленькие", bytes / 100 < 200 and phrase.all(func(d): return Codec.is_valid(d)))
	await network("ровная сеть", 0.004, 0.0, 0.01, 0.02)
	await network("плохая сеть: задержка скачет до 60 мс, теряется 5%", 0.06, 0.05, 0.06, 0.08)

	check("шум ниже порога не передаётся", feed(-55.0, 50) == 0)
	check("одиночный щелчок игнорируется", feed(-20.0, 1) + feed(-70.0, 20) == 0)
	var n := feed(-26.0, 10)
	check("речь передаётся вместе с началом слова", n == 14)
	check("пауза между словами не рвёт речь", feed(-60.0, 5) == 5)
	feed(-60.0, 20)
	check("после речи микрофон закрывается", not mic.is_open and feed(-60.0, 10) == 0)

	calibrate(-58.0, -30.0)
	print("тихо:  %s порог %.0f, речь %.0f" % [result, mic.threshold_db, mic.normal_db])
	check("порог между шумом и речью", ok_result and mic.threshold_db > -56.0 and mic.threshold_db < -36.0)
	check("запомнил сказанное имя, до двух секунд", mic.name_clip.size() > 5 and mic.name_clip.size() <= 103)
	check("шум после настройки отсечён", feed(-56.0, 50) == 0)
	var whisper: float = mic.loudness_from_db(-44.0)
	var talk: float = mic.loudness_from_db(-30.0)
	var shout: float = mic.loudness_from_db(-15.0)
	print("шёпот %.0f м, речь %.0f м, крик %.0f м" % [main.voice_radius(whisper), main.voice_radius(talk), main.voice_radius(shout)])
	check("шёпот тише речи, речь тише крика", whisper < talk * 0.75 and talk < shout * 0.6)

	calibrate(-73.0, -45.0)
	print("слабый микрофон: %s порог %.0f, речь %.0f" % [result, mic.threshold_db, mic.normal_db])
	check("слабый микрофон даёт ту же громкость", absf(mic.loudness_from_db(-45.0) - talk) < 0.08)

	calibrate(-40.0, -30.0)
	print("шумно: %s порог %.0f, речь %.0f" % [result, mic.threshold_db, mic.normal_db])
	check("в шумной комнате настройка работает", ok_result and mic.threshold_db > -38.0 and mic.threshold_db < mic.normal_db)

	var old: float = mic.threshold_db
	calibrate(-50.0, -50.0)
	check("без голоса честно говорит об ошибке", not ok_result and mic.threshold_db == old)
	# Без кнопки «Настроить» всё находится само, даже со слабым микрофоном
	mic.tuned = false
	mic.normal_db = -26.0
	mic.threshold_db = -40.0
	feed(-72.0, 250)
	for k in 8:
		feed(-46.0, 60)
		feed(-72.0, 30)
	print("сам подстроился: порог %.0f, речь %.0f" % [mic.threshold_db, mic.normal_db])
	check("слабый микрофон слышно и без настройки", feed(-46.0, 20) > 15 and absf(mic.normal_db + 46.0) < 7.0)
	feed(-72.0, 40)
	check("а шум всё равно отсекается", feed(-68.0, 60) == 0)
	mic.tuned = true
	mic.muted = true
	check("выключенный микрофон молчит", feed(-20.0, 20) <= 1)
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
