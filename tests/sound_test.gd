extends SceneTree
## Эхо зависит от места, звук за стеной глуше. godot --headless --audio-driver Dummy --path . -s tests/sound_test.gd

var main: Node
var fails := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	fails += 0 if ok else 1


func _run() -> void:
	await process_frame
	main.mic.muted = true
	main.names = {1: "Я"}
	main._start(4242, main.names, [], "story")
	main.story.go(main.story.Step.CANTEEN)
	await create_timer(0.6).timeout
	var p = main.players[1]
	p.set_physics_process(false)
	var wet := {}
	for place in {"цех": Vector3(5, 0.1, -32), "двор": Vector3(0, 0.1, 10), "спальня": Vector3(-40.4, 0.1, 9), "коридор": Vector3(-37, 0.1, 2)}:
		p.global_position = {"цех": Vector3(5, 0.1, -32), "двор": Vector3(0, 0.1, 10), "спальня": Vector3(-40.4, 0.1, 9), "коридор": Vector3(-37, 0.1, 2)}[place]
		await create_timer(2.2).timeout
		wet[place] = main.acoustics._verb.wet
	print("      эхо ", wet)
	check("в цехе гудит, во дворе нет", wet["цех"] > 0.28 and wet["двор"] < 0.08 and wet["коридор"] > wet["спальня"])
	p.global_position = Vector3(-37, 0.1, 2)
	await create_timer(0.3).timeout
	var near: AudioStreamPlayer3D = main.world.sound_at("phone", Vector3(-37, 1.2, 8), -8.0, 40.0)
	var far: AudioStreamPlayer3D = main.world.sound_at("phone", Vector3(-24, 1.2, 2), -8.0, 40.0)
	check("в том же коридоре чисто", near.attenuation_filter_cutoff_hz > 6000.0 and near.volume_db > -9.0)
	check("за стенами глуше и тише: %d Гц, %.0f дБ" % [far.attenuation_filter_cutoff_hz, far.volume_db], far.attenuation_filter_cutoff_hz < 3000.0 and far.volume_db < -12.0)
	check("всё через свою шину", near.bus == "World" and AudioServer.get_bus_send(AudioServer.get_bus_index("World")) == &"Game")
	print("ИТОГ: ошибок ", fails)
	quit(fails)
