extends Node
## Онлайн через Steam: хост открывает комнату и получает код из 6 цифр,
## друг вводит код. Дальше игра работает так же, как по обычной сети.

signal opened(peer: MultiplayerPeer, code: String)
signal found(peer: MultiplayerPeer)
signal failed(text: String)

const APP_ID := 480            # тестовая игра Valve, пока нет своей страницы в Steam
const VERSION := "1"           # менять, когда новая версия не дружит со старой
const KEY_CODE := "fog_forest_code"
const KEY_VERSION := "fog_forest_version"
const LOBBY_INVISIBLE := 3     # не видна в списках, но находится по коду
const DISTANCE_WORLD := 3
const EQUAL := 0
const TIMEOUT := 20.0

enum Step { IDLE, OPENING, SEARCHING, ENTERING }

var step := Step.IDLE
var lobby := 0
var _steam: Object
var _code := ""
var _left := 0.0


func open_room(max_players: int) -> void:
	close()
	if not _connect_steam():
		return
	_begin(Step.OPENING)
	_steam.createLobby(LOBBY_INVISIBLE, max_players)


func enter_room(code: String) -> void:
	close()
	if not _connect_steam():
		return
	_begin(Step.SEARCHING)
	_steam.addRequestLobbyListStringFilter(KEY_CODE, code, EQUAL)
	_steam.addRequestLobbyListDistanceFilter(DISTANCE_WORLD)
	_steam.requestLobbyList()


func close() -> void:
	if lobby and _steam:
		_steam.leaveLobby(lobby)
	lobby = 0
	step = Step.IDLE


## Во время матча по коду зайти нельзя.
func set_open(value: bool) -> void:
	if lobby and _steam:
		_steam.setLobbyJoinable(lobby, value)


func persona() -> String:
	return str(_steam.getPersonaName()).left(16) if _steam else ""


func _connect_steam() -> bool:
	if not Engine.has_singleton("Steam"):
		failed.emit("Нет плагина Steam: папка игры скопирована не целиком")
		return false
	var s := Engine.get_singleton("Steam")
	if not _steam:
		if not s.isSteamRunning():
			failed.emit("Запусти Steam, войди в него и попробуй ещё раз")
			return false
		var result: Dictionary = s.steamInitEx(APP_ID, false)
		if int(result.get("status", 1)) != 0:
			failed.emit("Steam не отвечает: %s" % result.get("verbal", "?"))
			return false
		_steam = s
		s.lobby_created.connect(_on_created)
		s.lobby_match_list.connect(_on_list)
		s.lobby_joined.connect(_on_joined)
		s.initRelayNetworkAccess()
	if not _steam.loggedOn():
		failed.emit("Steam не в сети. Проверь интернет")
		return false
	return true


func _begin(new_step: Step) -> void:
	step = new_step
	_left = TIMEOUT


func _fail(text: String) -> void:
	close()
	failed.emit(text)


func _process(delta: float) -> void:
	if _steam:
		_steam.run_callbacks()
	if step != Step.IDLE:
		_left -= delta
		if _left <= 0.0:
			_fail("Steam долго не отвечает. Попробуй ещё раз")


func _make_peer() -> MultiplayerPeer:
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	peer.set("no_nagle", true)        # не копить мелкие пакеты
	peer.set("server_relay", true)    # друзья слышат и видят друг друга через хоста
	return peer


func _on_created(result: int, id: int) -> void:
	if step != Step.OPENING:
		if result == 1:
			_steam.leaveLobby(id)     # пока открывали, игрок передумал
		return
	if result != 1:
		_fail("Steam не открыл комнату. Попробуй ещё раз")
		return
	lobby = id
	_code = "%06d" % randi_range(100000, 999999)
	_steam.setLobbyData(id, KEY_CODE, _code)
	_steam.setLobbyData(id, KEY_VERSION, VERSION)
	_steam.setLobbyJoinable(id, true)
	var peer := _make_peer()
	if peer.create_host(0) != OK:
		_fail("Не получилось открыть комнату. Попробуй ещё раз")
		return
	step = Step.IDLE
	opened.emit(peer, _code)


func _on_list(lobbies: Array) -> void:
	if step != Step.SEARCHING:
		return
	if lobbies.is_empty():
		_fail("Комната не нашлась. Проверь код. Если игра уже идёт, дождись конца")
		return
	if _steam.getLobbyData(lobbies[0], KEY_VERSION) != VERSION:
		_fail("У вас разные версии игры. Возьми у друга свежую папку")
		return
	_begin(Step.ENTERING)
	_steam.joinLobby(lobbies[0])


func _on_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if step != Step.ENTERING:
		return                        # хосту этот сигнал тоже приходит
	if response != 1:
		_fail("В комнату не пускают. Возможно, она уже полная")
		return
	lobby = id
	var peer := _make_peer()
	if peer.create_client(_steam.getLobbyOwner(id), 0) != OK:
		_fail("Не получилось соединиться с другом")
		return
	step = Step.IDLE
	found.emit(peer)


func _exit_tree() -> void:
	close()
	if _steam:
		_steam.steamShutdown()
