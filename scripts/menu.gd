extends "res://scripts/ui.gd"
## Лицо игры: заставка, главное меню, настройки по вкладкам, комната, пауза, загрузка.
## Всё, что видно во время игры (подсказки, справочник, записки), живёт в ui.gd и здесь не меняется.

const Sfx = preload("res://scripts/sfx.gd")
const AMBER := Color(0.88, 0.58, 0.27)
const BONE := Color(0.86, 0.83, 0.76)
const ASH := Color(0.54, 0.54, 0.51)
const RED := Color(0.62, 0.11, 0.08)
const LEFT := 84.0
const KEYS := [["forward", "Вперёд"], ["back", "Назад"], ["left", "Влево"], ["right", "Вправо"], ["run", "Бежать"], ["crouch", "Красться"], ["jump", "Прыгнуть"],
	["use", "Взять, открыть, сделать"], ["throw", "Бросить"], ["give", "Передать другу"], ["torch", "Фонарь"], ["listen", "Слушать микрофоном"], ["plan", "План станции"],
	["journal", "Справочник"], ["talk", "Говорить (если голос по кнопке)"], ["mic_mute", "Выключить микрофон"]]
const TIPS := ["Ctrl: красться. Так тебя не слышно", "Shift + E распахивает дверь с грохотом", "J открывает справочник: там задание и записки", "Крупные вещи тяжело нести одному. Позови друга", "Говори тише. Здесь слышно далеко"]
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const CAPS := [30, 60, 90, 120, 144, 0]

var intro := true                # заставка при запуске. Тесты и повторный вход в меню обходятся без неё
var opt := {"vsync": true, "cap": 0, "scale": 1.0, "bright": 1.0, "fov": 78.0, "fps": false, "sens": 1.0, "flip": false, "master": 1.0, "music": 1.0, "size": 0, "keys": {}}
var _font: Font
var _wide: Font
var _view: ShaderMaterial
var _look := Vector2.ZERO
var _flash_left := 0.0
var _storm := 9.0
var _sheets := {}                # страницы главного меню
var _title: Control
var _sheet := "main"
var _cover: ColorRect            # заставка
var _cover_text: Control
var _press: Label
var _stage := 0                  # 0 нет заставки, 1 предупреждение, 2 «нажми клавишу»
var _load: ColorRect
var _tip: Label
var _veil: ColorRect             # затемнение за настройками и паузой
var _tabs := {}
var _tab := "Изображение"
var _help: Label
var _fresh: Array[Callable] = [] # обновить строки настроек
var _catch := ""                 # какое действие ждёт новую клавишу
var _fps: Label
var _music: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _tick: AudioStreamPlayer
var _defaults := {}


func _ready() -> void:
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	_font = sys
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 3
	_wide = fv
	_shared_buses()
	for k in KEYS:
		_defaults[k[0]] = InputMap.action_get_events(k[0]).duplicate()
	_read()
	if main.settings_path == "" or DisplayServer.get_name() == "headless":
		intro = false
	super._ready()
	_build_view()
	_build_over()
	_apply()
	if intro:
		_begin()
	else:
		_go("main")


# --- Кирпичики ------------------------------------------------------------

func _text(parent: Node, text: String, size: int, color := BONE, wide := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _wide if wide else _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _flat(color: Color, bar := Color.TRANSPARENT, pad := 18.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = bar
	s.border_width_left = 3 if bar.a > 0.0 else 0
	s.content_margin_left = pad
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## Пункт меню: без рамки, под курсором загорается полоска и строка сдвигается.
func _button(parent: Node, text: String, action: Callable) -> Button:
	return _item(parent, text, action, 21)


func _item(parent: Node, text: String, action: Callable, size := 24) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = size + 20
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _flat(Color.TRANSPARENT, Color.TRANSPARENT, 16))
	b.add_theme_stylebox_override("disabled", _flat(Color.TRANSPARENT, Color.TRANSPARENT, 16))
	b.add_theme_stylebox_override("hover", _flat(Color(0.88, 0.58, 0.27, 0.10), AMBER))
	b.add_theme_stylebox_override("pressed", _flat(Color(0.88, 0.58, 0.27, 0.22), AMBER))
	b.add_theme_stylebox_override("hover_pressed", _flat(Color(0.88, 0.58, 0.27, 0.22), AMBER))
	b.add_theme_stylebox_override("focus", _flat(Color(0.88, 0.58, 0.27, 0.06), AMBER))
	b.add_theme_color_override("font_color", Color(0.74, 0.72, 0.66))
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.38))
	for s in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color(1.0, 0.95, 0.86))
	b.mouse_entered.connect(_blip.bind(-26.0, 1.5))
	b.focus_entered.connect(_blip.bind(-30.0, 1.5))
	b.pressed.connect(_blip.bind(-17.0, 0.8))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _blip(volume: float, pitch: float) -> void:
	if _tick and _back.is_visible_in_tree():
		_tick.volume_db = volume
		_tick.pitch_scale = pitch
		_tick.play()


