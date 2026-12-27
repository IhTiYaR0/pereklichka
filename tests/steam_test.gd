extends SceneTree
## Открывает настоящую комнату Steam и ищет её по коду. Нужен запущенный Steam.
## godot --headless --path . -s tests/steam_test.gd

var main: Node
var fails := 0
var listed := []
var error := ""


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func until(cond: Callable, limit: float) -> bool:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	return cond.call()


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.mode = "camp"
	root.add_child(main)
	main.steam.failed.connect(func(t): error = t)
	main.join_game("12")
	check("неправильный код не принимается", main.ui._status.text.contains("6 цифр"))
	main.host_game()
	check("комната открылась", await until(func(): return main.room_code != "" or error != "", 21.0) and error == "")
	print("ошибка: '%s'" % error)
	if main.room_code == "":
		quit(1)
		return
	check("код из 6 цифр", main.room_code.length() == 6 and main.room_code.is_valid_int())
	var peer: MultiplayerPeer = main.multiplayer.multiplayer_peer
	check("игра идёт через Steam", peer.get_class() == "SteamMultiplayerPeer" and main.multiplayer.is_server())
	check("друзья слышат друг друга через хоста", peer.is_server_relay_supported())
	check("имя взято из Steam", main.names[1] != "" and main.names[1] != "Игрок")
	var s := Engine.get_singleton("Steam")
	s.lobby_match_list.connect(func(l): listed.append(l))
	var tries := 0
	while tries < 5 and not (listed.size() > 0 and listed.back().has(main.steam.lobby)):
		tries += 1
		var before := listed.size()
		s.addRequestLobbyListStringFilter(main.steam.KEY_CODE, main.room_code, 0)
		s.addRequestLobbyListDistanceFilter(3)
		s.requestLobbyList()
		await until(func(): return listed.size() > before, 6.0)
	check("комната находится по коду", listed.size() > 0 and listed.back().has(main.steam.lobby))
	main.start_match()
	check("матч начинается", main.playing)
	main.leave()
	check("выход закрывает комнату", main.steam.lobby == 0 and not main.playing)
	error = ""
	main.join_game("000 001")
	check("чужой код даёт понятную ошибку", await until(func(): return error != "", 21.0) and error.contains("не нашлась"))
	print("ИТОГ: ошибок %d" % fails)
	quit(fails)
