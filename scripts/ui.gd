extends CanvasLayer
## Меню, лобби и экран игры. Всё собрано кодом, оформление сделаем позже.

const MicMeter = preload("res://scripts/mic_meter.gd")
const RadioPanel = preload("res://scripts/radio_panel.gd")

var main: Node
var _menu_progress: Label
var _squad: Control
var _squad_from: Control
var _squad_list: Label
var _restart_button: Button
var _settings: Control
var _settings_from: Control
var _calib_button: Button
var _calib_label: Label
var _hear_button: CheckButton
var _ips := ""
var _lobby_time := 0.0
var _menu: Control
var _lobby: Control
var _pause: Control
var _end: Control
var _hud: Control
var _back: ColorRect
var _status: Label
var _ip_edit: LineEdit
var _lobby_list: Label
var _code_label: Label
var _copy_button: Button
var _start_button: Button
var _end_label: Label
var _end_button: Button
var _top: Label
var _hint: Label
var _flash: Label
var _goal: Label
var radio: Control
var _sub: Label
var _sub_time := 0.0
var _stamina: ProgressBar
var _meter: Control
var _revive: ProgressBar
var _mic_label: Label
var _flash_time := 0.0


func _ready() -> void:
	_back = ColorRect.new()
	_back.color = Color(0.05, 0.07, 0.08)
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	_build_hud()
	_build_menu()
	_build_lobby()
	_build_pause()
	_build_end()
	_build_settings()
	_build_squad()
	show_menu()


# --- Сборка --------------------------------------------------------------