## Панель по центру: конец игры и список. Структура та же, что в ui.gd.
func _panel(title: String) -> VBoxContainer:
	var box := super._panel("")
	var head := box.get_child(0) as Label
	head.text = title.to_upper()
	head.add_theme_font_override("font", _wide)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var s := _flat(Color(0.025, 0.03, 0.034, 0.94))
	s.border_color = AMBER
	s.border_width_top = 2
	(box.get_parent().get_parent() as PanelContainer).add_theme_stylebox_override("panel", s)
	return box


func _full(parent: Node) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## Столбик слева. low: отступ от верха.
func _column(parent: Node, top: float, wide: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = Vector2(LEFT, top)
	v.custom_minimum_size.x = wide
	v.add_theme_constant_override("separation", 4)
	parent.add_child(v)
	return v


func _head(parent: Node, text: String) -> void:
	_text(parent, text, 34, BONE, true)
	var line := ColorRect.new()
	line.color = Color(AMBER, 0.55)
	line.custom_minimum_size.y = 1
	parent.add_child(line)
	_gap_in(parent, 10)


func _gap_in(parent: Node, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	parent.add_child(c)


func _field(parent: Node, hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(230, 46)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font", _font)
	e.add_theme_font_size_override("font_size", 21)
	e.add_theme_color_override("font_color", BONE)
	var s := _flat(Color(0, 0, 0, 0.5), Color.TRANSPARENT, 14)
	s.border_color = Color(ASH, 0.5)
	s.set_border_width_all(1)
	e.add_theme_stylebox_override("normal", s)
	var f: StyleBoxFlat = s.duplicate()
	f.border_color = AMBER
	e.add_theme_stylebox_override("focus", f)
	parent.add_child(e)
	return e


# --- Фон и звук -----------------------------------------------------------

func _build_view() -> void:
	_view = ShaderMaterial.new()
	_view.shader = preload("res://shaders/menu_back.gdshader")
	for t in [["photo", "back"], ["depth", "depth"]]:
		var path := "res://assets/menu/%s.jpg" % t[1]
		var img: Image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		if not img:
			push_error("Нет картинки %s: папка игры скопирована не целиком" % path)
			return
		_view.set_shader_parameter(t[0], ImageTexture.create_from_image(img))
	_back.material = _view
	for a in [["mus_low", "_music", "Music"], ["downpour", "_rain", "Game"]]:
		var p := AudioStreamPlayer.new()
		p.stream = Sfx.get_sound(a[0], true)
		p.bus = a[2]
		p.volume_db = -60.0
		add_child(p)
		set(a[1], p)
	_tick = AudioStreamPlayer.new()
	_tick.stream = Sfx.get_sound("click")
	_tick.bus = "Game"
	add_child(_tick)


## Музыка отдельной дорожкой, чтобы её громкость крутилась сама по себе.
func _shared_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Game")
	for a in main.score.get_children():
		if a is AudioStreamPlayer:
			a.bus = "Music"


func _view_step(delta: float) -> void:
	var here := _back.visible
	for p in [[_music, -13.0], [_rain, -23.0]]:
		if not p[0]:
			continue
		var want: float = p[1] if here else -60.0
		p[0].volume_db = move_toward(p[0].volume_db, want, delta * (16.0 if here else 60.0))
		if here and not p[0].playing:
			p[0].play()
		elif not here and p[0].playing and p[0].volume_db <= -59.0:
			p[0].stop()
	if not here or not _view:
		return
	var size := get_viewport().get_visible_rect().size
	var m := (get_viewport().get_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	_look = _look.lerp(m, minf(1.0, delta * 2.2))
	_view.set_shader_parameter("mouse", _look)
	_view.set_shader_parameter("screen", size)
	_view.set_shader_parameter("dim", move_toward(_view.get_shader_parameter("dim") if _view.get_shader_parameter("dim") != null else 1.0, 0.42 if _settings.visible else 1.0, delta * 3.0))
	_storm -= delta
	if _storm < 0.0:
		_storm = randf_range(14.0, 30.0)
		_flash_left = 0.7
		get_tree().create_timer(randf_range(1.2, 2.6)).timeout.connect(func():
			if _back.visible:
				var a := AudioStreamPlayer.new()
				a.stream = Sfx.get_sound("thunder_1")
				a.bus = "Game"
				a.volume_db = -17.0
				add_child(a)
				a.finished.connect(a.queue_free)
				a.play())
	_flash_left = maxf(0.0, _flash_left - delta)
	var t := 0.7 - _flash_left
	_view.set_shader_parameter("flash", 0.0 if _flash_left <= 0.0 else maxf(0.0, (1.0 if t < 0.07 else (0.25 if t < 0.16 else 0.8 * (1.0 - (t - 0.16) / 0.54)))))


# --- Заставка и загрузка --------------------------------------------------

func _build_over() -> void:
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.visible = false
	add_child(_cover)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(mid)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	mid.add_child(box)
	_cover_text = box
	for t in [["Играй в наушниках и в темноте", 28, BONE], ["Игра слышит твой голос через микрофон", 19, ASH], ["В игре есть резкие звуки и вспышки света", 19, ASH]]:
		_text(box, t[0], t[1], t[2]).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_press = _text(_menu, "НАЖМИ ЛЮБУЮ КЛАВИШУ", 19, BONE, true)
	_press.position = Vector2(LEFT + 4, 330)
	_press.visible = false
	_load = ColorRect.new()
	_load.color = Color(0.008, 0.010, 0.012)
	_load.set_anchors_preset(Control.PRESET_FULL_RECT)
	_load.visible = false
	add_child(_load)
	var low := VBoxContainer.new()
	low.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	low.offset_left = LEFT
	low.offset_top = -130
	_load.add_child(low)
	_text(low, "ЗАГРУЗКА", 26, AMBER, true)
	_tip = _text(low, "", 18, ASH)
	_fps = _text(self, "", 15, Color(0.6, 0.8, 0.5))
	_fps.position = Vector2(12, 8)


func _begin() -> void:
	_stage = 1
	_go("")
	_cover.visible = true
	_cover.modulate.a = 1.0
	_cover_text.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_cover_text, "modulate:a", 1.0, 0.7).set_delay(0.3)
	t.tween_interval(2.6)
	t.tween_property(_cover_text, "modulate:a", 0.0, 0.6)
	t.tween_callback(_to_press)


func _to_press() -> void:
	if _stage != 1:
		return
	_stage = 2
	_press.visible = true
	create_tween().tween_property(_cover, "modulate:a", 0.0, 1.4)


func _wake() -> void:
	if _stage == 1:
		_to_press()
		_cover_text.visible = false
	elif _stage == 2:
		_stage = 0
		_cover.visible = false
		_press.visible = false
		_blip(-14.0, 0.7)
		_go("main")


## Мир строится несколько секунд. Сначала показать экран загрузки, потом строить.
func _loading(start: Callable) -> void:
	_tip.text = TIPS.pick_random()
	_load.visible = true
	_load.modulate.a = 1.0
	for i in 3:
		await get_tree().process_frame
	start.call()
	if not main.playing:
		_load.visible = false


# --- Главное меню ---------------------------------------------------------

func _build_menu() -> void:
	_menu = _full(self)
	_title = _full(_menu)
	var name_ := _text(_title, "СКВАЖИНА", 96, Color(0.90, 0.86, 0.78), true)
	var spread := FontVariation.new()
	spread.base_font = _font
	spread.spacing_glyph = 9
	spread.variation_embolden = 0.7
	name_.add_theme_font_override("font", spread)
	name_.position = Vector2(LEFT - 4, 92)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/menu_title.gdshader")
	name_.material = paint
	var stripe := ColorRect.new()
	stripe.color = RED
	stripe.position = Vector2(LEFT + 2, 214)
	stripe.size = Vector2(74, 4)
	_title.add_child(stripe)
	_menu_progress = _text(_title, "", 18, ASH)
	_menu_progress.position = Vector2(LEFT + 92, 203)

	var first := _column(_menu, 292, 400)
	_sheets["main"] = first
	_item(first, "Играть одному", func(): _remember_address(); _loading(main.play_solo))
	_item(first, "Играть с друзьями", _go.bind("friends"))
	_item(first, "Настройки", func(): _remember_address(); _open_settings(_menu))
	_item(first, "Об игре", _go.bind("about"))
	_item(first, "Выход", _go.bind("quit"))

	var pals := _column(_menu, 280, 470)
	_sheets["friends"] = pals
	_item(pals, "Создать комнату", func(): _remember_address(); main.host_game())
	_text(pals, "   Получишь код из 6 цифр, скажи его друзьям", 15, ASH)
	_gap_in(pals, 12)
	_text(pals, " Войти к другу", 17, AMBER)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	pals.add_child(row)
	_ip_edit = _field(row, "Код, 6 цифр")
	_ip_edit.text = main.last_ip
	_ip_edit.text_submitted.connect(func(_t): _on_join())
	_item(row, "Войти", _on_join, 22)
	_gap_in(pals, 12)
	_item(pals, "Без Steam, в одной сети", func(): _remember_address(); main.host_game(true), 18)
	_item(pals, "Назад", _go.bind("main"), 20)

	var about := _column(_menu, 284, 560)
	_sheets["about"] = about
	for t in [["Кооперативный хоррор. Можно пройти одному или с друзьями.", 19, BONE], ["Некоммерческая игра, сделана на Godot Engine.", 17, ASH], ["Голоса: ElevenLabs (elevenlabs.io)", 17, ASH], ["Лицензии звуков и библиотек: файл LICENSES.txt в папке игры", 17, ASH]]:
		var l := _text(about, t[0], t[1], t[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gap_in(about, 14)
	_item(about, "Назад", _go.bind("main"), 20)

	var quit := _column(_menu, 292, 400)
	_sheets["quit"] = quit
	_text(quit, " Выйти из игры?", 22, BONE)
	_gap_in(quit, 8)
	_item(quit, "Остаться", _go.bind("main"))
	_item(quit, "Выйти", func(): main.save_settings(); get_tree().quit())

	_status = _text(_menu, "", 18, AMBER)
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_status.offset_left = LEFT + 4
	_status.offset_top = -92
	var foot := _text(_menu, "Enter: выбрать      Esc: назад      F11: полный экран", 14, Color(ASH, 0.75))
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = LEFT + 4
	foot.offset_top = -44


func _go(to: String) -> void:
	_sheet = to
	for n: String in _sheets:
		var c: Control = _sheets[n]
		c.visible = n == to
		if n == to:
			c.modulate.a = 0.0
			c.position.x = LEFT - 18.0
			var t := create_tween().set_parallel()
			t.tween_property(c, "modulate:a", 1.0, 0.22)
			t.tween_property(c, "position:x", LEFT, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			_focus_first(c)


func _focus_first(c: Node) -> void:
	for b in c.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
			b.grab_focus()
			return


func show_menu(message := "") -> void:
	super.show_menu(message)
	if _load:
		_load.visible = _load.visible and message == "" and not main.playing
	if _stage == 0 and not _sheets.is_empty():
		_go("friends" if message != "" else "main")


func show_game() -> void:
	super.show_game()
	_apply()
	if _load and _load.visible:
		var t := create_tween()
		t.tween_interval(0.25)
		t.tween_property(_load, "modulate:a", 0.0, 0.9)
		t.tween_callback(func(): _load.visible = false)


func _only(screen: Control) -> void:
	super._only(screen)
	if _veil:
		_veil.visible = false
		_hud.modulate.a = 1.0
	if screen == _hud and _cover:
		_stage = 0
		_cover.visible = false
		_press.visible = false
	elif screen == _lobby or screen == _end:
		_focus_first(screen)


# --- Комната и пауза ------------------------------------------------------

func _build_lobby() -> void:
	_lobby = _full(self)
	var box := _column(_lobby, 96, 460)
	_head(box, "КОМНАТА")
	_code_label = _text(box, "", 54, AMBER, true)
	_copy_button = _item(box, "Скопировать код", func(): DisplayServer.clipboard_set(main.room_code); _copy_button.text = "Скопировано", 18)
	_gap_in(box, 8)
	_lobby_list = _text(box, "", 20, BONE)
	_gap_in(box, 14)
	_start_button = _item(box, "Начать игру", func(): _loading(main.start_match), 26)
	_item(box, "Настройки", func(): _open_settings(_lobby), 21)
	_item(box, "Выйти из комнаты", func(): main.leave(), 21)


func show_lobby() -> void:
	if _load:
		_load.visible = false
	_copy_button.text = "Скопировать код"
	super.show_lobby()


func _build_pause() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(0.0, 0.004, 0.008, 0.84)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.visible = false
	add_child(_veil)
	_pause = _full(self)
	var box := _column(_pause, 150, 400)
	_head(box, "ПАУЗА")
	_text(box, "Игра в это время продолжается", 16, ASH)
	_gap_in(box, 12)
	_item(box, "Продолжить", func(): _set_pause(false))
	_item(box, "Настройки", func(): _open_settings(_pause))
	var out: Button
	out = _item(box, "Выйти в меню", func():
		if out.text == "Выйти в меню":              # второе нажатие подтверждает
			out.text = "Точно выйти? Нажми ещё раз"
		else:
			main.leave())
	_pause.visibility_changed.connect(func(): out.text = "Выйти в меню")


func _set_pause(on: bool) -> void:
	_hud.modulate.a = 0.0 if on else 1.0        # надписи игры не лезут под меню
	_veil.visible = on
	super._set_pause(on)
	if on:
		_focus_first(_pause)


# --- Настройки ------------------------------------------------------------

func _build_settings() -> void:
	_settings = _full(self)
	_settings.visible = false
	var box := _column(_settings, 44, 800)
	_text(box, "НАСТРОЙКИ", 34, BONE, true)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var line := ColorRect.new()
	line.color = Color(AMBER, 0.45)
	line.custom_minimum_size.y = 1
	box.add_child(line)
	_gap_in(box, 6)
	var scroll_h := 440.0
	for n in ["Изображение", "Звук", "Микрофон", "Управление"]:
		var b := _item(bar, n, _show_tab.bind(n), 19)
		var s := ScrollContainer.new()
		s.custom_minimum_size = Vector2(800, scroll_h)
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		s.follow_focus = true
		box.add_child(s)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		s.add_child(v)
		_tabs[n] = [b, s, v]
	_help = _text(box, "", 16, ASH)
	_help.custom_minimum_size = Vector2(800, 42)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	box.add_child(foot)
	_item(foot, "Готово", _close_settings, 21)
	_item(foot, "Сбросить эту вкладку", _reset_tab, 17)
	_fill_image(_tabs["Изображение"][2])
	_fill_sound(_tabs["Звук"][2])
	_fill_mic(_tabs["Микрофон"][2])
	_fill_keys(_tabs["Управление"][2])
	_show_tab(_tab)


## Строка настройки. step(-1/+1): стрелки и клик, show: что написать справа, level: 0..1 для полоски или пусто.
func _row(parent: Node, text: String, help: String, step: Callable, show: Callable, level := Callable(), put := Callable(), arrows := true) -> Button:
	var b := _item(parent, "", func(): step.call(1), 18)
	b.custom_minimum_size = Vector2(780, 38)
	var l := _text(b, text, 18, Color(0.76, 0.74, 0.68))
	l.position = Vector2(20, 8)
	var hint := func(): _help.text = help
	b.mouse_entered.connect(hint)
	b.focus_entered.connect(hint)
	var right := HBoxContainer.new()
	right.position = Vector2(400, 3)
	right.size = Vector2(364, 32)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(right)
	var value := _text(right, "", 18, AMBER)
	if level.is_valid():
		var s := HSlider.new()
		s.max_value = 1.0
		s.step = 0.01
		s.focus_mode = Control.FOCUS_NONE
		s.custom_minimum_size = Vector2(270, 32)
		var rail := _flat(Color(1, 1, 1, 0.13), Color.TRANSPARENT, 0)
		rail.content_margin_top = 2
		rail.content_margin_bottom = 2
		s.add_theme_stylebox_override("slider", rail)
		for a in ["grabber_area", "grabber_area_highlight"]:
			var fill: StyleBoxFlat = rail.duplicate()
			fill.bg_color = AMBER
			s.add_theme_stylebox_override(a, fill)
		right.add_child(s)
		right.move_child(s, 0)
		value.custom_minimum_size.x = 80
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.value_changed.connect(func(v): put.call(v); value.text = show.call())
		_fresh.append(func(): s.set_value_no_signal(level.call()); value.text = show.call())
	else:
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for side in ([-1, 1] if arrows else []):
			var arrow := _item(right, "‹" if side < 0 else "›", func(): step.call(side); _refresh(), 24)
			arrow.focus_mode = Control.FOCUS_NONE
			arrow.custom_minimum_size = Vector2(38, 32)
			arrow.alignment = HORIZONTAL_ALIGNMENT_CENTER
			for st in ["normal", "hover", "pressed"]:
				arrow.add_theme_stylebox_override(st, StyleBoxEmpty.new())
			if side < 0:
				right.move_child(arrow, 0)
		_fresh.append(func(): value.text = show.call())
	b.pressed.connect(_refresh)
	b.gui_input.connect(func(e: InputEvent):
		for k in [["ui_left", -1], ["ui_right", 1]]:
			if e.is_action_pressed(k[0], true):
				step.call(k[1])
				_refresh()
				_blip(-24.0, 1.3)
				b.accept_event())
	return b


func _refresh() -> void:
	for f in _fresh:
		f.call()


func _choice(parent: Node, text: String, help: String, names: Array, read: Callable, write: Callable) -> void:
	_row(parent, text, help, func(d): write.call(posmod(read.call() + d, names.size())), func(): return names[clampi(read.call(), 0, names.size() - 1)])


func _switch(parent: Node, text: String, help: String, read: Callable, write: Callable) -> void:
	_choice(parent, text, help, ["Нет", "Да"], func(): return int(read.call()), func(i): write.call(i == 1))


func _range(parent: Node, text: String, help: String, from: float, to: float, step: float, unit: String, read: Callable, write: Callable) -> void:
	var put := func(k: float): write.call(snappedf(lerpf(from, to, k), step))
	_row(parent, text, help, func(d): write.call(clampf(read.call() + d * step * (1.0 if (to - from) / step < 30.0 else 5.0), from, to)),
		func(): return ("%d%%" % roundi(read.call() * 100.0)) if unit == "%" else "%d%s" % [roundi(read.call()), unit], func(): return inverse_lerp(from, to, read.call()), put)


func _set_opt(key: String, v: Variant) -> void:
	opt[key] = v
	_apply()


func _own(key: String) -> Callable:
	return func(): return opt[key]


func _put_opt(key: String) -> Callable:
	return func(v): _set_opt(key, v)


func _fill_image(v: Node) -> void:
	_switch(v, "Полный экран", "То же самое делает F11", main.is_fullscreen, main.set_fullscreen)
	_choice(v, "Размер окна", "Действует, когда игра не на полный экран", SIZES.map(func(s): return "%d × %d" % [s.x, s.y]), _own("size"), _put_opt("size"))
	_choice(v, "Качество графики", "Высокая: больше теней и чёткие отражения. Низкая: для слабого компьютера", ["Низкое", "Среднее", "Высокое"], func(): return main.quality, func(i): main.quality = i; _apply())
	_range(v, "Чёткость картинки", "Если мало кадров, убавь: игра рисует меньше точек и растягивает", 0.5, 1.0, 0.05, "%", _own("scale"), _put_opt("scale"))
	_range(v, "Яркость", "Игра задумана тёмной. Прибавляй, только если не видно, куда ступать", 0.7, 1.3, 0.05, "%", _own("bright"), _put_opt("bright"))
	_range(v, "Угол обзора", "Больше: видно шире. Меньше: всё крупнее", 65.0, 95.0, 1.0, "°", _own("fov"), _put_opt("fov"))
	_switch(v, "Вертикальная синхронизация", "Убирает разрывы картинки. Без неё мышь отзывается быстрее", _own("vsync"), _put_opt("vsync"))
	_choice(v, "Предел кадров", "Меньше кадров: компьютер тише и холоднее", CAPS.map(func(c): return "Без предела" if c == 0 else "%d" % c), func(): return CAPS.find(opt.cap) if opt.cap else CAPS.size() - 1, func(i): _set_opt("cap", CAPS[i]))
	_range(v, "Покачивание при ходьбе", "Убавь, если укачивает", 0.0, 1.0, 0.05, "%", func(): return main.sway, func(x): main.sway = x)
	_switch(v, "Показывать кадры в секунду", "Число в левом верхнем углу", _own("fps"), _put_opt("fps"))


func _fill_sound(v: Node) -> void:
	_range(v, "Общая громкость", "Громкость всего сразу", 0.0, 1.0, 0.01, "%", _own("master"), _put_opt("master"))
	_range(v, "Звуки игры", "Шаги, двери, дождь, всё вокруг. На слух врага не влияет", 0.0, 1.0, 0.01, "%", func(): return main.volume, func(x): main.volume = x)
	_range(v, "Музыка", "Громкость музыки внутри звуков игры", 0.0, 1.0, 0.01, "%", _own("music"), _put_opt("music"))
	_range(v, "Голоса друзей", "Насколько громко слышно друзей", 0.0, 1.0, 0.01, "%", func(): return main.voice_volume, func(x): main.voice_volume = x)


func _fill_mic(v: Node) -> void:
	var devices: Array = Array(AudioServer.get_input_device_list())
	if devices.is_empty():
		devices = ["Default"]
	_choice(v, "Микрофон", "Каким микрофоном тебя слышно", devices.map(func(d): return "Как в системе" if d == "Default" else (d if d.length() < 27 else d.left(25) + "…")),
		func(): return maxi(0, devices.find(AudioServer.input_device)), func(i): main.mic.set_device(devices[i]))
	_choice(v, "Говорить", "По кнопке: голос уходит, только пока держишь клавишу", ["Просто голосом", "Пока держу кнопку"], func(): return main.mic.mode, func(i): main.mic.mode = i)
	_range(v, "Порог шума", "Всё, что тише порога, не слышно никому", -70.0, -10.0, 1.0, " дБ", func(): return main.mic.threshold_db, func(x): main.mic.threshold_db = x; main.mic.tuned = true)
	_switch(v, "Убирать шум", "Вентилятор, гул, клавиатура", func(): return main.mic.denoise, func(on): main.mic.denoise = on)
	_switch(v, "Не ловить звук колонок", "Чтобы игра не слышала саму себя", func(): return main.mic.echo_cancel, func(on): main.mic.echo_cancel = on)
	_gap_in(v, 8)
	var meter := MicMeter.new()
	meter.mic = main.mic
	v.add_child(meter)
	_text(v, "   Красная черта: порог шума. Белая: твоя обычная речь", 15, ASH)
	_calib_button = _item(v, "Настроить под мой голос", _on_calibrate, 19)
	_calib_label = _text(v, "", 17, AMBER)
	_calib_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hear_button = CheckButton.new()
	_hear_button.text = "Послушать себя (лучше в наушниках)"
	_hear_button.add_theme_font_override("font", _font)
	_hear_button.add_theme_font_size_override("font_size", 18)
	_hear_button.toggled.connect(func(on): main.hear_myself = on)
	v.add_child(_hear_button)
	_text(v, "   Игра помнит твои фразы, пока открыта, и никуда их не записывает", 15, ASH)
	main.mic.calibrated.connect(func(_ok, text): _calib_label.text = text; _refresh())


func _fill_keys(v: Node) -> void:
	_range(v, "Чувствительность мыши", "Как быстро поворачивается взгляд", 0.2, 3.0, 0.05, "%", _own("sens"), _put_opt("sens"))
	_switch(v, "Перевернуть мышь по высоте", "Мышь вперёд: взгляд вниз", _own("flip"), _put_opt("flip"))
	_gap_in(v, 6)
	for k in KEYS:
		var act: String = k[0]
		_row(v, k[1], "Нажми и выбери новую клавишу. Подсказки в игре называют клавиши, которые стояли сначала", func(_d): _catch = act,
			func(): return "нажми клавишу…" if _catch == act else _key_name(act), Callable(), Callable(), false)


func _key_name(action: String) -> String:
	var list := InputMap.action_get_events(action)
	if list.is_empty():
		return "нет"
	var e: InputEvent = list[0]
	if e is InputEventMouseButton:
		return {1: "Левая кнопка мыши", 2: "Правая кнопка мыши", 3: "Колесо мыши"}.get(e.button_index, "Кнопка мыши %d" % e.button_index)
	return {"Space": "Пробел", "Up": "Стрелка вверх", "Down": "Стрелка вниз", "Left": "Стрелка влево", "Right": "Стрелка вправо"}.get(OS.get_keycode_string(e.physical_keycode), OS.get_keycode_string(e.physical_keycode))


## Новая клавиша. Если она уже занята, действия меняются клавишами.
func _bind(action: String, event: InputEvent) -> void:
	for k in KEYS:
		if k[0] != action and InputMap.action_has_event(k[0], event):
			var old := InputMap.action_get_events(action)
			InputMap.action_erase_events(k[0])
			for e in old:
				InputMap.action_add_event(k[0], e)
			_remember_key(k[0])
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)
	_remember_key(action)


func _remember_key(action: String) -> void:
	var list := InputMap.action_get_events(action)
	if list.size():
		opt.keys[action] = -list[0].button_index if list[0] is InputEventMouseButton else int(list[0].physical_keycode)


func _show_tab(n: String) -> void:
	_tab = n
	_catch = ""
	_help.text = ""
	for t: String in _tabs:
		_tabs[t][1].visible = t == n
		_tabs[t][0].add_theme_color_override("font_color", AMBER if t == n else ASH)
	if n != "Микрофон" and _hear_button:
		_hear_button.button_pressed = false
	_refresh()


func _reset_tab() -> void:
	match _tab:
		"Изображение":
			opt.merge({"vsync": true, "cap": 0, "scale": 1.0, "bright": 1.0, "fov": 78.0, "fps": false}, true)
			main.quality = 1
			main.sway = 1.0
		"Звук":
			opt.merge({"master": 1.0, "music": 1.0}, true)
			main.volume = 0.3
			main.voice_volume = 0.6
		"Микрофон":
			main.mic.mode = 0
			main.mic.denoise = true
			main.mic.echo_cancel = true
		"Управление":
			opt.merge({"sens": 1.0, "flip": false, "keys": {}}, true)
			for a: String in _defaults:
				InputMap.action_erase_events(a)
				for e in _defaults[a]:
					InputMap.action_add_event(a, e)
	_apply()
	_refresh()


func _open_settings(from: Control) -> void:
	super._open_settings(from)
	_veil.visible = from == _pause
	_show_tab(_tab)
	_focus_first(_tabs[_tab][1])


func _close_settings() -> void:
	super._close_settings()
	_veil.visible = _settings_from == _pause
	if _settings_from == _menu:
		_go("main")
	else:
		_focus_first(_settings_from)


func _leave_settings() -> void:
	if _settings.visible:
		_catch = ""
		_write()
	super._leave_settings()


# --- Применить и запомнить ------------------------------------------------

func _apply() -> void:
	var i := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(opt.music, 0.0001)))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(opt.master, 0.0001)))
	if _fps:
		_fps.visible = opt.fps
	if DisplayServer.get_name() == "headless" or main.settings_path == "":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if opt.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = opt.cap
	var want: Vector2i = SIZES[clampi(opt.size, 0, SIZES.size() - 1)]
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED and get_window().size != want and opt.size != _sized:
		var area := DisplayServer.screen_get_usable_rect(get_window().current_screen)
		get_window().size = want
		get_window().position = area.position + (area.size - want).max(Vector2i.ZERO) / 2
	_sized = opt.size
	var v := get_viewport()
	if main.quality > 0:                          # на низкой масштаб уже выбран в graphics.gd
		v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if opt.scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		v.scaling_3d_scale = opt.scale
	else:
		v.scaling_3d_scale = 0.67 * opt.scale


var _sized := 0


func _read() -> void:
	var c := ConfigFile.new()
	if main.settings_path == "" or c.load("user://menu.cfg") != OK:
		return
	for k: String in opt:
		var v = c.get_value("menu", k, opt[k])
		if typeof(v) == typeof(opt[k]):
			opt[k] = v
	for a: String in opt.keys:
		if not InputMap.has_action(a):
			continue
		var code: int = opt.keys[a]
		var e: InputEvent
		if code < 0:
			e = InputEventMouseButton.new()
			e.button_index = -code
		else:
			e = InputEventKey.new()
			e.physical_keycode = code
		InputMap.action_erase_events(a)
		InputMap.action_add_event(a, e)


func _write() -> void:
	if main.settings_path == "":
		return
	var c := ConfigFile.new()
	for k: String in opt:
		c.set_value("menu", k, opt[k])
	c.save("user://menu.cfg")


# --- Каждый кадр и клавиши ------------------------------------------------

func _process(delta: float) -> void:
	super._process(delta)
	_view_step(delta)
	if _press and _press.visible:
		_press.modulate.a = 0.55 + 0.4 * sin(Time.get_ticks_msec() * 0.0028)
	if _fps and _fps.visible:
		_fps.text = "%d" % Engine.get_frames_per_second()
	if main.playing and main.world:
		if main.world._film:
			main.world._film.set_shader_parameter("gain", 1.15 * opt.bright)
		var p = main.local_player()
		if p and p.camera and p.camera.fov != opt.fov:
			p.camera.fov = opt.fov


func _input(event: InputEvent) -> void:
	if _catch != "":
		var key: bool = event is InputEventKey and event.pressed and not event.echo
		var click: bool = event is InputEventMouseButton and event.pressed
		if key and event.keycode == KEY_ESCAPE:
			_catch = ""
		elif key:
			var e := InputEventKey.new()
			e.physical_keycode = event.physical_keycode
			_bind(_catch, e)
			_catch = ""
		elif click:
			var e := InputEventMouseButton.new()
			e.button_index = event.button_index
			_bind(_catch, e)
			_catch = ""
		else:
			return
		_refresh()
		get_viewport().set_input_as_handled()
	elif _stage > 0:
		if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed() and not event.is_echo():
			if event is InputEventKey and event.keycode in [KEY_F11, KEY_ALT]:
				return
			_wake()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and main.controls_on and main.work.grab == "":
		event.relative *= Vector2(opt.sens, -opt.sens if opt.flip else opt.sens)


func _unhandled_input(event: InputEvent) -> void:
	if main.playing:
		super._unhandled_input(event)
	elif event.is_action_pressed("ui_cancel"):
		if _settings.visible:
			_close_settings()
		elif _menu.visible and _sheet in ["friends", "about", "quit"]:
			_go("main")
		elif _menu.visible and _sheet == "main":
			_go("quit")
		get_viewport().set_input_as_handled()
