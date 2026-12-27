extends Node
## Музыка главы. Четыре дорожки одной длины играют вместе, а громкость ведёт напряжение этого игрока.
## Перед ударом и после него музыка пропадает: тишина страшнее. Дорожки собирает blender/make_sounds.py score.

const Sfx = preload("res://scripts/sfx.gd")
const TRACKS := ["mus_low", "mus_bells", "mus_pulse", "mus_high"]

var main: Node
var tension := 0.0
var _play: Array[AudioStreamPlayer] = []
var _mute := 0.0


func _ready() -> void:
	for n in TRACKS:
		var a := AudioStreamPlayer.new()
		a.stream = Sfx.get_sound(n, true)
		a.bus = "Game"
		a.volume_db = -60.0
		add_child(a)
		_play.append(a)


## Испуг: всё смолкает.
func hush(sec: float) -> void:
	_mute = maxf(_mute, sec)


func clear() -> void:
	tension = 0.0
	_mute = 0.0
	for a in _play:
		a.stop()


## Насколько страшно мне сейчас, 0..1.
func _want(me: Node3D) -> float:
	var s: Node = main.story
	var k := 0.12 if s.step < s.Step.BREAK else 0.36
	if s.step == s.Step.WAIT:                    # чем ближе лифт, тем туже
		k = 0.45 + 0.35 * clampf(s.time / 38.0, 0.0, 1.0)
	elif s.step == s.Step.INSIDE:
		k = 0.8
	for list in [[main.monster, 26.0, 0.65], [main.fear.crawler, 20.0, 0.55], [main.fear.phantom, 16.0, 0.35]]:
		var m = list[0]
		if is_instance_valid(m) and m.visible:
			k += list[2] * clampf(1.0 - m.global_position.distance_to(me.global_position) / list[1], 0.0, 1.0)
	if s.scares:
		k += 0.3 * s.scares._dark
	return clampf(k, 0.0, 1.0)


func _process(delta: float) -> void:
	var on: bool = main.playing and main.story.active and not main.world.riding
	var me: Node3D = main.local_player() if on else null
	if not me:
		if _play[0].playing:
			for a in _play:
				a.volume_db = move_toward(a.volume_db, -60.0, delta * 20.0)
			if _play[0].volume_db <= -59.0:
				clear()
		return
	if not _play[0].playing:
		for a in _play:
			a.play()
	_mute -= delta
	tension = move_toward(tension, _want(me), delta * (0.22 if _want(me) > tension else 0.07))
	var t := tension
	var calm: bool = main.story.step < main.story.Step.BREAK
	var radio: bool = main.world._music.playing and me.global_position.distance_to(main.world.spots["music"]) < 30.0
	var loud := [smoothstep(0.05, 0.4, t), smoothstep(0.62, 0.3, t) * (0.0 if radio else (0.9 if calm else 0.55)), smoothstep(0.42, 0.75, t), smoothstep(0.60, 0.95, t)]
	for i in 4:
		var want: float = linear_to_db(maxf(0.001, loud[i])) + [-15.0, -17.0, -14.0, -17.0][i]
		if _mute > 0.0 or main.other.on:
			want = -60.0
		_play[i].volume_db = move_toward(_play[i].volume_db, maxf(want, -60.0), delta * (90.0 if _mute > 0.0 else 9.0 if want > -50.0 else 16.0))