func _panel(title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 400
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	_label(box, title, 30)
	return box


func _root_of(box: Control) -> Control:
	return box.get_parent().get_parent().get_parent()


func _label(parent: Node, text: String, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _bar(parent: Node, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1.0
	b.step = 0.001
	b.show_percentage = false
	b.custom_minimum_size = Vector2(220, 10)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	b.add_theme_stylebox_override("fill", fill)
	parent.add_child(b)
	return b


func _build_menu() -> void:
	var box := _panel("ПЕРЕКЛИЧКА")
	_menu = _root_of(box)
	_menu_progress = _label(box, "", 15)
	_button(box, "Играть одному", func(): _remember_address(); main.play_solo())
	_button(box, "Создать игру для друзей", func(): _remember_address(); main.host_game())
	var row := HBoxContainer.new()
	box.add_child(row)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Код друга, 6 цифр"
	_ip_edit.text = main.last_ip
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_ip_edit)
	_ip_edit.text_submitted.connect(func(_t): _on_join())
	_button(row, "Войти", _on_join)
	_button(box, "Без Steam, в одной сети", func(): _remember_address(); main.host_game(true))
	_button(box, "Отряд", func(): _open_squad(_menu))
	_button(box, "Звук и голос", func(): _remember_address(); _open_settings(_menu))
	_status = _label(box, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(box, "Выход", func(): get_tree().quit())


func _remember_address() -> void:
	if _ip_edit.text.contains("."):      # код каждый раз новый, запоминаем только адрес
		main.last_ip = _ip_edit.text.strip_edges()
	main.save_settings()


func _on_join() -> void:
	_remember_address()
	main.join_game(_ip_edit.text.strip_edges())


func _build_lobby() -> void:
	var box := _panel("Лобби")
	_lobby = _root_of(box)
	_code_label = _label(box, "", 34)
	_copy_button = _button(box, "Скопировать код", func(): DisplayServer.clipboard_set(main.room_code))
	_lobby_list = _label(box, "", 18)
	_button(box, "Отряд", func(): _open_squad(_lobby))
	_button(box, "Звук и голос", func(): _open_settings(_lobby))
	_start_button = _button(box, "Начать", func(): main.start_match())
	_button(box, "Выйти", func(): main.leave())


func _build_pause() -> void:
	var box := _panel("Пауза")
	_pause = _root_of(box)
	_label(box, "Игра в это время продолжается", 14)
	_button(box, "Звук и голос", func(): _open_settings(_pause))
	_button(box, "Продолжить", func(): _set_pause(false))
	_button(box, "Выйти в меню", func(): main.leave())


func _build_end() -> void:
	var box := _panel("Конец")
	_end = _root_of(box)
	_end_label = _label(box, "", 20)
	_end_button = _button(box, "Ещё раз", func(): main.back_to_lobby())
	_button(box, "Выйти в меню", func(): main.leave())


func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(top)
	_top = _label(top, "", 15)
	_goal = _label(top, "", 19)
	_goal.modulate = Color(1.0, 0.93, 0.75)
	_flash = _label(top, "", 22)
	for l in [_goal, _flash]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bottom := CenterContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 18)   # ниже карты в рубке
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(bottom)
	_sub = _label(bottom, "", 24)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.offset_top = 160
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(mid)
	var mid_box := VBoxContainer.new()
	mid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(mid_box)
	_hint = _label(mid_box, "", 20)
	_revive = _bar(mid_box, Color(0.4, 0.9, 0.5))
	var desk := CenterContainer.new()
	desk.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk.offset_top = 70
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(desk)
	radio = RadioPanel.new()
	radio.main = main
	radio.visible = false
	desk.add_child(radio)
	var low := VBoxContainer.new()
	low.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(low)
	_mic_label = _label(low, "", 14)
	_mic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_meter = MicMeter.new()
	_meter.mic = main.mic
	low.add_child(_meter)
	var s := _label(low, "Силы", 14)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_stamina = _bar(low, Color(0.9, 0.8, 0.4))


# --- Переключение экранов ------------------------------------------------

func _only(screen: Control) -> void:
	_leave_settings()
	_squad.visible = false
	for s in [_menu, _lobby, _pause, _end, _hud]:
		s.visible = s == screen
	_back.visible = screen == _menu or screen == _lobby
	_set_controls(screen == _hud)


func show_menu(message := "") -> void:
	_status.text = message
	_menu_progress.text = _progress_text(main.campaign.saved)
	_only(_menu)


func show_lobby() -> void:
	_only(_lobby)
	_ips = "\n".join(_my_ips())
	refresh_lobby()


func refresh_lobby() -> void:
	var text := "%s\n\n" % _progress_text(main.progress)
	text += "Игроки (%d из %d):\n" % [main.names.size(), main.MAX_PLAYERS]
	for id in main.names:
		text += "%s%s\n" % [main.names[id], "   (говорит)" if main.is_speaking(id) else ""]
	var server := multiplayer.is_server()
	var code: String = main.room_code
	_code_label.text = "Код: %s %s" % [code.left(3), code.right(3)]
	_code_label.visible = code != ""
	_copy_button.visible = code != ""
	if server and code != "":
		text += "\nСкажи этот код друзьям"
	elif server:
		text += "\nДрузья вводят один из твоих IP:\n%s" % _ips
	else:
		text += "\nЖдём, пока хост начнёт"
	_lobby_list.text = text
	_start_button.visible = server


func _my_ips() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


func show_game() -> void:
	radio.clear()
	show_radio(false)
	_only(_hud)
	flash(main.World.RollCall.STORY[main.Campaign.stage(main.progress)], 10.0)


func show_end(escaped: int, total: int) -> void:
	_only(_end)
	var kids: Array = main.World.RollCall.CHILDREN
	var who: String = main.missing().name
	var done: int = main.round + (1 if main.answered else 0)
	if main.is_over():
		_end_label.text = "Все тринадцать на месте.\nГромкоговорители в «Пайнвуде» больше не включаются.\n\nКОНЕЦ"
	elif main.finale and escaped > 0:
		_end_label.text = "Вы ушли, не дослушав.\nСледующим вечером он назвал новые имена:\n%s" % ", ".join(main.names.values())
	elif main.finale:
		_end_label.text = "Отряд, спать.\nТринадцатого так никто и не назвал"
	elif escaped > 0:
		_end_label.text = "Ночь пройдена. Сбежали: %d из %d\n%s" % [escaped, total, _progress_text(main.progress)]
	else:
		_end_label.text = "Отряд, спать.\nНайдено: %d из %d. %s так и не ответил никто" % [done, main.world.rounds.size(), ("За " + who) if main.called else "Дальше"]
	if main.last_loss >= 0:
		_end_label.text += "\nНикто не ушёл, и он забрал обратно: %s" % kids[main.last_loss].name
	var law: String = main.World.RollCall.RULES.get(main.rule, "")
	if law != "" and not main.finale:
		_end_label.text += "\n\nЭтой ночью: %s" % law.to_lower()
	_end_button.visible = multiplayer.is_server()


func _set_pause(on: bool) -> void:
	_pause.visible = on
	_set_controls(not on)


func show_radio(on: bool) -> void:
	radio.visible = on


func flash(text: String, sec := 5.0) -> void:
	_flash.text = text
	_flash_time = sec


## Слова громкоговорителя внизу экрана.
func subtitle(text: String, sec: float) -> void:
	_sub.text = "Громкоговоритель: " + text
	_sub_time = sec


func _unhandled_input(event: InputEvent) -> void:
	if not main.playing:
		return
	if event.is_action_pressed("ui_cancel") and _squad.visible:
		_close_squad()
	elif event.is_action_pressed("ui_cancel") and _settings.visible:
		_close_settings()
	elif event.is_action_pressed("ui_cancel"):
		_set_pause(not _pause.visible)
	elif event.is_action_pressed("mic_mute"):
		main.mic.muted = not main.mic.muted


func _process(delta: float) -> void:
	if _settings.visible:
		_show_calibration()
	_lobby_time -= delta
	if _lobby.visible and _lobby_time <= 0.0:
		_lobby_time = 0.2
		refresh_lobby()
	if not main.playing:
		return
	var p: Node3D = main.local_player()
	if not p:
		return
	_flash_time -= delta
	_flash.modulate.a = clampf(_flash_time, 0.0, 1.0)
	var f: float = main.night_factor()
	var phase := "День, туман" if f == 0.0 else ("Ночь" if f == 1.0 else "Сумерки")
	# Компас: север там, где ворота
	var dirs := ["С", "СЗ", "З", "ЮЗ", "Ю", "ЮВ", "В", "СВ"]
	var facing: String = dirs[wrapi(roundi(p.rotation.y / (TAU / 8.0)), 0, 8)]
	_top.text = "%s   |   %s   |   Компас: %s" % [phase, main.world.Camp.place_at(p.global_position), facing]
	_goal.text = main.objective()
	_sub_time -= delta
	_sub.modulate.a = clampf(_sub_time * 2.0, 0.0, 1.0)
	if p.is_mute():
		_mic_label.text = "Голоса нет, ещё %d с" % ceili(p.mute_until - main.clock)
	else:
		_mic_label.text = "Микрофон выключен (M)" if main.mic.muted else "Голос: %s" % main.mic.loudness_name()
	_stamina.value = p.stamina
	_revive.visible = p.revive_progress > 0.0
	_revive.value = p.revive_progress
	if p.escaped:
		_hint.text = "Ты сбежал! Ждём остальных"
	elif p.downed:
		if p.is_lost():
			_hint.text = "Отряд, спать"
		elif main.can_wake_alone(p):
			_hint.text = p.hint
		else:
			_hint.text = "Ты в кровати, в спальне. Друг должен тебя разбудить.\nОсталось попыток: %d" % (main.max_strikes() - p.strikes)
	elif p.carried:
		_hint.text = "Он несёт тебя в спальню"
	else:
		_hint.text = p.hint


func _slider(box: Control, text: String, from: float, to: float, step: float, get_value: Callable, set_value: Callable) -> void:
	_label(box, text, 14)
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.value_changed.connect(set_value)
	# При показе берём настоящее значение: его могла поменять автонастройка
	var refresh := func(): s.set_value_no_signal(get_value.call())
	s.visibility_changed.connect(refresh)
	main.mic.calibrated.connect(func(_ok, _text): refresh.call())
	box.add_child(s)


# --- Отряд: кого уже нашли -----------------------------------------------

func _progress_text(list: Array) -> String:
	if main.Campaign.is_finale(list):
		return "Последняя ночь. Найдены все двенадцать"
	return "Ночь %d. Найдено детей: %d из %d" % [main.Campaign.stage(list) + 1, list.size(), main.Campaign.KIDS]


func _build_squad() -> void:
	var box := _panel("Отряд")
	_squad = _root_of(box)
	box.custom_minimum_size.x = 620
	_squad_list = _label(box, "", 15)
	_squad_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_squad_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_restart_button = _button(box, "", _on_restart)
	_button(box, "Назад", _close_squad)
	_squad.visible = false


func _open_squad(from: Control) -> void:
	_squad_from = from
	from.visible = false
	var list: Array = main.campaign.saved if from == _menu else main.progress
	var text := ""
	for i in main.Campaign.KIDS:
		var c: Dictionary = main.World.RollCall.CHILDREN[i]
		text += "%s, %s. «%s»\n" % [c.name, c.age, c.note] if list.has(i) else "%s. Не отзывается\n" % c.name
	if main.Campaign.is_finale(list):
		text += "Тринадцатый: ?"
	_squad_list.text = text
	_restart_button.text = "Начать заново"
	_restart_button.visible = from == _menu and list.size() > 0      # чужое прохождение не стереть
	_squad.visible = true


## Второе нажатие подтверждает, чтобы не стереть случайно.
func _on_restart() -> void:
	if _restart_button.text == "Начать заново":
		_restart_button.text = "Точно? Все найденные пропадут снова"
		return
	main.campaign.restart()
	_menu_progress.text = _progress_text(main.campaign.saved)
	_open_squad(_menu)


func _close_squad() -> void:
	_squad.visible = false
	_squad_from.visible = true


func _build_settings() -> void:
	var box := _panel("Звук и голос")
	_settings = _root_of(box)
	_label(box, "Микрофон", 14)
	var devices := OptionButton.new()
	for d in AudioServer.get_input_device_list():
		devices.add_item(d)
		if d == AudioServer.input_device:
			devices.select(devices.item_count - 1)
	devices.clip_text = true
	devices.item_selected.connect(func(i): main.mic.set_device(devices.get_item_text(i)))
	box.add_child(devices)
	var meter := MicMeter.new()
	meter.mic = main.mic
	box.add_child(meter)
	_label(box, "Красная черта: порог шума. Белая: твоя обычная речь", 13)
	_calib_button = _button(box, "Настроить под мой голос", _on_calibrate)
	_calib_label = _label(box, "", 16)
	_calib_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_calib_label.custom_minimum_size.y = 46
	_label(box, "Игра помнит твои фразы, пока открыта, и никуда их не записывает", 12)
	_slider(box, "Порог шума: тише него тебя не слышно", -70, -10, 1,
		func(): return main.mic.threshold_db, func(v): main.mic.threshold_db = v; main.mic.tuned = true)
	var mode := OptionButton.new()
	mode.add_item("Говорить: просто голосом")
	mode.add_item("Говорить: пока держу T")
	mode.select(main.mic.mode)
	mode.item_selected.connect(func(i): main.mic.mode = i)
	box.add_child(mode)
	for option in [["Убирать шум: вентилятор, гул, клавиатуру", "denoise"], ["Не ловить звук из моих колонок", "echo_cancel"]]:
		var check := CheckButton.new()
		check.text = option[0]
		check.button_pressed = main.mic.get(option[1])
		check.toggled.connect(func(on): main.mic.set(option[1], on))
		box.add_child(check)
	_hear_button = CheckButton.new()
	_hear_button.text = "Послушать себя (лучше в наушниках)"
	_hear_button.toggled.connect(func(on): main.hear_myself = on)
	box.add_child(_hear_button)
	_slider(box, "Громкость друзей", 0, 1, 0.01,
		func(): return main.voice_volume, func(v): main.voice_volume = v)
	_slider(box, "Громкость игры", 0, 1, 0.01,
		func(): return main.volume, func(v): main.volume = v)
	_button(box, "Готово", _close_settings)
	main.mic.calibrated.connect(func(_ok, text): _calib_label.text = text)


func _on_calibrate() -> void:
	_hear_button.button_pressed = false
	main.mic.start_calibration()


func _open_settings(from: Control) -> void:
	_settings_from = from
	from.visible = false
	_calib_label.text = ""
	_settings.visible = true


func _close_settings() -> void:
	_leave_settings()
	_settings_from.visible = true


func _leave_settings() -> void:
	if not _settings.visible:
		return
	_settings.visible = false
	_hear_button.button_pressed = false
	main.mic.cancel_calibration()
	main.save_settings()


func _show_calibration() -> void:
	var state: int = main.mic.calib
	_calib_button.disabled = state != main.mic.Calib.OFF
	if state == main.mic.Calib.SILENCE:
		_calib_label.text = "Помолчи, слушаю шум... %d" % ceili(main.mic.calibration_left())
	elif state == main.mic.Calib.SPEECH:
		_calib_label.text = "Теперь скажи своё имя и пару слов обычным голосом... %d" % ceili(main.mic.calibration_left())


func _set_controls(on: bool) -> void:
	main.controls_on = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on and main.grab_mouse else Input.MOUSE_MODE_VISIBLE
