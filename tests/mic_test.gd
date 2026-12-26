extends SceneTree
## Проверяет, что с микрофона вообще идут данные. Звук не записывается.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	root.unfocusable = true
	root.add_child(main)
	await process_frame
	main.mic.set_process(false)     # иначе mic.gd сам заберёт звук из буфера
	var total := 0
	var peak := 0.0
	for i in 30:
		await create_timer(0.1).timeout
		var n: int = AudioServer.get_input_frames_available()
		total += n
		for f in AudioServer.get_input_frames(n):
			peak = maxf(peak, absf(f.x))
	print("устройства: %s, кадров: %d, пик: %.5f" % [AudioServer.get_input_device_list().size(), total, peak])
	print("OK    микрофон отдаёт данные" if total > 0 and peak > 0.0 else "FAIL  звука нет")
	quit(0 if total > 0 and peak > 0.0 else 1)
