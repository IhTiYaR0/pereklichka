extends RefCounted
## Звуки игры, лежат в assets/sound. Настоящие записи собирает blender/pack_sounds.py (откуда они: «Звуки.md»), музыку и помехи make_sounds.py.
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


static var _last := {}


## Один из нескольких похожих. Дважды подряд один и тот же не звучит.
static func any(name: String, count: int) -> String:
	var i := randi() % count
	if count > 1 and i == _last.get(name, -1):
		i = (i + 1 + randi() % (count - 1)) % count
	_last[name] = i
	return "%s_%d" % [name, i]


static func pick(name: String, count: int) -> AudioStreamWAV:
	return get_sound(any(name, count))
