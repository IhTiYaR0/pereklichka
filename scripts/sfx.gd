extends RefCounted
## Звуки игры. Собраны скриптом blender/make_sounds.py, лежат в assets/sound.
## Чтобы заменить своим, положить WAV с тем же именем.

const DIR := "res://assets/sound/"
static var _cache := {}


static func get_sound(name: String, loop := false) -> AudioStreamWAV:
	if not _cache.has(name):
		var wav: AudioStreamWAV = null
		if FileAccess.file_exists(DIR + name + ".wav"):
			wav = AudioStreamWAV.load_from_file(DIR + name + ".wav")
		if not wav:
			push_error("Нет звука %s: папка игры скопирована не целиком" % name)
			wav = AudioStreamWAV.new()
		if loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
		_cache[name] = wav
	return _cache[name]


## Один из нескольких похожих, чтобы шаги не стучали одинаково.
static func pick(name: String, count: int) -> AudioStreamWAV:
	return get_sound("%s_%d" % [name, randi() % count])
