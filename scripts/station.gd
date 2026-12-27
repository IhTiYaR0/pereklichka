extends "res://scripts/builder.gd"
## Станция «Скважина», первый уровень. Огромный завод посреди леса.
## Дорога с юга (+Z), буровой корпус на севере (-Z). Размеры в метрах.

const PLACES := {
	"Столовая": Rect2(-44, 24, 14, 14),
	"Спальня": Rect2(-44, 4, 5.4, 20),
	"Душевая": Rect2(-44, -6, 5.4, 10),
	"Кабинет": Rect2(-35.4, 14, 5.4, 10),
	"Медпункт": Rect2(-35.4, 4, 5.4, 10),
	"Склад": Rect2(-35.4, -6, 5.4, 10),
	"Коридор": Rect2(-38.6, -6, 3.2, 30),
	"Котельная": Rect2(27, 12, 15, 13),
	"Гараж": Rect2(-45, -32, 14, 11),
	"Лаборатория": Rect2(-45, -51, 13, 11),
	"Радиорубка": Rect2(32, -16, 9, 7.5),
	"Мастерская": Rect2(-27, 18, 8.5, 7.5),
	"Склад ГСМ": Rect2(18, 32, 8, 7),
	"Насосная": Rect2(33, -46, 9, 8),
	"Буровой корпус": Rect2(-20, -54, 40, 28),
}
const PATHS := [
	[Vector2(0, 98), Vector2(0, -28)], [Vector2(0, 31), Vector2(-29, 31)], [Vector2(0, 18.5), Vector2(26, 18.5)],
	[Vector2(2, 2), Vector2(22, -4)], [Vector2(22, -4), Vector2(31, -11)], [Vector2(-37, -8), Vector2(-14, -20)], [Vector2(-14, -20), Vector2(0, -22)],
]
const SPEAKERS: Array[Vector3] = []
const LIFT := Vector3(0, 0, -41)
const Things = preload("res://scripts/things.gd")
const LIFT_HALF := 1.9
const VAN := Vector3(6.4, 0, 43)
const KNOLL := Vector3(36.5, 3.6, -12.2)      # холм с радиорубкой
const YARD := Rect2(-47, -57, 94, 108)

var beds: Array[Vector3] = []
var spots := {}
var lamps: Array[Vector3] = []
var coats: Array[MeshInstance3D] = []
var closet: MeshInstance3D
# Двери: [петля, куда смотрит закрытая, на сколько открывается, ширина, высота, открыта ли сразу]
const DOORS := [
	[Vector3(-30, 0, 30), -PI / 2, 1.75, 2.0, 2.95, false, 0.4], [Vector3(-37.85, 0, -6), 0.0, 1.8, 1.7, 2.95, false, 0.4],
	[Vector3(-38.6, 0, -2.85), -PI / 2, -1.75, 1.7, 2.95, false, 0.2], [Vector3(-38.6, 0, 9.15), -PI / 2, 1.62, 1.7, 2.95, true, 0.2],
	[Vector3(-35.4, 0, 7.65), -PI / 2, 1.8, 1.7, 2.95, false, 0.2], [Vector3(-35.4, 0, 18.15), -PI / 2, 1.7, 1.7, 2.95, true, 0.2],
	[Vector3(-38.1, 0, 24), 0.0, 1.62, 2.2, 2.95, false, 0.2], [Vector3(27, 0, 17.3), -PI / 2, -1.85, 2.4, 2.95, false, 0.45],
	[Vector3(-20, 0, -34.9), -PI / 2, -1.7, 1.8, 2.95, false, 0.3], [Vector3(-8.6, 0, 45.3), -PI / 2, 1.6, 1.4, 2.6, true, 0.18],
	[Vector3(-18.5, 0, 20.9), -PI / 2, 1.62, 1.7, 2.95, false, 0.3], [Vector3(18, 0, 34.65), -PI / 2, -1.62, 1.7, 2.95, false, 0.3], [Vector3(36.65, 0, -38), 0.0, -1.62, 1.7, 2.95, false, 0.3],
	[Vector3(-35.4, 0, -1.85), -PI / 2, 1.75, 1.7, 2.95, false, 0.2], [Vector3(-32, 0, -46.35), -PI / 2, 1.7, 1.7, 2.95, false, 0.3],
]
const BOOTH_DOOR := [Vector3(32, 0, -11.25), -PI / 2, -1.8, 1.7, 2.95, false]
const NOTES := [
	["Журнал смены, 3 октября", "Глубина 12 262. Долото встало. Опустили микрофон, чтобы послушать, что мешает.\n\nСверлить дальше не хочет никто. Там кто-то дышит в такт нам.", Vector3(-31.9, 0.8, 18.6), 0.3],
	["Объявление в столовой", "НАПОМИНАНИЕ СМЕНЕ\n\n1. В кабине лифта не разговаривать.\n2. Не отзываться, если вас позвали по имени со стороны скважины.\n3. Проверяйте, кто стоит рядом, прежде чем ответить.", Vector3(-41.2, 0.81, 27.3), -0.2],
	["Листок под подушкой", "Гриша поднялся наверх во вторник.\n\nВ среду поднялся ещё один Гриша. Поздоровался, сел пить чай. Тот, вторничный, смотрел на него и молчал.\n\nУтром Гриша был один. Который, я не спросил.", Vector3(-42.6, 0.62, 13.6), 1.2],
	["Карта больного", "Жалобы: слышит собственный голос из вентиляции.\nОсмотр: сердцебиения не слышно. Пациент ходит, ест, шутит.\n\nПовторный осмотр. Прослушала себя. Тоже не слышно.", Vector3(-31.4, 0.62, 12.1), 0.4],
	["Инструкция к генератору", "Бак 20 литров, канистры стоят у грузовика.\nЗаводить долго, стартёр старый.\n\nПриписка от руки: КОГДА ОН РАБОТАЕТ, ОНО НЕ СЛЫШИТ ШАГОВ РЯДОМ. НО СЛЫШИТ ЕГО САМОГО.", Vector3(29.6, 0.02, 21.4), 0.7],
	["Записка у пульта лифта", "Спустилось 14. Поднялось 14.\n\nЯ считал ещё раз. Я наверху остался один и никуда не ездил. Значит, спускалось 13.", Vector3(4.6, 0.02, -36.4), -0.6],
]
# Плёнки: их слушают. [название, текст, звук, место, поворот]
const TAPES := [
	["Плёнка № 7", "«Сегодня за ужином смеялись все пятнадцать.\n\nНас четырнадцать».", "tape_a", Vector3(-41.8, 0.92, -29.6), 0.4],
	["Плёнка № 19", "«Тамара поёт на кухне, я записал. Проиграл назад.\n\nТам поёт не она».", "tape_b", Vector3(-39.2, 0.86, -48.6), -0.3],
	["Плёнка № 30", "«Я больше не проверяю, кто стоит за дверью.\n\nОни всё равно говорят моим голосом».", "tape_c", Vector3(-33.6, 0.62, -4.4), 0.8],
]
const NOTES_MORE := [
	["Наклейка на верстаке", "Машину с базы не чинить. Начальник сказал, она уже никуда не поедет.\n\nЯ спросил, откуда он знает. Он сказал: «Они все так приезжают».", Vector3(-38.6, 0.92, -22.6), 0.2],
	["Лабораторный журнал", "Проба воды с глубины. Поставили в банке на стол.\n\nРазговаривали рядом с ней час. Когда замолчали, по воде ещё шли круги.", Vector3(-36.0, 0.86, -48.8), 0.5],
	["Царапины на стене склада", "1  2  3  4  5  6\n\nГОВОРЯТ ЗА ДВЕРЬЮ МОИМ ГОЛОСОМ\nНЕ ОТКРЫВАТЬ\nНЕ ОТКРЫВАТЬ СЕБЕ", Vector3(-30.9, 0.03, 0.8), 1.4],
]
const NOTE_BOOTH := ["Радиожурнал", "Диспетчерская не отвечает с апреля. Провод перерезан у самой мачты, чинить нечем.\n\nНо Вера выходит на связь каждый вечер. Спрашивает, как мы. Просит всех назваться по имени.", Vector3(39.9, 0.83, -13.4), 0.2]
var _rng := RandomNumberGenerator.new()


func build(world: Node3D) -> void:
	_w = world
	_rng.seed = 7
	_living()
	_boiler()
	_garage()
	_lab()
	_workshop()
	_depot()
	_pumphouse()
	_hall()
	_tower()
	_yard()
	_loose()
	_works()
	_w.base_y = KNOLL.y
	_booth()
	_works_booth()
	var th: Node = _w.main.things
	th.add_door(BOOTH_DOOR[0], BOOTH_DOOR[1], BOOTH_DOOR[2], BOOTH_DOOR[3], BOOTH_DOOR[4], BOOTH_DOOR[5], 0.25)
	th.add_note(NOTE_BOOTH[0], NOTE_BOOTH[1], NOTE_BOOTH[2], NOTE_BOOTH[3])
	for k in [["mug", Vector3(39.8, 0.83, -10.2)], ["book", Vector3(39.9, 0.83, -9.8)], ["stool", Vector3(38.9, 0.05, -12.4)], ["bottle", Vector3(33.2, 0.05, -14.9)]]:
		th.add_item(k[0], k[1], 0.4)
	_w.base_y = 0.0


## Двери и всё, что можно взять в руки.
func _loose() -> void:
	var th: Node = _w.main.things
	for d in DOORS:
		th.add_door(d[0], d[1], d[2], d[3], d[4], d[5], d[6])
	for n in NOTES + NOTES_MORE:
		th.add_note(n[0], n[1], n[2], n[3])
	for n in TAPES:
		th.add_note(n[0], n[1], n[3], n[4], n[2])
	var put := [["fuel", Vector3(-12.2, 0.12, -1.2)], ["fuel", Vector3(25.2, 0.12, 33.0)], ["fuel", Vector3(24.7, 0.12, 33.1)], ["crank", Vector3(-25.0, 0.93, 18.85)], ["battery", Vector3(-35.2, 0.06, -23.2)], ["fuse", Vector3(-38.0, 0.96, -21.95)], ["fuse", Vector3(-39.0, 0.93, -42.45)], ["fuse", Vector3(-12.3, 0.88, 44.7)], ["fuse", Vector3(-20.3, 0.98, 25.0)], ["reel", Vector3(-39.9, 0.88, -48.5)], ["wrench", Vector3(30.8, 0.05, 23.6)], ["wrench", Vector3(-6.0, 0.06, -30.0)], ["helmet", Vector3(-39.6, 0.63, 6.4)], ["helmet", Vector3(5.6, 0.06, -31.6)], ["helmet", Vector3(-31.6, 0.8, 19.7)], ["bucket", Vector3(-42.8, 0.05, 1.6)], ["bucket", Vector3(-36.0, 0.05, 2.4)], ["bucket", Vector3(28.6, 0.05, 23.8)], ["box", Vector3(-42.6, 0.05, 25.2)], ["box", Vector3(41.0, 0.05, 23.4)], ["box", Vector3(-15.0, 0.06, -29.5)],
		["pot", Vector3(-41.4, 1.12, 34.6)], ["pot", Vector3(-39.0, 1.12, 34.6)], ["book", Vector3(-31.6, 0.79, 18.1)], ["book", Vector3(-30.7, 0.54, 16.2)], ["brick", Vector3(26.0, 0.1, 21.6)], ["brick", Vector3(25.7, 0.1, 21.9)], ["brick", Vector3(-28.6, 0.1, 27.6)], ["brick", Vector3(-28.9, 0.1, 27.2)], ["brick", Vector3(9.6, 0.1, 26.8)], ["stool", Vector3(-32.9, 0.04, 18.6)], ["stool", Vector3(-41.0, 0.04, 21.6)], ["stool", Vector3(-10.4, 0.05, 45.2)]]
	for x in [-41.6, -37.4, -33.4]:
		for z in [27.4, 31.0]:
			if x != -37.4 or z != 31.0:
				put.append(["mug", Vector3(x - 0.5, 0.81, z + 0.2)])
				put.append(["mug" if z > 30.0 else "bottle", Vector3(x + 0.6, 0.81, z - 0.25)])
	for p in [Vector3(-43.2, 0.04, 8.4), Vector3(-43.3, 0.04, 8.8), Vector3(-39.4, 0.04, 22.6), Vector3(-33.0, 0.04, 6.0), Vector3(-10.0, 0.05, 44.6), Vector3(32.0, 0.05, 13.2), Vector3(12.2, 0.06, -28.0)]:
		put.append(["bottle", p])
	for k in put:
		th.add_item(k[0], k[1], k[1].x * 3.0)


static func is_reserved(p: Vector3) -> bool:
	return YARD.grow(-1.0).has_point(Vector2(p.x, p.z)) or absf(p.x) < 5.0 and p.z > 0.0


static func place_at(p: Vector3) -> String:
	for n: String in PLACES:
		if PLACES[n].grow(0.15).has_point(Vector2(p.x, p.z)):
			return n
	return "Двор станции" if YARD.has_point(Vector2(p.x, p.z)) else "Лес"


# --- Стены любой высоты ---------------------------------------------------

## holes: [от, до, низ, верх] вдоль стены. Окна получают переплёт и битые стёкла.
func _facade(from: Vector2, long: float, along_x: bool, tall: float, skin: String, holes := [], thick := 0.3, low := 0.0) -> void:
	var cuts := [0.0, long]
	for h in holes:
		cuts.append(clampf(h[0], 0.0, long))
		cuts.append(clampf(h[1], 0.0, long))
	cuts.sort()
	# Соседние полосы с одинаковыми дырами склеиваем, чтобы коробок было меньше
	var runs := []
	for i in cuts.size() - 1:
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a < 0.01:
			continue
		var here := holes.filter(func(h): return h[0] <= a + 0.005 and h[1] >= b - 0.005)
		here.sort_custom(func(p, q): return p[2] < q[2])
		var spans := []
		var y := low
		for h in here:
			if h[2] > y + 0.01:
				spans.append([y, h[2]])
			y = maxf(y, h[3])
		if y < tall - 0.01:
			spans.append([y, tall])
		if runs.size() and str(runs[-1][2]) == str(spans):
			runs[-1][1] = b
		else:
			runs.append([a, b, spans])
	for r in runs:
		for s in r[2]:
			var m: float = (r[0] + r[1]) / 2.0
			var size := Vector3(r[1] - r[0], s[1] - s[0], thick) if along_x else Vector3(thick, s[1] - s[0], r[1] - r[0])
			_box(size, Vector3(from.x + (m if along_x else 0.0), (s[0] + s[1]) / 2.0, from.y + (0.0 if along_x else m)), skin)
	for h in holes:
		if h.size() > 4:
			continue                                  # дверь или ворота
		_sash(from, along_x, h, thick)


func _sash(from: Vector2, along_x: bool, h: Array, thick: float) -> void:
	var w: float = h[1] - h[0]
	var tall: float = h[3] - h[2]
	var nx := maxi(1, roundi(w / 0.85))
	var ny := maxi(1, roundi(tall / 0.95))
	var parts := [[Vector3(w + 0.3, 0.09, thick + 0.22), Vector3(0, -0.02, 0), "slab"], [Vector3(w, 0.07, 0.09), Vector3(0, tall - 0.03, 0), "iron"], [Vector3(w, 0.07, 0.09), Vector3(0, 0.05, 0), "iron"]]
	for i in nx + 1:
		parts.append([Vector3(0.05, tall, 0.07), Vector3(-w / 2.0 + w * i / nx, tall / 2.0, 0), "iron"])
	for i in range(1, ny):
		parts.append([Vector3(w, 0.04, 0.06), Vector3(0, tall * i / ny, 0), "iron"])
	var kind := _rng.randi() % 4
	var seedy := RandomNumberGenerator.new()
	seedy.seed = kind * 31 + nx * 7 + ny
	for x in nx:
		for y in ny:
			var luck := seedy.randf()
			if luck < 0.55:
				parts.append([Vector3(w / nx - 0.05, tall / ny - 0.05, 0.012), Vector3(-w / 2.0 + w * (x + 0.5) / nx, tall * (y + 0.5) / ny, 0), "pane"])
			elif luck < 0.68:                     # забито фанерой
				parts.append([Vector3(w / nx, tall / ny, 0.03), Vector3(-w / 2.0 + w * (x + 0.5) / nx, tall * (y + 0.5) / ny, 0.05), "boards", Vector3(0, 0, seedy.randf_range(-0.06, 0.06))])
	var m: float = (h[0] + h[1]) / 2.0
	_put("sash%.1f_%.1f_%d_%.1f" % [w, tall, kind, thick], parts, Vector3(from.x + (m if along_x else 0.0), h[2], from.y + (0.0 if along_x else m)), 0.0 if along_x else PI / 2.0)


## Четыре стены разом. holes: по сторонам n, s, w, e.
func _walls(r: Rect2, tall: float, skin: String, holes := {}, thick := 0.3) -> void:
	_facade(r.position, r.size.x, true, tall, skin, holes.get("n", []), thick)
	_facade(Vector2(r.position.x, r.end.y), r.size.x, true, tall, skin, holes.get("s", []), thick)
	_facade(r.position, r.size.y, false, tall, skin, holes.get("w", []), thick)
	_facade(Vector2(r.end.x, r.position.y), r.size.y, false, tall, skin, holes.get("e", []), thick)


static func _gap(at: float, wide := 1.7, tall := 2.95) -> Array:
	return [at - wide / 2.0, at + wide / 2.0, 0.0, tall, "door"]


func _rows(from: float, to: float, step: float, wide: float, low: float, high: float) -> Array:
	var out := []
	var at := from + step / 2.0
	while at < to:
		out.append([at - wide / 2.0, at + wide / 2.0, low, high])
		at += step
	return out


func _tube(a: Vector3, b: Vector3, r: float, skin := "iron", solid := false) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	c.radial_segments = clampi(int(8 + r * 14.0), 8, 48)
	c.rings = 0
	var d := (b - a).normalized()
	var node := _show(c, (a + b) / 2.0, Basis(Quaternion(Vector3.UP, d)) if absf(d.y) < 0.999 else Basis.IDENTITY, skin)
	node.visibility_range_end = 0.0 if r > 0.3 else SEEN
	if not solid and r > 0.02 and minf(a.y, b.y) < 1.6 and r < 0.3:
		_w.solidify(node, false, false)
	if solid:
		_pillar((a + b) / 2.0, r, a.distance_to(b))


func _pillar(at: Vector3, r: float, tall: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = r
	cs.height = tall
	shape.shape = cs
	body.add_child(shape)
	_w.add_child(body)
	body.position = at + Vector3.UP * _w.base_y
	_w.nav.block_circle(Vector2(at.x, at.z), r)


func _beam(a: Vector3, b: Vector3, thick: float, skin := "iron") -> void:
	var box := BoxMesh.new()
	box.size = Vector3(thick, a.distance_to(b), thick)
	var node := _show(box, (a + b) / 2.0, Basis(Quaternion(Vector3.UP, (b - a).normalized())), skin)
	node.visibility_range_end = 0.0
	if minf(a.y, b.y) < 2.0 and thick > 0.03:              # нижние концы балок твёрдые
		_w.solidify(node, false, false)
		var foot := a if a.y < b.y else b
		_w.nav.block_circle(Vector2(foot.x, foot.z), thick)


## На станции всё, что рисуем, ещё и твёрдое.
func _put(id: String, parts: Array, pos: Vector3, turn := 0.0) -> MeshInstance3D:
	var m := super._put(id, parts, pos, turn)
	_w.solidify(m, true, not id.begins_with("sash") and not id.begins_with("board"))
	return m


## Модель прибора или вещи из blender/make_items.py, лицом к +Z.
func _model(kind: String, pos: Vector3, turn := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Things.model(kind)
	_w.add_child(m)
	m.position = pos + Vector3.UP * _w.base_y
	m.rotation.y = turn
	m.visibility_range_end = 48.0
	if not kind in ["coat", "knife", "jar"]:
		_w.solidify(m, kind == "bench")                 # верстак по форме: с него берут вещи
	return m


func _lamp(pos: Vector3) -> void:
	lamps.append(pos + Vector3.UP * _w.base_y)
	_put("shade", [[Vector3(0.26, 0.12, 0.06), Vector3(0, 0.12, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.02, 0.4, 0.02), Vector3(0, 0.36, 0), "black"]], pos)


## Мусор вдоль стен: бумаги, ящики, бутылки, обломки. Не мешает ходить.
func _litter(r: Rect2, count: int, y := 0.0) -> void:
	for i in count:
		var side := _rng.randi() % 4
		var k := _rng.randf_range(0.05, 0.95)
		var in_ := _rng.randf_range(0.25, 0.8)
		var p: Vector2 = [Vector2(lerpf(r.position.x, r.end.x, k), r.position.y + in_), Vector2(lerpf(r.position.x, r.end.x, k), r.end.y - in_), Vector2(r.position.x + in_, lerpf(r.position.y, r.end.y, k)), Vector2(r.end.x - in_, lerpf(r.position.y, r.end.y, k))][side]
		var at := Vector3(p.x, y, p.y)
		var turn := _rng.randf() * TAU
		var what := _rng.randi() % 7
		if what > 4 and _in_the_way(p):               # ящик в проходе не ставим
			what = what % 3
		match what:
			0, 1, 2:
				_put("papers%d" % (i % 3), [[Vector3(0.21, 0.004, 0.3), Vector3(0, 0.004, 0), "paper"], [Vector3(0.21, 0.004, 0.3), Vector3(0.25, 0.007, 0.1 + 0.05 * (i % 3)), "paper", Vector3(0, 0.6 + i % 3, 0)], [Vector3(0.21, 0.004, 0.3), Vector3(-0.12, 0.01, 0.28), "paper", Vector3(0, -0.5, 0)]], at, turn)
			3:
				_put("bottles", [[Vector3(0.04, 0.24, 0.035), Vector3(0, 0.12, 0), "pane", Vector3.ZERO, "o"], [Vector3(0.04, 0.24, 0.035), Vector3(0.16, 0.04, 0.05), "pane", Vector3(PI / 2, 0.5, 0), "o"], [Vector3(0.05, 0.11, 0.05), Vector3(-0.12, 0.055, 0.1), "tin", Vector3.ZERO, "o"]], at, turn)
			4:
				_put("bits", [[Vector3(0.09, 0.05, 1.1), Vector3(0, 0.03, 0), "boards"], [Vector3(0.08, 0.05, 0.7), Vector3(0.2, 0.05, 0.1), "boards", Vector3(0, 0.8, 0.1)], [Vector3(0.24, 0.1, 0.15), Vector3(-0.3, 0.05, 0.2), "masonry", Vector3(0, 0.4, 0)]], at, turn)
			5:
				_put("crate", [[Vector3(0.55, 0.42, 0.42), Vector3(0, 0.21, 0), "boards"], [Vector3(0.58, 0.05, 0.45), Vector3(0.08, 0.44, 0.03), "boards", Vector3(0, 0.25, 0)]], at, turn)
			6:
				_put("bucket", [[Vector3(0.12, 0.28, 0.16), Vector3(0, 0.14, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.1, 0.5, 0.1), Vector3(0.35, 0.1, 0), "black", Vector3(0, 0.4, PI / 2), "o"]], at, turn)


## Рядом дверь или место, где что-то делают.
func _in_the_way(p: Vector2) -> bool:
	for d in DOORS + [BOOTH_DOOR]:
		var mid: Vector3 = d[0] + Vector3.RIGHT.rotated(Vector3.UP, d[1]) * d[3] / 2.0
		if p.distance_to(Vector2(mid.x, mid.z)) < d[3] + 0.6:
			return true
	return spots.values().any(func(q): return p.distance_to(Vector2(q.x, q.z)) < 2.0)


func _radiator(p: Vector3, turn: float) -> void:
	var parts := [[Vector3(1.3, 0.05, 0.05), Vector3(0, 0.16, 0), "iron"], [Vector3(1.3, 0.05, 0.05), Vector3(0, 0.72, 0), "iron"]]
	for i in 9:
		parts.append([Vector3(0.09, 0.62, 0.13), Vector3(-0.56 + i * 0.14, 0.44, 0), "paint"])
	_put("radiator", parts, p, turn)


func _poster(text: String, pos: Vector3, turn: float, wide := 1.5, size := 34) -> void:
	_put("board%.1f" % wide, [[Vector3(wide, wide * 0.42, 0.03), Vector3.ZERO, "van"], [Vector3(wide - 0.06, wide * 0.42 - 0.06, 0.034), Vector3.ZERO, "paper"]], pos, turn)
	var l := Label3D.new()
	l.text = text
	l.shaded = true
	l.font_size = size
	l.pixel_size = 0.0046
	l.outline_size = 0
	l.modulate = Color(0.32, 0.05, 0.04)
	l.visibility_range_end = 24.0
	_w.add_child(l)
	l.position = pos + Vector3.BACK.rotated(Vector3.UP, turn) * 0.024 + Vector3.UP * _w.base_y
	l.rotation.y = turn


# --- Жилой корпус: 14 на 44 метра, два этажа ------------------------------

func _living() -> void:
	const TOP := 7.6
	var all := Rect2(-44, -6, 14, 44)
	var up := func(from: float, to: float) -> Array: return _rows(from, to, 3.67, 1.7, 4.6, 6.6)
	_walls(all, TOP, "brick", {
		"n": [_gap(7.0)] + up.call(0.0, 14.0), "s": _rows(0, 14, 4.67, 2.2, 1.0, 2.6) + up.call(0.0, 14.0),
		"w": _rows(0, 44, 5.5, 1.8, 1.1, 2.5) + up.call(0.0, 44.0), "e": [_gap(37.0, 2.0)] + _rows(0, 30, 5.0, 1.6, 1.2, 2.5) + _rows(40, 44, 4.0, 1.8, 1.0, 2.6) + up.call(0.0, 44.0)}, 0.4)
	_box(Vector3(14, 0.04, 44), Vector3(-37, 0.02, 16), "tile", false)
	_floor(Rect2(-44, -6, 14, 44), 0.04)
	_box(Vector3(13.6, 0.3, 43.6), Vector3(-37, 3.45, 16), "slab")
	_box(Vector3(15.0, 0.35, 45.0), Vector3(-37, TOP + 0.17, 16), "slab")
	for z in [-6.35, 38.35]:                          # парапет
		_box(Vector3(15.0, 0.7, 0.3), Vector3(-37, TOP + 0.6, z), "concrete", false)
	for x in [-44.35, -29.65]:
		_box(Vector3(0.3, 0.7, 45.0), Vector3(x, TOP + 0.6, 16), "concrete", false)
	for z in [-4.0, 7.0, 18.0, 29.0]:                 # водосток, вентиляция на крыше
		_tube(Vector3(-29.55, 0.2, z + 3.7), Vector3(-29.55, TOP, z + 3.7), 0.07)
		_box(Vector3(1.4, 1.1, 1.4), Vector3(-37, TOP + 0.9, z + 3.0), "corr", false)
	# Внутренние стены
	_facade(Vector2(-38.6, -6), 30.0, false, 3.3, "plaster", [_gap(4.0), _gap(16.0)], 0.2)
	_facade(Vector2(-35.4, -6), 30.0, false, 3.3, "plaster", [_gap(5.0), _gap(14.5), _gap(25.0)], 0.2)
	_facade(Vector2(-44, 24), 14.0, true, 3.3, "plaster", [_gap(7.0, 2.2)], 0.2)
	_facade(Vector2(-44, 4), 5.4, true, 3.3, "tile", [], 0.2)
	for z in [4.0, 14.0]:
		_facade(Vector2(-35.4, z), 5.4, true, 3.3, "plaster", [], 0.2)
	# Склад заперт, внутри стучат
	_store()
	spots["store"] = Vector3(-35.6, 1.4, -1.0)
	_sign_in("Склад", Vector3(-35.54, 2.2, 1.0), -PI / 2.0)
	_sign_in("Душевая", Vector3(-38.46, 2.2, -0.2), PI / 2.0)
	_sign_in("Спальня", Vector3(-38.46, 2.2, 11.8), PI / 2.0)
	_sign_in("Медпункт", Vector3(-35.54, 2.2, 10.2), -PI / 2.0)
	_sign_in("Кабинет", Vector3(-35.54, 2.2, 20.7), -PI / 2.0)
	_sign("Жилой корпус", Vector3(-29.7, 3.35, 34.4), PI / 2.0)
	# Коридор: трубы под потолком, линолеум кончился, лампы, плакаты
	for i in 3:
		_tube(Vector3(-38.35 + i * 0.17, 3.05 - i * 0.03, -5.8), Vector3(-38.35 + i * 0.17, 3.05 - i * 0.03, 23.8), 0.06, ["iron", "paint", "iron"][i])
	for z in [-2.0, 5.0, 12.0, 19.0]:
		_lamp(Vector3(-37, 2.85, z))
	_poster("НЕ ШУМЕТЬ\nОТДЫХАЕТ СМЕНА", Vector3(-35.53, 1.9, 6.0), -PI / 2.0)
	_poster("14 ЧЕЛОВЕК СПУСТИЛОСЬ\n14 ПОДНЯЛОСЬ", Vector3(-38.47, 1.9, 5.8), PI / 2.0, 1.8, 30)
	_put("wheelchair", [[Vector3(0.5, 0.06, 0.5), Vector3(0, 0.5, 0), "black"], [Vector3(0.5, 0.5, 0.05), Vector3(0, 0.8, 0.26), "black", Vector3(0.15, 0, 0)], [Vector3(0.3, 0.04, 0.3), Vector3(0.3, 0.3, 0.05), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(0.3, 0.04, 0.3), Vector3(-0.3, 0.3, 0.05), "iron", Vector3(0, 0, PI / 2), "o"]], Vector3(-36.2, 0, -3.6), 0.7)
	_litter(Rect2(-38.6, -6, 3.2, 30), 26)
	_canteen()
	_bunks()
	_small_rooms()


# --- Щит, склад, гараж, лаборатория ---------------------------------------------

var knives: Array[MeshInstance3D] = []      # рубильники на щите
var lamps_of: Array[Label3D] = []


func _breaker() -> void:
	var at := Vector3(38.2, 1.45, 24.72)
	_model("breaker", at, PI)
	knives.clear()
	for i in 6:
		var x := -0.575 + i * 0.23
		var k := _model("knife", at + Vector3(-x, -0.10, -0.045), PI)
		k.rotation.x = -1.15
		knives.append(k)
		var l := Label3D.new()
		l.text = str(i + 1)
		l.font_size = 48
		l.pixel_size = 0.0016
		l.modulate = Color(0.05, 0.04, 0.03)
		l.outline_size = 0
		l.shaded = true
		_w.add_child(l)
		l.position = at + Vector3(-x, -0.27, -0.020)
		l.rotation.y = PI
	spots["breaker"] = Vector3(38.2, 1.3, 24.3)


## Здесь кто-то жил: лежанка, банки, свечи.
func _store() -> void:
	var r: Rect2 = PLACES["Склад"]
	for z in [-4.9, 2.9]:
		_put("rack2", [[Vector3(2.4, 0.05, 0.6), Vector3(0, 0.35, 0), "boards"], [Vector3(2.4, 0.05, 0.6), Vector3(0, 1.05, 0), "boards"], [Vector3(2.4, 0.05, 0.6), Vector3(0, 1.75, 0), "boards"], [Vector3(0.06, 2.1, 0.06), Vector3(-1.17, 1.05, 0.27), "iron"], [Vector3(0.06, 2.1, 0.06), Vector3(1.17, 1.05, 0.27), "iron"], [Vector3(0.06, 2.1, 0.06), Vector3(-1.17, 1.05, -0.27), "iron"], [Vector3(0.06, 2.1, 0.06), Vector3(1.17, 1.05, -0.27), "iron"],
			[Vector3(0.5, 0.34, 0.4), Vector3(-0.8, 0.55, 0), "boards"], [Vector3(0.4, 0.28, 0.4), Vector3(0.1, 1.22, 0.02), "paper"], [Vector3(0.5, 0.4, 0.42), Vector3(0.75, 1.28, 0), "boards"], [Vector3(0.13, 0.3, 0.13), Vector3(-0.5, 1.92, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.13, 0.3, 0.13), Vector3(-0.15, 1.92, 0.05), "tin", Vector3.ZERO, "o"], [Vector3(0.13, 0.3, 0.13), Vector3(0.9, 0.53, 0), "red", Vector3.ZERO, "o"]], Vector3(-32.6, 0, z), 0.0 if z < 0.0 else PI)
		_box(Vector3(2.4, 2.0, 0.6), Vector3(-32.6, 1.0, z), HIDDEN)
	_put("cot", [[Vector3(0.9, 0.14, 1.9), Vector3(0, 0.09, 0), SHEET], [Vector3(0.92, 0.08, 1.2), Vector3(0.02, 0.17, 0.25), "blanket", Vector3(0, 0.05, 0)], [Vector3(0.5, 0.12, 0.32), Vector3(0, 0.2, -0.72), "wool", Vector3(0.1, 0.2, 0)]], Vector3(-30.9, 0, -2.4), 0.1)
	for i in 9:
		_put("can%d" % (i % 2), [[Vector3(0.045, 0.11, 0.045), Vector3(0, 0.055, 0), "tin", Vector3(0, 0, 0.0 if i % 2 else 1.5), "o"]], Vector3(-31.6 + sin(i * 2.3) * 0.5, 0.0 if i % 2 else 0.03, -0.9 + cos(i * 1.7) * 0.6), i)
	_poster("НЕ ОТКРЫВАТЬ\nСЕБЕ", Vector3(-30.12, 1.7, 0.4), -PI / 2.0, 1.2, 34)
	_lamp(Vector3(-32.7, 2.9, -1.0))
	_litter(r, 10)


func _garage() -> void:
	var r: Rect2 = PLACES["Гараж"]
	_walls(r, 4.6, "brick", {"e": [_gap(5.5, 4.2, 3.6)], "s": _rows(0, 14, 4.6, 2.0, 2.0, 3.6), "w": _rows(0, 11, 3.6, 1.8, 2.0, 3.6)}, 0.35)
	var c := r.get_center()
	_box(Vector3(r.size.x, 0.05, r.size.y), Vector3(c.x, 0.025, c.y), "slab", false)
	_floor(r, 0.05)
	_roof_metal(r, 4.6)
	for s in [-1.0, 1.0]:                             # створки ворот распахнуты
		_box(Vector3(2.0, 3.5, 0.09), Vector3(r.end.x + 1.1, 1.75, r.position.y + 5.5 + s * 2.2), "paint")
	_sign("Гараж", Vector3(r.end.x + 0.25, 4.1, r.position.y + 5.5), PI / 2.0)
	# Разобранная машина спасателей, такая же, как ваша
	var car: Node3D = _w._build_van()
	_w.add_child(car)
	car.position = Vector3(-38.4, 0.28, -26.4)
	car.rotation = Vector3(0, PI / 2.0 + 0.06, 0.03)
	_w.solidify(car.get_child(0))
	_w.nav.block_rect(Rect2(-42.6, -27.6, 7.6, 2.4))
	for p in [Vector3(-43.6, 0.10, -30.4), Vector3(-43.6, 0.30, -30.4), Vector3(-43.5, 0.50, -30.5), Vector3(-42.6, 0.10, -30.9)]:
		_model("tyre", p, p.x)
	_box(Vector3(0.8, 0.7, 0.8), Vector3(-43.6, 0.35, -30.4), HIDDEN)
	_model("bench", Vector3(-41.2, 0, -30.9))
	_model("bench", Vector3(-38.4, 0, -21.9), PI)
	for p in [Vector3(-41.2, 0.45, -30.9), Vector3(-38.4, 0.45, -21.9)]:
		_box(Vector3(2.2, 0.9, 0.75), p, HIDDEN)
	_put("chain", [[Vector3(0.02, 2.2, 0.02), Vector3(0, 3.4, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.12, 0.3, 0.12), Vector3(0, 2.2, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.04, 0.3, 0.04), Vector3(0.05, 1.95, 0), "tin", Vector3(0, 0, 0.5), "o"]], Vector3(-34.6, 0, -28.6))
	_poster("УЕХАВШИХ МАШИН: 0", Vector3(r.position.x + 0.24, 2.2, -23.4), PI / 2.0, 1.6, 34)
	_lamp(Vector3(-34.2, 3.6, -26.5))
	_lamp(Vector3(-42.0, 3.6, -26.0))
	_lamp(Vector3(r.end.x + 0.9, 3.9, -26.5))
	_litter(r, 22)


func _lab() -> void:
	var r: Rect2 = PLACES["Лаборатория"]
	_walls(r, 3.6, "brick", {"e": [_gap(5.5)] + [[1.0, 3.2, 1.1, 2.6], [8.0, 10.2, 1.1, 2.6]], "s": _rows(0, 13, 4.3, 2.0, 1.1, 2.6), "n": _rows(0, 13, 4.3, 2.0, 1.1, 2.6)}, 0.3)
	var c := r.get_center()
	_box(Vector3(r.size.x, 0.05, r.size.y), Vector3(c.x, 0.025, c.y), "tile", false)
	_floor(r, 0.05)
	_box(Vector3(r.size.x + 0.8, 0.3, r.size.y + 0.8), Vector3(c.x, 3.75, c.y), "slab")
	_sign("Лаборатория", Vector3(r.end.x + 0.2, 3.2, r.position.y + 5.5), PI / 2.0)
	for t in [Vector3(-39.6, 0, -48.6), Vector3(-36.0, 0, -48.6), Vector3(-39.6, 0, -42.6)]:
		_put("labtable", [[Vector3(2.6, 0.06, 0.9), Vector3(0, 0.82, 0), "tin"], [Vector3(2.4, 0.5, 0.8), Vector3(0, 0.52, 0), "paint"], [Vector3(2.3, 0.28, 0.7), Vector3(0, 0.14, 0), "black"]], t)
		_box(Vector3(2.6, 0.85, 0.9), t + Vector3.UP * 0.42, HIDDEN)
	for i in 14:
		_model("jar", Vector3(-40.7 + (i % 7) * 0.24, 0.85, -42.85 + (i / 7) * 0.28 + sin(i * 3.0) * 0.03), i)
	for i in 26:                                      # полки с плёнками до потолка
		_model("reelbox", Vector3(-44.5, 0.55 + (i / 9) * 0.62, -49.6 + (i % 9) * 0.30), PI / 2.0 + sin(i * 2.1) * 0.12)
	_put("tapeshelf", [[Vector3(0.34, 0.03, 3.0), Vector3(0, 0.52, 0), "boards"], [Vector3(0.34, 0.03, 3.0), Vector3(0, 1.14, 0), "boards"], [Vector3(0.34, 0.03, 3.0), Vector3(0, 1.76, 0), "boards"], [Vector3(0.34, 0.03, 3.0), Vector3(0, 2.38, 0), "boards"], [Vector3(0.34, 2.4, 0.03), Vector3(0, 1.2, 1.5), "boards"], [Vector3(0.34, 2.4, 0.03), Vector3(0, 1.2, -1.5), "boards"]], Vector3(-44.55, 0, -48.4))
	_put("exam", [[Vector3(0.7, 0.12, 1.9), Vector3(0, 0.72, 0), "seat"], [Vector3(0.6, 0.10, 0.6), Vector3(0, 0.95, -0.78), "seat", Vector3(0.6, 0, 0)], [Vector3(0.5, 0.6, 0.8), Vector3(0, 0.36, 0), "tin"], [Vector3(0.72, 0.05, 0.07), Vector3(0, 0.80, 0.1), "cover"], [Vector3(0.72, 0.05, 0.07), Vector3(0, 0.80, 0.6), "cover"]], Vector3(-34.6, 0, -43.0), 0.3)
	_box(Vector3(0.9, 0.8, 1.9), Vector3(-34.6, 0.4, -43.0), HIDDEN)
	_model("deck", Vector3(-36.0, 1.02, -48.25), 0.1)
	_poster("НЕ РАЗГОВАРИВАТЬ\nРЯДОМ С ВОДОЙ", Vector3(-38.0, 2.2, r.position.y + 0.18), 0.0, 1.8, 30)
	_lamp(Vector3(-41.0, 2.9, -45.5))
	_lamp(Vector3(-35.2, 2.9, -45.5))
	_lamp(Vector3(r.end.x + 0.9, 3.1, -45.5))
	_litter(r, 14)
	# Водонапорная башня
	var t := Vector3(28, 0, -40)
	for i in 4:
		var a := i * PI / 2.0 + PI / 4.0
		_beam(t + Vector3(cos(a) * 2.6, 0, sin(a) * 2.6), t + Vector3(cos(a) * 1.7, 13.0, sin(a) * 1.7), 0.24)
		var b := a + PI / 2.0
		for y in [4.0, 8.5]:
			var w := lerpf(2.6, 1.7, y / 13.0)
			_beam(t + Vector3(cos(a) * w, y, sin(a) * w), t + Vector3(cos(b) * w, y, sin(b) * w), 0.12)
	var tank := CylinderMesh.new()
	tank.top_radius = 2.7
	tank.bottom_radius = 2.5
	tank.height = 4.6
	var node := _show(tank, t + Vector3.UP * 15.3, Basis.IDENTITY, "rust")
	node.visibility_range_end = 0.0
	_put("tankcap", [[Vector3(2.9, 1.2, 0.2), Vector3(0, 18.2, 0), "rust", Vector3.ZERO, "o"]], t).visibility_range_end = 0.0
	_pillar(t + Vector3.UP * 2.0, 2.4, 4.0)


## Толстый пол под зданием: тонкая вещь сквозь него не провалится.
func _floor(r: Rect2, top: float) -> void:
	var c := r.get_center()
	_box(Vector3(r.size.x, 1.0, r.size.y), Vector3(c.x, top - 0.5, c.y), HIDDEN)


func _sign_in(text: String, pos: Vector3, turn: float) -> void:
	_sign(text, pos, turn, 1.3)


func _canteen() -> void:
	var r: Rect2 = PLACES["Столовая"]
	for x in [-41.6, -37.4, -33.4]:
		for z in [27.4, 31.0]:
			_table(Vector3(x, 0, z))
			for s in [-1.05, 1.05]:
				_bench(Vector3(x, 0, z + s), 2.2, 0.0)
	_box(Vector3(9.0, 1.05, 0.8), Vector3(-39.2, 0.52, 34.6), "tile")                              # раздача
	_box(Vector3(9.1, 0.06, 0.95), Vector3(-39.2, 1.08, 34.6), "tin", false)
	for x in [-42.4, -40.6, -38.0]:                   # плиты с кастрюлями
		_box(Vector3(1.5, 0.95, 0.9), Vector3(x, 0.47, 37.2), "iron")
		_put("pot", [[Vector3(0.24, 0.34, 0.26), Vector3(0, 0.17, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.28, 0.03, 0.28), Vector3(0.02, 0.355, 0), "tin", Vector3(0.05, 0, 0), "o"], [Vector3(0.17, 0.2, 0.18), Vector3(0.5, 0.1, 0.1), "tin", Vector3.ZERO, "o"]], Vector3(x - 0.2, 0.95, 37.2))
	_box(Vector3(3.4, 0.5, 1.2), Vector3(-40.4, 2.7, 37.2), "corr", false)                         # вытяжка
	for z in [26.0, 29.4]:
		_radiator(Vector3(-43.7, 0, z), PI / 2.0)
	var p := Vector3(-37.4, 0.8, 31.0)
	_put("tea", [[Vector3(0.1, 0.17, 0.075), Vector3(0, 0.085, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.018, 0.16, 0.014), Vector3(0.0, 0.1, -0.14), "tin", Vector3(-0.8, 0, 0), "o"], [Vector3(0.14, 0.018, 0.018), Vector3(0, 0.24, 0), "black"], [Vector3(0.03, 0.03, 0.01), Vector3(0, 0.185, 0), "black", Vector3.ZERO, "o"],
		[Vector3(0.036, 0.085, 0.042), Vector3(0.3, 0.043, 0.12), "tin", Vector3.ZERO, "o"], [Vector3(0.036, 0.085, 0.042), Vector3(-0.33, 0.043, -0.1), "tin", Vector3.ZERO, "o"], [Vector3(0.1, 0.02, 0.12), Vector3(-0.6, 0.01, 0.2), "paper", Vector3.ZERO, "o"]], p)
	_put("radio", [[Vector3(0.36, 0.22, 0.13), Vector3(0, 0.11, 0), "boards"], [Vector3(0.2, 0.14, 0.02), Vector3(-0.06, 0.11, 0.07), "black"], [Vector3(0.022, 0.03, 0.022), Vector3(0.12, 0.07, 0.075), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.022, 0.03, 0.022), Vector3(0.12, 0.14, 0.075), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.004, 0.45, 0.004), Vector3(0.14, 0.4, -0.04), "tin", Vector3(0, 0, -0.3), "o"]], Vector3(-36.2, 1.12, 34.6))
	spots["tea"] = p
	spots["music"] = Vector3(-36.2, 1.2, 34.6)
	closet = _model("locker", Vector3(-30.55, 0, 35.2), -PI / 2.0)
	_box(Vector3(0.5, 1.9, 0.64), Vector3(-30.55, 0.95, 35.2), HIDDEN)
	spots["closet"] = Vector3(-30.9, 1.2, 35.2)
	_lamp(Vector3(-41.0, 2.9, 29.4))
	_lamp(Vector3(-33.6, 2.9, 29.4))
	_lamp(Vector3(-28.9, 3.1, 31.0))
	_poster("ХЛЕБ БЕРЕГИ", Vector3(-43.74, 2.05, 31.6), PI / 2.0, 1.4)
	_litter(r, 16)


func _bunks() -> void:
	for i in 7:
		var p := Vector3(-43.1 + 0.15, 0, 5.5 + i * 2.65)
		_bed_at(p + Vector3(0.35, 0, 0), PI / 2.0)
		beds.append(p + Vector3(0.35, 0.58, 0))
		_put("upper", [[Vector3(1.98, 0.05, 0.95), Vector3(0, 1.55, 0), "iron"], [Vector3(1.92, 0.15, 0.9), Vector3(0, 1.65, 0), SHEET], [Vector3(1.25, 0.1, 0.93), Vector3(-0.3, 1.71, 0), "blanket"],
			[Vector3(0.03, 1.9, 0.03), Vector3(0.98, 0.95, 0.45), "iron", Vector3.ZERO, "o"], [Vector3(0.03, 1.9, 0.03), Vector3(0.98, 0.95, -0.45), "iron", Vector3.ZERO, "o"], [Vector3(0.03, 1.9, 0.03), Vector3(-0.98, 0.95, 0.45), "iron", Vector3.ZERO, "o"], [Vector3(0.03, 1.9, 0.03), Vector3(-0.98, 0.95, -0.45), "iron", Vector3.ZERO, "o"]], p + Vector3(0.35, 0, 0))
		_put("locker", [[Vector3(0.5, 0.6, 0.45), Vector3(0, 0.3, 0), "boards"], [Vector3(0.52, 0.03, 0.47), Vector3(0, 0.615, 0), "boards"], [Vector3(0.44, 0.24, 0.02), Vector3(0, 0.42, 0.235), "paint"]], p + Vector3(1.75, 0, 0.75), PI / 2.0)
	_box(Vector3(0.12, 0.12, 4.2), Vector3(-38.85, 1.95, 19.6), "boards", false)
	for i in 14:                                      # куртки у входа, вдоль коридорной стены
		var at := Vector3(-38.84, 1.88, 17.4 + i * 0.32)
		var coat := _model("coat", at, -PI / 2.0 + 0.72 + sin(i * 1.9) * 0.16)      # висят вполоборота, внахлёст
		coat.scale = Vector3(0.94 + 0.08 * sin(i * 3.1), 0.95 + 0.07 * sin(i * 5.3), 1.0)
		coat.rotation.x = sin(i * 2.4) * 0.05
		coats.append(coat)
	_box(Vector3(0.42, 1.2, 4.7), Vector3(-38.80, 1.35, 19.5), HIDDEN)                   # куртки: сквозь них не пройти
	spots["coats"] = Vector3(-39.9, 1.1, 19.6)
	_lamp(Vector3(-41.4, 2.9, 9.0))
	_lamp(Vector3(-41.4, 2.9, 18.5))
	_litter(PLACES["Спальня"], 12)


func _small_rooms() -> void:
	# Душевая: кафель, трубы, ванна
	for z in [-4.6, -2.4, -0.2, 2.0]:
		_tube(Vector3(-43.6, 0.9, z), Vector3(-43.6, 2.5, z), 0.025)
		_put("rose", [[Vector3(0.03, 0.4, 0.03), Vector3(0.18, 0, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(0.09, 0.05, 0.05), Vector3(0.36, -0.04, 0), "tin", Vector3.ZERO, "o"]], Vector3(-43.6, 2.45, z))
		_box(Vector3(1.5, 1.9, 0.08), Vector3(-43.1, 0.95, z + 1.1), "tile")
	_lamp(Vector3(-41.3, 2.9, -1.0))
	# Медпункт
	for z in [6.0, 12.0]:
		_bed_at(Vector3(-31.4, 0, z), -PI / 2.0)
	_put("cabinet", [[Vector3(1.2, 1.9, 0.45), Vector3(0, 0.95, 0), "paint"], [Vector3(1.0, 1.1, 0.02), Vector3(0, 1.2, 0.23), "pane"], [Vector3(1.1, 0.03, 0.4), Vector3(0, 1.0, 0.02), "tin"]], Vector3(-34.0, 0, 4.4))
	_lamp(Vector3(-32.7, 2.9, 9.0))
	_litter(PLACES["Медпункт"], 9)
	# Кабинет начальника
	_box(Vector3(1.0, 0.78, 2.2), Vector3(-31.8, 0.39, 19.0), "boards")
	_put("office", [[Vector3(0.3, 0.03, 0.42), Vector3(0, 0.8, 0.2), "cover"], [Vector3(0.05, 0.36, 0.05), Vector3(0.2, 0.96, -0.6), "iron", Vector3.ZERO, "o"], [Vector3(0.16, 0.14, 0.05), Vector3(0.15, 1.16, -0.6), "red", Vector3(0, 0, 0.4), "o"], [Vector3(0.21, 0.02, 0.3), Vector3(-0.1, 0.8, -0.2), "paper", Vector3(0, 0.3, 0)]], Vector3(-31.8, 0, 19.0))
	for z in [15.0, 16.3, 22.8]:
		_put("shelf", [[Vector3(1.1, 2.1, 0.03), Vector3(0, 1.05, -0.16), "boards"], [Vector3(0.03, 2.1, 0.34), Vector3(0.55, 1.05, 0), "boards"], [Vector3(0.03, 2.1, 0.34), Vector3(-0.55, 1.05, 0), "boards"], [Vector3(1.1, 0.03, 0.34), Vector3(0, 0.5, 0), "boards"], [Vector3(1.1, 0.03, 0.34), Vector3(0, 1.05, 0), "boards"], [Vector3(1.1, 0.03, 0.34), Vector3(0, 1.6, 0), "boards"],
			[Vector3(0.7, 0.3, 0.22), Vector3(-0.1, 0.67, 0), "cover"], [Vector3(0.5, 0.26, 0.22), Vector3(0.15, 1.2, 0), "wool"], [Vector3(0.3, 0.3, 0.22), Vector3(-0.3, 1.77, 0), "paper"]], Vector3(-30.45, 0, z), -PI / 2.0)
	_model("phone", Vector3(-31.7, 0.78, 18.4), -PI / 2.0 + 0.2)
	spots["phone"] = Vector3(-31.7, 0.95, 18.4)
	_lamp(Vector3(-32.7, 2.9, 19.0))
	_litter(PLACES["Кабинет"], 10)


# --- Котельная с трубой ---------------------------------------------------

func _boiler() -> void:
	var r: Rect2 = PLACES["Котельная"]
	_walls(r, 7.0, "brick", {"w": [_gap(6.5, 2.4)] + _rows(0, 13, 4.33, 2.0, 4.2, 6.0), "s": _rows(0, 15, 5.0, 2.6, 1.4, 5.6), "n": _rows(0, 15, 5.0, 2.6, 3.6, 5.6), "e": _rows(0, 13, 4.33, 2.0, 3.8, 5.8)}, 0.45)
	var c := r.get_center()
	_box(Vector3(r.size.x, 0.05, r.size.y), Vector3(c.x, 0.025, c.y), "tread", false)
	_floor(r, 0.05)
	_roof_metal(r, 7.0)
	for z in [14.6, 18.6]:                            # два котла лежат на опорах
		_tube(Vector3(33.0, 1.9, z), Vector3(40.4, 1.9, z), 1.35, "iron")
		_box(Vector3(7.4, 2.9, 2.6), Vector3(36.7, 1.45, z), HIDDEN)
		for x in [34.2, 39.2]:
			_box(Vector3(0.5, 0.7, 2.7), Vector3(x, 0.35, z), "concrete", false)
		for x in [33.6, 35.6, 37.6, 39.6]:
			_put("hoop", [[Vector3(1.4, 0.1, 1.4), Vector3.ZERO, "tin", Vector3(0, 0, PI / 2), "o"]], Vector3(x, 1.9, z))
		_put("boiler_face", [[Vector3(1.2, 0.12, 1.2), Vector3.ZERO, "black", Vector3(0, 0, PI / 2), "o"], [Vector3(1.05, 0.06, 1.05), Vector3(-0.07, 0, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(0.05, 0.5, 0.05), Vector3(-0.14, 0.62, 0.3), "iron", Vector3.ZERO, "o"], [Vector3(0.075, 0.04, 0.075), Vector3(-0.17, 0.9, 0.3), "tin", Vector3(0, 0, PI / 2), "o"], [Vector3(0.05, 1.7, 0.05), Vector3(-0.12, 0.3, -0.75), "rust", Vector3(0.2, 0, 0), "o"]], Vector3(32.95, 1.9, z))
		_model("firedoor", Vector3(32.82, 1.48, z), -PI / 2.0)
		_tube(Vector3(36.6, 3.2, z), Vector3(36.6, 5.6, z), 0.22)
	_tube(Vector3(36.6, 5.6, 13.0), Vector3(36.6, 5.6, 24.0), 0.28)
	# Генератор
	var p := Vector3(32.4, 0, 22.6)
	_box(Vector3(3.6, 1.5, 1.5), p + Vector3(0, 0.75, 0), "paint")
	_put("motor", [[Vector3(0.5, 1.5, 0.5), Vector3(-1.2, 1.7, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(1.3, 0.55, 1.0), Vector3(0.7, 1.75, 0), "iron"], [Vector3(0.1, 1.9, 0.1), Vector3(1.5, 2.6, 0.3), "rust", Vector3.ZERO, "o"], [Vector3(3.8, 0.2, 1.7), Vector3(0, 0.1, 0), "concrete"]], p)
	_model("genpanel", p + Vector3(-0.4, 0.98, -0.77), PI)
	spots["generator"] = p + Vector3(0, 1.0, -0.8)
	_breaker()
	for i in 4:
		_put("drum", [[Vector3(0.3, 0.9, 0.3), Vector3(0, 0.45, 0), "red", Vector3.ZERO, "o"], [Vector3(0.31, 0.04, 0.31), Vector3(0, 0.3, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.31, 0.04, 0.31), Vector3(0, 0.6, 0), "iron", Vector3.ZERO, "o"]], Vector3(28.2, 0, 13.2 + i * 0.75), i * 1.1)
	_box(Vector3(0.7, 0.9, 3.0), Vector3(28.2, 0.45, 14.3), HIDDEN)
	_lamp(Vector3(30.6, 4.6, 20.0))
	_lamp(Vector3(36.6, 4.6, 16.6))
	_lamp(Vector3(26.4, 3.4, 18.5))
	_sign("Котельная", Vector3(26.7, 3.35, 20.9), -PI / 2.0)
	_litter(r, 14)
	# Кирпичная труба
	var t := Vector3(41.0, 0, 6.5)
	var stack := CylinderMesh.new()
	stack.bottom_radius = 2.2
	stack.top_radius = 1.2
	stack.height = 36.0
	stack.radial_segments = 24
	var n := _show(stack, t + Vector3.UP * 18.0, Basis.IDENTITY, "brick")
	n.material_override = Look.skin("brick")
	n.visibility_range_end = 0.0
	_pillar(t + Vector3.UP * 3.0, 2.1, 6.0)
	for y in [8.0, 17.0, 26.0, 34.5]:
		_put("ring%d" % y, [[Vector3(lerpf(2.27, 1.28, y / 36.0), 0.2, lerpf(2.27, 1.28, y / 36.0)), Vector3.ZERO, "iron", Vector3.ZERO, "o"]], t + Vector3.UP * y).visibility_range_end = 0.0


func _roof_metal(r: Rect2, tall: float) -> void:
	var c := r.get_center()
	var rise := minf(r.size.x, r.size.y) * 0.16
	var along := r.size.x >= r.size.y
	var half := (r.size.y if along else r.size.x) / 2.0 + 0.7
	var long := (r.size.x if along else r.size.y) + 1.4
	var a := atan2(rise, half)
	for s in [-1.0, 1.0]:
		var slab := BoxMesh.new()
		slab.size = Vector3(half / cos(a), 0.12, long)
		var turn := Basis(Vector3.UP, PI / 2.0 if along else 0.0)
		var node := _show(slab, turn * Vector3(s * half / 2.0, tall + rise / 2.0 + 0.1, 0) + Vector3(c.x, 0, c.y), turn * Basis(Vector3.BACK, -s * a), "corr")
		node.visibility_range_end = 0.0
	for s in [-1.0, 1.0]:                             # торцы под крышей
		var gable := PrismMesh.new()
		gable.size = Vector3(half * 2.0 - 1.4, rise, 0.3)
		var at := Vector3(c.x + (s * r.size.x / 2.0 if along else 0.0), tall + rise / 2.0, c.y + (0.0 if along else s * r.size.y / 2.0))
		_show(gable, at, Basis(Vector3.UP, PI / 2.0 if along else 0.0), "corr").visibility_range_end = 0.0


# --- Радиорубка на холме и мачта ------------------------------------------

func _booth() -> void:
	var r: Rect2 = PLACES["Радиорубка"]
	var c := r.get_center()
	_walls(r, 3.6, "paint", {"w": [_gap(5.6)] + [[1.0, 3.6, 1.0, 2.5]], "s": _rows(0, 9, 4.5, 2.6, 1.0, 2.5), "e": [[2.0, 5.5, 1.0, 2.5]]}, 0.25)
	_box(Vector3(r.size.x + 1.0, 0.8, r.size.y + 1.0), Vector3(c.x, -0.38, c.y), "concrete")
	_box(Vector3(r.size.x, 0.03, r.size.y), Vector3(c.x, 0.035, c.y), "floor", false)
	_box(Vector3(r.size.x + 1.0, 0.25, r.size.y + 1.0), Vector3(c.x, 3.72, c.y), "corr")
	var p := Vector3(r.end.x - 0.9, 0, c.y - 0.6)
	_box(Vector3(1.0, 0.82, 5.0), p + Vector3.UP * 0.41, "iron")
	for i in 3:
		_model("rack", p + Vector3(-0.03, 1.38, -1.9 + i * 1.7), -PI / 2.0)
	_model("deck", p + Vector3(-0.47, 0.975, 0.8), -PI / 2.0)
	_put("stool", [[Vector3(0.2, 0.05, 0.2), Vector3(0, 0.48, 0), "black", Vector3.ZERO, "o"], [Vector3(0.03, 0.46, 0.03), Vector3(0, 0.24, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.22, 0.04, 0.22), Vector3(0, 0.02, 0), "iron", Vector3.ZERO, "o"]], p + Vector3(-1.2, 0.03, 0.6))
	_put("log", [[Vector3(0.3, 0.03, 0.42), Vector3(0, 0, 0), "cover"], [Vector3(0.28, 0.02, 0.4), Vector3(0, 0.02, 0), "paper"]], p + Vector3(-0.25, 0.85, -0.6), 0.2)
	_put("bookcase", [[Vector3(0.4, 2.0, 2.4), Vector3(0, 1.0, 0), "boards"], [Vector3(0.1, 0.3, 2.2), Vector3(0.17, 0.6, 0), "cover"], [Vector3(0.1, 0.3, 2.0), Vector3(0.17, 1.1, 0.1), "paper"], [Vector3(0.1, 0.3, 1.7), Vector3(0.17, 1.6, -0.2), "wool"]], Vector3(r.position.x + 0.4, 0.03, r.position.y + 1.6))
	_poster("ГЛУБИНА 12 262\nСЛУШАТЬ ЗАПРЕЩЕНО", Vector3(c.x - 1.0, 2.0, r.position.y + 0.15), 0.0, 1.8, 30)
	spots["tape"] = p + Vector3(-0.3, 0.95 + KNOLL.y, 0.8)
	_lamp(Vector3(c.x, 3.1, c.y))
	_lamp(Vector3(r.position.x - 0.7, 3.0, r.position.y + 5.6))
	_sign("Радиорубка", Vector3(r.position.x - 0.16, 2.95, r.position.y + 3.4), -PI / 2.0)
	_litter(r, 8, 0.05)
	# Решётчатая мачта 40 метров
	var m := Vector3(r.end.x + 3.2, -0.4, r.position.y - 0.8)
	for i in 3:
		var a := i * TAU / 3.0
		var b := (i + 1) * TAU / 3.0
		for k in 10:
			var w0 := lerpf(0.8, 0.25, k / 10.0)
			var w1 := lerpf(0.8, 0.25, (k + 1) / 10.0)
			_beam(m + Vector3(cos(a) * w0, k * 4.0, sin(a) * w0), m + Vector3(cos(a) * w1, (k + 1) * 4.0, sin(a) * w1), 0.09, "red" if k % 2 else "paper")
			_beam(m + Vector3(cos(a) * w0, k * 4.0, sin(a) * w0), m + Vector3(cos(b) * w1, (k + 1) * 4.0, sin(b) * w1), 0.04)


# --- Буровой корпус -------------------------------------------------------

func _hall() -> void:
	var r: Rect2 = PLACES["Буровой корпус"]
	const TALL := 16.0
	var gate := [16.4, 23.6, 0.0, 7.0, "door"]
	var strip := func(long: float) -> Array: return _rows(0.0, long, 5.0, 3.6, 9.6, 13.4)
	_facade(Vector2(-20, -26), 40.0, true, TALL, "corr", [gate] + strip.call(40.0), 0.3, 0.0)
	_facade(Vector2(-20, -54), 40.0, true, TALL, "corr", strip.call(40.0), 0.3)
	_facade(Vector2(-20, -54), 28.0, false, TALL, "corr", strip.call(28.0) + [_gap(20.0, 1.8)], 0.3)
	_facade(Vector2(20, -54), 28.0, false, TALL, "corr", strip.call(28.0), 0.3)
	# Внутри бетонная стенка до трёх метров, снаружи цоколь
	for w in [[Vector2(-20, -26.35), 16.4, true], [Vector2(3.6, -26.35), 16.4, true], [Vector2(-20, -53.65), 40.0, true], [Vector2(-19.65, -54), 19.0, false], [Vector2(-19.65, -33), 7.0, false], [Vector2(19.65, -54), 28.0, false]]:
		_facade(w[0], w[1], w[2], 3.0, "hall", [], 0.4)
	for w in [[Vector2(-20.2, -25.7), 16.6, true], [Vector2(3.6, -25.7), 16.6, true]]:
		_facade(w[0], w[1], w[2], 1.6, "concrete", [], 0.35)
	_box(Vector3(40, 0.05, 11.0), Vector3(0, 0.025, -48.5), "tread", false)
	_box(Vector3(40, 0.05, 13.0), Vector3(0, 0.025, -32.5), "tread", false)
	_floor(Rect2(-20, -54, 40, 11), 0.05)
	_floor(Rect2(-20, -39, 40, 13), 0.05)
	for s in [-1.0, 1.0]:
		_box(Vector3(18.1, 0.05, 4.0), Vector3(s * 10.95, 0.025, -41.0), "tread", false)
	# Крыша с проёмом под вышку
	for part in [[Vector3(41, 0.4, 9.2), Vector3(0, TALL + 0.2, -50.0)], [Vector3(41, 0.4, 10.6), Vector3(0, TALL + 0.2, -30.8)], [Vector3(15.4, 0.4, 9.4), Vector3(-12.8, TALL + 0.2, -40.7)], [Vector3(15.4, 0.4, 9.4), Vector3(12.8, TALL + 0.2, -40.7)]]:
		_box(part[0], part[1], "corr", false).visibility_range_end = 0.0
	# Фермы, колонны, кран
	for z in [-50.0, -43.6, -37.0, -30.6]:
		for s in [-1.0, 1.0]:
			var x: float = s * 18.9
			_box(Vector3(0.5, TALL, 0.5), Vector3(x, TALL / 2.0, z), "iron")
			_box(Vector3(0.9, 0.8, 0.9), Vector3(x, 0.4, z), "concrete")
		_beam(Vector3(-19, TALL - 0.5, z), Vector3(19, TALL - 0.5, z), 0.22)
		_beam(Vector3(-19, TALL - 2.4, z), Vector3(19, TALL - 2.4, z), 0.18)
		for k in 12:
			_beam(Vector3(-19 + k * 3.17, TALL - (0.5 if k % 2 else 2.4), z), Vector3(-19 + (k + 1) * 3.17, TALL - (2.4 if k % 2 else 0.5), z), 0.1)
	for s in [-1.0, 1.0]:
		_beam(Vector3(s * 18.4, 11.6, -53), Vector3(s * 18.4, 11.6, -27), 0.4)
	_box(Vector3(37, 0.9, 0.7), Vector3(0, 12.3, -34.0), "oilcoat", false).visibility_range_end = 0.0
	_box(Vector3(2.0, 1.2, 1.8), Vector3(-8, 11.7, -34.0), "van", false)
	_tube(Vector3(-8, 11.0, -34), Vector3(-8, 5.6, -34), 0.04, "black")
	_put("hook", [[Vector3(0.3, 0.5, 0.2), Vector3(0, 0.2, 0), "oilcoat"], [Vector3(0.07, 0.5, 0.07), Vector3(0, -0.25, 0), "iron"], [Vector3(0.3, 0.08, 0.08), Vector3(0.1, -0.5, 0), "iron"]], Vector3(-8, 5.4, -34))
	# Галерея вдоль стены
	for s in [-1.0, 1.0]:
		_box(Vector3(2.0, 0.1, 27.0), Vector3(s * 17.6, 5.6, -40), "tread", false)
		for y in [6.1, 6.7]:
			_box(Vector3(0.05, 0.05, 27.0), Vector3(s * 16.6, y, -40), "oilcoat", false)
		for k in 10:
			_box(Vector3(0.06, 1.1, 0.06), Vector3(s * 16.6, 6.15, -53.0 + k * 2.9), "oilcoat", false)
	# Машины: насосы, лебёдка, трубы в стойках
	for s in [-1.0, 1.0]:
		for k in 2:
			var p := Vector3(s * 12.0, 0, -48.0 + k * 13.5)
			_box(Vector3(5.2, 0.5, 2.8), p + Vector3.UP * 0.25, "concrete")
			_box(Vector3(4.6, 2.2, 2.2), p + Vector3.UP * 1.3, HIDDEN)
			_put("pump", [[Vector3(1.0, 2.6, 1.0), Vector3(-0.9, 1.55, 0), "paint", Vector3(0, 0, PI / 2), "o"], [Vector3(1.12, 0.16, 1.12), Vector3(-2.1, 1.55, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(1.12, 0.16, 1.12), Vector3(0.3, 1.55, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(1.6, 1.5, 1.7), Vector3(1.4, 1.25, 0), "van"], [Vector3(0.2, 2.2, 0.2), Vector3(-0.9, 3.4, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.32, 0.12, 0.32), Vector3(-0.9, 3.2, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.4, 0.05, 0.4), Vector3(-0.9, 3.9, 0.45), "red", Vector3(PI / 2, 0, 0), "o"]], p)
			_model("pumppanel", p + Vector3(1.4, 1.5, 0.865))
			_tube(p + Vector3(-0.9, 4.5, 0), Vector3(p.x - 0.9, 4.5, -41), 0.2)
	for i in 9:
		_tube(Vector3(-6.4 + i * 0.3, 0.1, -51.8), Vector3(-6.1 + i * 0.3, 13.0, -53.0), 0.11, "iron")
	_box(Vector3(3.2, 1.0, 1.4), Vector3(-5.2, 0.5, -52.2), HIDDEN)
	for x in [-14.0, -5.0, 5.0, 14.0]:
		_lamp(Vector3(x, 7.6, -31.0))
		_lamp(Vector3(x, 7.6, -50.0))
	_lamp(Vector3(-4.4, 7.6, -25.2))
	_lamp(Vector3(4.4, 7.6, -25.2))
	var l := Label3D.new()                            # буквы на фасаде
	l.text = "СКВАЖИНА № 0"
	l.shaded = true
	l.font_size = 200
	l.pixel_size = 0.0125
	l.outline_size = 0
	l.modulate = Color(0.5, 0.09, 0.06)
	_w.add_child(l)
	l.position = Vector3(0, 8.3, -25.8)
	for s in [-1.0, 1.0]:                             # ворота откатаны в стороны
		_box(Vector3(3.6, 7.0, 0.16), Vector3(s * 5.5, 3.5, -25.35), "paint")
		_box(Vector3(3.6, 0.16, 0.2), Vector3(s * 5.5, 2.2, -25.3), "iron", false)
	_box(Vector3(15.0, 0.2, 0.3), Vector3(0, 7.15, -25.4), "iron", false)
	_litter(Rect2(-19, -53, 38, 26), 34)
	_shaft_rail()


func _shaft_rail() -> void:
	var h := LIFT_HALF + 0.25
	for s in [-1.0, 1.0]:
		_box(Vector3(0.1, 1.1, h * 2.0), LIFT + Vector3(s * h, 0.55, 0), HIDDEN)
		for y in [0.55, 1.08]:
			_box(Vector3(0.06, 0.06, h * 2.0), LIFT + Vector3(s * h, y, 0), "oilcoat", false)
		for z in [-h, 0.0, h]:
			_box(Vector3(0.08, 1.1, 0.08), LIFT + Vector3(s * h, 0.55, z), "oilcoat", false)
	_box(Vector3(h * 2.0, 1.1, 0.1), LIFT + Vector3(0, 0.55, -h), HIDDEN)
	for y in [0.55, 1.08]:
		_box(Vector3(h * 2.0, 0.06, 0.06), LIFT + Vector3(0, y, -h), "oilcoat", false)
	var p := LIFT + Vector3(h + 1.0, 0, h + 0.4)
	_box(Vector3(0.6, 1.2, 0.45), p + Vector3.UP * 0.6, "van")
	_model("liftpanel", p + Vector3(0, 0.62, 0.226))
	spots["lever"] = p + Vector3.UP * 1.1
	spots["lift"] = LIFT
	_poster("В КАБИНЕ НЕ РАЗГОВАРИВАТЬ", LIFT + Vector3(-h - 0.02, 1.7, h + 0.1), 0.0, 1.5, 24)


## Вышка: 62 метра, проходит сквозь крышу.
func _tower() -> void:
	const TALL := 62.0
	var wide := func(y: float) -> float: return lerpf(4.6, 1.1, y / TALL)
	var corner := func(i: int, y: float) -> Vector3:
		var s: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][i % 4]
		return LIFT + Vector3(s.x * wide.call(y), y, s.y * wide.call(y))
	for i in 4:
		_beam(corner.call(i, 0.0), corner.call(i, TALL), 0.36)
		_box(Vector3(1.1, 0.7, 1.1), corner.call(i, 0.0) + Vector3.UP * 0.35, "concrete")
		for level in 12:
			var y := 5.0 + level * 5.0
			_beam(corner.call(i, y), corner.call(i + 1, y), 0.16)
			if y > 14.0:
				_beam(corner.call(i, y - 5.0), corner.call(i + 1, y), 0.1)
				_beam(corner.call(i + 1, y - 5.0), corner.call(i, y), 0.1)
	for y in [30.0, 50.0]:
		_box(Vector3(wide.call(y) * 2.6, 0.12, wide.call(y) * 2.6), LIFT + Vector3.UP * y, "tread", false).visibility_range_end = 0.0
	_box(Vector3(2.8, 1.4, 2.8), LIFT + Vector3.UP * 62.5, "iron", false).visibility_range_end = 0.0
	for x in [-0.4, 0.0, 0.4]:
		_tube(LIFT + Vector3(x, 62, 0), LIFT + Vector3(x, 3.4, 0), 0.035, "black")


# --- Двор ------------------------------------------------------------------

func _yard() -> void:
	# Цистерны
	for t in [Vector3(35, 0, 36), Vector3(35, 0, 47)]:
		var c := CylinderMesh.new()
		c.top_radius = 4.6
		c.bottom_radius = 4.6
		c.height = 9.0
		c.radial_segments = 40
		var n := _show(c, t + Vector3.UP * 4.7, Basis.IDENTITY)
		n.material_override = Look.skin("rust")
		n.visibility_range_end = 0.0
		_pillar(t + Vector3.UP * 4.5, 4.75, 9.0)
		_put("tank_base", [[Vector3(5.0, 0.4, 5.0), Vector3(0, 0.2, 0), "concrete", Vector3.ZERO, "o"], [Vector3(4.75, 0.7, 0.3), Vector3(0, 9.5, 0), "iron", Vector3.ZERO, "o"], [Vector3(4.68, 0.12, 4.68), Vector3(0, 3.2, 0), "iron", Vector3.ZERO, "o"], [Vector3(4.68, 0.12, 4.68), Vector3(0, 6.2, 0), "iron", Vector3.ZERO, "o"]], t).visibility_range_end = 0.0
		for k in 16:                                  # лестница
			_box(Vector3(0.5, 0.04, 0.04), t + Vector3(-4.72, 0.8 + k * 0.52, 0), "iron", false).rotation.y = PI / 2.0
	# Эстакада с трубами из котельной в буровой корпус
	var way := [Vector3(27, 6.2, 15), Vector3(15, 6.2, 15), Vector3(15, 6.2, -25.6)]
	for k in 2:
		for i in 3:
			var off := Vector3(i * 0.75 - 0.75, i % 2 * 0.1, 0) if k == 1 else Vector3(0, i % 2 * 0.1, i * 0.75 - 0.75)
			var o2 := Vector3(i * 0.75 - 0.75, i % 2 * 0.1, i * 0.75 - 0.75)
			_tube(way[k] + (off if k == 0 else o2), way[k + 1] + (o2 if k == 0 else off), 0.27, ["iron", "paint", "rust"][i])
	for p in [Vector3(21, 0, 15), Vector3(15, 0, 9), Vector3(15, 0, -1), Vector3(15, 0, -11), Vector3(15, 0, -21)]:
		for s in [-1.1, 1.1]:
			var q: Vector3 = p + (Vector3(0, 0, s) if p.x > 16.0 else Vector3(s, 0, 0))
			_box(Vector3(0.26, 5.9, 0.26), q + Vector3.UP * 2.95, "iron")
			_box(Vector3(0.7, 0.4, 0.7), q + Vector3.UP * 0.2, "concrete")
		_box(Vector3(2.6, 0.2, 0.26) if p.x < 16.0 else Vector3(0.26, 0.2, 2.6), p + Vector3.UP * 5.8, "iron", false)
	# Бетонный забор с колючей проволокой, плиты местами упали
	var i := 0
	for side in [[Vector2(-47, -57), Vector2(-47, 51)], [Vector2(47, -57), Vector2(47, 51)], [Vector2(-47, 51), Vector2(-7, 51)], [Vector2(7, 51), Vector2(47, 51)], [Vector2(-47, -57), Vector2(47, -57)]]:
		var a: Vector2 = side[0]
		var d: Vector2 = (side[1] - a).normalized()
		var n := int(a.distance_to(side[1]) / 4.0)
		for k in n:
			i += 1
			var p2: Vector2 = a + d * (k * 4.0 + 2.0)
			var ground: float = _w.height(p2.x, p2.y)
			var turn := 0.0 if absf(d.x) > 0.5 else PI / 2.0
			if i % 13 == 6:                           # пролом
				_put("fallen", [[Vector3(3.9, 0.16, 2.6), Vector3(0, 0.3, 1.2), "concrete", Vector3(0.2, 0.1, 0)]], Vector3(p2.x, ground, p2.y), turn)
				continue
			var slab := _box(Vector3(3.92, 3.0, 0.16) if turn == 0.0 else Vector3(0.16, 3.0, 3.92), Vector3(p2.x, ground + 1.35, p2.y), "concrete")
			slab.rotation.z = sin(i * 5.1) * 0.012
			_put("fence", [[Vector3(0.24, 3.3, 0.24), Vector3(-2.0, 1.55, 0), "concrete"], [Vector3(3.2, 0.7, 0.04), Vector3(0, 0.9, 0.09), "slab"], [Vector3(3.2, 0.7, 0.04), Vector3(0, 1.9, 0.09), "slab"], [Vector3(4.0, 0.015, 0.015), Vector3(0, 3.15, 0), "black"], [Vector3(4.0, 0.015, 0.015), Vector3(0, 3.3, 0.02), "black"], [Vector3(0.03, 0.5, 0.03), Vector3(-2.0, 3.3, 0), "iron"]], Vector3(p2.x, ground - 0.1, p2.y), turn)
	# Ворота и проходная
	for x in [-6.6, 6.6]:
		_box(Vector3(0.9, 6.4, 0.9), Vector3(x, 3.2, 51), "concrete")
	_box(Vector3(14.2, 0.7, 0.6), Vector3(0, 6.4, 51), "iron", false)
	_sign("СТАНЦИЯ «СКВАЖИНА»   ПРОЕЗД ЗАПРЕЩЁН", Vector3(0, 6.4, 51.35), 0.0)
	var hut := Rect2(-13, 44, 4.4, 4.0)
	_walls(hut, 3.0, "paint", {"e": [_gap(2.0, 1.4, 2.6)], "s": [[1.0, 3.4, 1.0, 2.2]], "n": [[1.0, 3.4, 1.0, 2.2]]}, 0.18)
	_box(Vector3(5.2, 0.2, 4.8), Vector3(-10.8, 3.1, 46), "corr")
	_lamp(Vector3(-10.8, 2.6, 46))
	# Мачты со светом
	for p in [Vector3(-9, 0, 34), Vector3(-9, 0, 10), Vector3(9, 0, -8), Vector3(9, 0, 28)]:
		_box(Vector3(0.3, 9.0, 0.3), p + Vector3.UP * 4.5, "iron")
		_box(Vector3(0.8, 0.5, 0.8), p + Vector3.UP * 0.25, "concrete")
		_beam(p + Vector3.UP * 8.7, p + Vector3(-signf(p.x) * 2.2, 9.0, 0), 0.12)
		_lamp(p + Vector3(-signf(p.x) * 2.2, 8.6, 0))
	# Хлам: трубы, бочки, катушка, прицеп
	for k in 9:
		var row := k / 5
		_tube(Vector3(-24.0 + (k % 5) * 0.62 + row * 0.31, 0.3 + row * 0.54, -20), Vector3(-24.0 + (k % 5) * 0.62 + row * 0.31, 0.3 + row * 0.54, -8), 0.3, "rust")
	_box(Vector3(3.3, 1.1, 12.2), Vector3(-22.7, 0.5, -14), HIDDEN)
	for b in [Vector3(22, 0, 27.5), Vector3(22.8, 0, 27.9), Vector3(22.3, 0, 28.5), Vector3(-26, 0, 27), Vector3(-13, 0, -23), Vector3(-12.3, 0, -22.6)]:
		_put("drum", [[Vector3(0.3, 0.9, 0.3), Vector3(0, 0.45, 0), "red", Vector3.ZERO, "o"], [Vector3(0.31, 0.04, 0.31), Vector3(0, 0.3, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.31, 0.04, 0.31), Vector3(0, 0.6, 0), "iron", Vector3.ZERO, "o"]], b, b.x)
		_box(Vector3(0.6, 0.9, 0.6), b + Vector3.UP * 0.45, HIDDEN)
	_put("reel", [[Vector3(1.2, 0.1, 1.2), Vector3(0, 1.2, -0.5), "boards", Vector3(PI / 2, 0, 0), "o"], [Vector3(1.2, 0.1, 1.2), Vector3(0, 1.2, 0.5), "boards", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.75, 0.95, 0.75), Vector3(0, 1.2, 0), "black", Vector3(PI / 2, 0, 0), "o"]], Vector3(-19, 0, 14), 0.5)
	_put("truck", [[Vector3(2.4, 0.3, 7.0), Vector3(0, 1.0, 0), "iron"], [Vector3(2.4, 1.0, 0.1), Vector3(0, 1.6, 3.45), "boards"], [Vector3(0.1, 1.0, 4.6), Vector3(1.18, 1.6, 1.15), "boards"], [Vector3(0.1, 1.0, 4.6), Vector3(-1.18, 1.6, 1.15), "boards"], [Vector3(2.2, 1.5, 1.7), Vector3(0, 1.9, -2.1), "paint"], [Vector3(2.0, 0.7, 0.05), Vector3(0, 2.2, -2.97), "black"], [Vector3(2.1, 0.8, 1.2), Vector3(0, 1.45, -3.6), "paint"],
		[Vector3(0.52, 0.32, 0.52), Vector3(1.05, 0.52, -3.0), "rubber", Vector3(0, 0, PI / 2), "o"], [Vector3(0.52, 0.32, 0.52), Vector3(-1.05, 0.52, -3.0), "rubber", Vector3(0, 0, PI / 2), "o"], [Vector3(0.52, 0.4, 0.52), Vector3(1.05, 0.52, 1.6), "rubber", Vector3(0, 0, PI / 2), "o"], [Vector3(0.52, 0.4, 0.52), Vector3(-1.05, 0.42, 1.6), "rubber", Vector3(0, 0, PI / 2 + 0.1), "o"]], Vector3(-15, 0, -4), 0.5)
	spots["van"] = VAN + Vector3(-1.5, 1.0, 0)
	spots["road"] = Vector3(0, 1.0, 74)


# --- Мастерская, склад горючего, насосная -------------------------------------------------

func _shed(name_: String, holes: Dictionary, tall := 3.6) -> Rect2:
	var r: Rect2 = PLACES[name_]
	var c := r.get_center()
	_walls(r, tall, "brick", holes, 0.3)
	_box(Vector3(r.size.x, 0.05, r.size.y), Vector3(c.x, 0.025, c.y), "slab", false)
	_floor(r, 0.05)
	_roof_metal(r, tall)
	for q in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:           # углы, водосток
		_put("corner%.1f" % tall, [[Vector3(0.42, tall, 0.42), Vector3(0, tall / 2.0, 0), "masonry"]], Vector3(c.x + q.x * r.size.x / 2.0, 0, c.y + q.z * r.size.y / 2.0))
	_lamp(Vector3(c.x, tall - 0.6, c.y))
	return r


func _workshop() -> void:
	var r := _shed("Мастерская", {"e": [_gap(3.75)], "n": _rows(0, 8.5, 4.25, 1.9, 1.2, 2.6), "w": [[1.0, 2.8, 1.3, 2.6]]})
	_sign("Мастерская", Vector3(r.end.x + 0.2, 3.2, r.position.y + 3.75), PI / 2.0)
	for x in [-25.4, -23.1]:                          # верстаки вдоль стены
		_model("bench", Vector3(x, 0, r.position.y + 0.55))
		_box(Vector3(2.2, 0.9, 0.75), Vector3(x, 0.45, r.position.y + 0.55), HIDDEN)
	# Станок: станина, патрон, суппорт, мотор
	_put("lathe", [[Vector3(2.3, 0.7, 0.55), Vector3(0, 0.35, 0), "paint"], [Vector3(2.2, 0.14, 0.42), Vector3(0, 0.80, 0), "iron"], [Vector3(0.55, 0.46, 0.46), Vector3(-0.85, 1.06, 0), "paint"], [Vector3(0.13, 0.12, 0.13), Vector3(-0.52, 1.08, 0), "tin", Vector3(0, 0, PI / 2), "o"], [Vector3(0.018, 0.9, 0.018), Vector3(0.0, 1.08, 0), "tin", Vector3(0, 0, PI / 2), "o"], [Vector3(0.26, 0.20, 0.36), Vector3(0.05, 0.94, 0.04), "iron"], [Vector3(0.07, 0.03, 0.07), Vector3(0.05, 0.95, 0.25), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.24, 0.30, 0.28), Vector3(0.88, 1.0, 0), "paint"], [Vector3(0.05, 0.12, 0.05), Vector3(0.70, 1.08, 0), "tin", Vector3(0, 0, PI / 2), "o"],
		[Vector3(2.4, 0.03, 0.7), Vector3(0, 0.015, 0), "black"], [Vector3(0.30, 0.10, 0.02), Vector3(-0.85, 1.16, 0.235), "tin"], [Vector3(0.022, 0.03, 0.022), Vector3(-0.98, 0.98, 0.25), "red", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.022, 0.03, 0.022), Vector3(-0.90, 0.98, 0.25), "black", Vector3(PI / 2, 0, 0), "o"]], Vector3(-24.6, 0, 24.7), PI)
	# Щит с инструментом: контуры есть, а половины инструмента нет
	var tools := [[Vector3(2.6, 1.1, 0.03), Vector3.ZERO, "boards"]]
	for i in 11:
		var x := -1.15 + i * 0.23
		tools.append([Vector3(0.004, 0.36 - (i % 4) * 0.05, 0.004), Vector3(x, 0.10, 0.02), "paper", Vector3(0, 0, 0.05 * (i % 3 - 1)), "o"])
		if i % 2 == 0:
			tools.append([Vector3(0.014, 0.34 - (i % 4) * 0.05, 0.014), Vector3(x, 0.10, 0.035), "tin", Vector3(0, 0, 0.05 * (i % 3 - 1)), "o"])
			tools.append([Vector3(0.09, 0.05, 0.03), Vector3(x, 0.27 - (i % 4) * 0.02, 0.035), "iron"])
	_put("toolwall", tools, Vector3(-24.3, 1.75, r.position.y + 0.18))
	_put("vise", [[Vector3(0.16, 0.10, 0.14), Vector3(0, 0.05, 0), "van"], [Vector3(0.05, 0.12, 0.16), Vector3(-0.07, 0.13, 0), "iron"], [Vector3(0.05, 0.12, 0.16), Vector3(0.05, 0.13, 0), "iron"], [Vector3(0.011, 0.22, 0.011), Vector3(0.18, 0.11, 0), "tin", Vector3(PI / 2, 0, 0), "o"]], Vector3(-22.4, 0.9, r.position.y + 0.6))
	_shelf(Vector3(-26.55, 0, 22.0), PI / 2.0)
	_shelf(Vector3(-20.6, 0, 25.15), PI)
	_put("grinder", [[Vector3(0.10, 0.9, 0.10), Vector3(0, 0.45, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.09, 0.24, 0.09), Vector3(0, 0.98, 0), "paint", Vector3(0, 0, PI / 2), "o"], [Vector3(0.12, 0.03, 0.12), Vector3(-0.17, 0.98, 0), "stone", Vector3(0, 0, PI / 2), "o"], [Vector3(0.12, 0.03, 0.12), Vector3(0.17, 0.98, 0), "stone", Vector3(0, 0, PI / 2), "o"]], Vector3(-19.4, 0, 18.9))
	_poster("СДАЛ СМЕНУ, ПРОВЕРЬ:\nВСЕ ЛИ ПАЛЬЦЫ НА МЕСТЕ", Vector3(-26.80, 2.2, 24.4), PI / 2.0, 1.4, 26)
	_litter(r, 14)


func _shelf(at: Vector3, turn: float) -> void:
	_put("workshelf", [[Vector3(1.9, 0.04, 0.45), Vector3(0, 0.30, 0), "iron"], [Vector3(1.9, 0.04, 0.45), Vector3(0, 0.95, 0), "iron"], [Vector3(1.9, 0.04, 0.45), Vector3(0, 1.60, 0), "iron"], [Vector3(0.05, 2.0, 0.05), Vector3(-0.93, 1.0, 0.2), "iron"], [Vector3(0.05, 2.0, 0.05), Vector3(0.93, 1.0, 0.2), "iron"], [Vector3(0.05, 2.0, 0.05), Vector3(-0.93, 1.0, -0.2), "iron"], [Vector3(0.05, 2.0, 0.05), Vector3(0.93, 1.0, -0.2), "iron"],
		[Vector3(0.40, 0.26, 0.32), Vector3(-0.62, 0.45, 0), "boards"], [Vector3(0.14, 0.24, 0.14), Vector3(-0.1, 0.44, 0.02), "red", Vector3.ZERO, "o"], [Vector3(0.34, 0.20, 0.30), Vector3(0.52, 0.42, 0), "van"], [Vector3(0.09, 0.17, 0.09), Vector3(-0.72, 1.06, 0.05), "tin", Vector3.ZERO, "o"], [Vector3(0.09, 0.17, 0.09), Vector3(-0.50, 1.06, -0.04), "tin", Vector3.ZERO, "o"], [Vector3(0.16, 0.10, 0.16), Vector3(-0.12, 1.02, 0), "black", Vector3.ZERO, "o"],
		[Vector3(0.42, 0.18, 0.30), Vector3(0.05, 1.72, 0), "paper"], [Vector3(0.11, 0.28, 0.11), Vector3(0.62, 1.76, 0), "van", Vector3.ZERO, "o"]], at, turn)


func _depot() -> void:
	var r := _shed("Склад ГСМ", {"w": [_gap(3.5)], "e": [[2.4, 4.6, 2.0, 2.8]]}, 3.4)
	_sign("Склад ГСМ", Vector3(r.position.x - 0.2, 3.1, r.position.y + 3.5), -PI / 2.0)
	for i in 9:                                       # бочки рядами, две упали
		var at := Vector3(19.0 + (i % 5) * 0.72, 0.05, 38.2 - (i / 5) * 0.72)
		_put("barrel%d" % (i % 3), [[Vector3(0.29, 0.88, 0.29), Vector3(0, 0.44, 0), ["red", "van", "rust"][i % 3], Vector3.ZERO, "o"], [Vector3(0.305, 0.035, 0.305), Vector3(0, 0.29, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.305, 0.035, 0.305), Vector3(0, 0.59, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.30, 0.03, 0.30), Vector3(0, 0.875, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.035, 0.03, 0.035), Vector3(0.16, 0.90, 0.05), "tin", Vector3.ZERO, "o"]], at, i * 1.3)
	_put("barrel_down", [[Vector3(0.29, 0.88, 0.29), Vector3(0, 0.30, 0), "rust", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.305, 0.035, 0.305), Vector3(0, 0.30, 0.15), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.305, 0.035, 0.305), Vector3(0, 0.30, -0.15), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.9, 0.006, 0.7), Vector3(0.4, 0.012, 0.6), "black", Vector3.ZERO, "o"]], Vector3(23.6, 0.05, 36.3), 0.7)
	_put("tankrack", [[Vector3(0.62, 1.9, 0.62), Vector3(0, 1.55, 0), "paint", Vector3(0, 0, PI / 2), "o"], [Vector3(0.08, 0.95, 1.2), Vector3(-0.6, 0.5, 0), "iron"], [Vector3(0.08, 0.95, 1.2), Vector3(0.6, 0.5, 0), "iron"], [Vector3(0.04, 0.4, 0.04), Vector3(-0.3, 0.85, 0.5), "iron", Vector3.ZERO, "o"], [Vector3(0.07, 0.03, 0.07), Vector3(-0.3, 0.80, 0.56), "red", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.9, 0.16, 0.02), Vector3(0, 1.55, 0.63), "paper"]], Vector3(21.0, 0.05, 32.95))
	_shelf(Vector3(25.55, 0.05, 36.6), -PI / 2.0)
	_poster("НЕ КУРИТЬ\nНЕ ШУМЕТЬ", Vector3(25.8, 2.1, 33.9), -PI / 2.0, 1.3, 34)
	_litter(r, 9)


func _pumphouse() -> void:
	var r := _shed("Насосная", {"s": [_gap(4.5)], "n": _rows(0, 9, 4.5, 2.2, 1.4, 2.8), "w": [[2.6, 5.4, 1.4, 2.8]]}, 4.0)
	_sign("Насосная", Vector3(r.position.x + 4.5, 3.6, r.end.y + 0.2), 0.0)
	for x in [35.2, 39.6]:                            # два насоса на фундаменте
		_box(Vector3(2.2, 0.35, 1.5), Vector3(x, 0.20, -43.6), "concrete")
		_put("bigpump", [[Vector3(0.52, 0.34, 0.52), Vector3(-0.45, 0.62, 0), "paint", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.20, 0.42, 0.20), Vector3(-0.45, 0.62, 0), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.33, 0.85, 0.33), Vector3(0.42, 0.55, 0), "van", Vector3(0, 0, PI / 2), "o"], [Vector3(0.36, 0.05, 0.36), Vector3(0.02, 0.55, 0), "iron", Vector3(0, 0, PI / 2), "o"], [Vector3(0.26, 0.20, 0.24), Vector3(0.42, 0.95, 0), "iron"], [Vector3(0.14, 2.4, 0.14), Vector3(-0.45, 2.1, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.21, 0.05, 0.21), Vector3(-0.45, 1.25, 0), "iron", Vector3.ZERO, "o"], [Vector3(0.21, 0.05, 0.21), Vector3(-0.45, 2.4, 0), "iron", Vector3.ZERO, "o"]], Vector3(x, 0.375, -43.6))
		_box(Vector3(1.9, 1.1, 1.0), Vector3(x, 0.9, -43.6), HIDDEN)
	_tube(Vector3(33.3, 3.5, -43.6), Vector3(41.8, 3.5, -43.6), 0.17, "iron")
	_tube(Vector3(37.5, 1.15, -45.7), Vector3(37.5, 3.5, -43.6), 0.12, "rust")
	_put("tray", [[Vector3(1.6, 0.10, 0.9), Vector3(0, 0.05, 0), "iron"], [Vector3(1.5, 0.02, 0.8), Vector3(0, 0.10, 0), "black"]], Vector3(35.0, 0.05, -40.0), 0.2)
	_shelf(Vector3(41.55, 0.05, -40.4), -PI / 2.0)
	_poster("ВОДУ НЕ СЛУШАТЬ", Vector3(33.2, 2.2, -39.2), PI / 2.0, 1.4, 34)
	_litter(r, 9)


# --- Дела руками: всё, что крутят, тянут, качают и вставляют --------------------------------

## Маховик: обод, спицы, ступица. Ось смотрит на игрока.
func _wheel(r: float, skin := "red") -> Array:
	var out := []
	for i in 16:
		var a := i * TAU / 16.0
		out.append([Vector3(r * 0.42, r * 0.17, r * 0.17), Vector3(cos(a) * r, sin(a) * r, 0), skin, Vector3(0, 0, a + PI / 2.0)])
	for i in 3:
		out.append([Vector3(r * 1.9, r * 0.13, r * 0.09), Vector3.ZERO, skin, Vector3(0, 0, i * PI / 3.0)])
	out.append([Vector3(r * 0.24, r * 0.40, r * 0.24), Vector3.ZERO, "tin", Vector3(PI / 2, 0, 0), "o"])
	return out


func _rod(long: float, skin := "red") -> Array:
	return [[Vector3(0.016, long, 0.016), Vector3(0, long / 2.0, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.030, 0.12, 0.024), Vector3(0, long, 0), skin, Vector3.ZERO, "o"], [Vector3(0.035, 0.03, 0.035), Vector3.ZERO, "iron", Vector3(0, 0, PI / 2), "o"]]


var gauges: Array = []         # [стрелка, только для одного]

## Манометр с зелёной зоной. solo: этот работает, только когда играешь один.
func _gauge(at: Vector3, turn: float, solo: bool) -> void:
	var root := _put("gauge_face", [[Vector3(0.20, 0.05, 0.20), Vector3.ZERO, "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.178, 0.004, 0.178), Vector3(0, 0, 0.027), "paper", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.03, 0.5, 0.03), Vector3(0, -0.40, -0.02), "iron", Vector3.ZERO, "o"]], at, turn)
	for i in 21:                                     # шкала
		var a := lerpf(2.2, -2.2, i / 20.0)
		var tick := _put("gauge_tick%d" % (i % 5), [[Vector3(0.004, 0.026 if i % 5 == 0 else 0.014, 0.002), Vector3(0, 0.150, 0.031), "black"]], Vector3.ZERO)
		tick.reparent(root, false)
		tick.transform = Transform3D(Basis(Vector3.BACK, a), Vector3.ZERO)
	var zone := MeshInstance3D.new()
	zone.mesh = Look.prop("gauge_zone", [[Vector3(0.050, 0.022, 0.002), Vector3(0, 0.128, 0.031), "lampgreen"]])
	root.add_child(zone)
	var needle := MeshInstance3D.new()
	needle.mesh = Look.prop("gauge_needle", [[Vector3(0.008, 0.150, 0.003), Vector3(0, 0.060, 0.036), "red"], [Vector3(0.018, 0.012, 0.018), Vector3(0, 0, 0.034), "black", Vector3(PI / 2, 0, 0), "o"]])
	root.add_child(needle)
	gauges.append({"needle": needle, "zone": zone, "solo": solo, "shake": 0.0})


func _works() -> void:
	var W: Node = _w.main.work
	var K = preload("res://scripts/work_part.gd").Kind
	# Столовая: осмотреть по-настоящему
	W.add("kettle", K.SEARCH, spots["tea"] + Vector3(0, 0.12, 0), 0.0, Vector3(0.32, 0.34, 0.32), {"label": "чайник", "verb": "держи E, чтобы проверить", "todo": "Проверить чайник", "amount": 1.0, "sound": "drop_mug_0", "noise": 0.0})
	W.add("card", K.TOUCH, Vector3(-34.4, 0.87, 26.86), 0.0, Vector3(0.40, 0.20, 0.36), {"label": "перевернуть карточку", "todo": "Прочитать карточки на столе", "sound": "paper", "noise": 0.0})
	W.add("knob", K.TURN, spots["music"] + Vector3(0.0, 0.03, -0.16), PI, Vector3(0.50, 0.34, 0.30), {"label": "приёмник", "todo": "Покрутить приёмник", "amount": 1.0, "axis": Vector3.BACK, "hand": Vector3(0.02, 0, 0.03), "sound": "click", "noise": 0.0}, [], [[Vector3(0.032, 0.035, 0.030), Vector3.ZERO, "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.006, 0.03, 0.006), Vector3(0, 0.02, 0.018), "black"]], Vector3(0, 0, 0.10))
	# Карманы на вешалке
	for i in 4:
		var n: int = [1, 5, 8, 12][i]
		W.add("pocket%d" % (i + 1), K.SEARCH, Vector3(-39.10, 1.18, 17.4 + n * 0.32), -PI / 2.0, Vector3(0.30, 0.90, 0.26), {"label": "карманы", "todo": "Обыскать карманы курток", "amount": 1.6, "sound": "rustle", "noise": 0.0})
	W.add("store_lock", K.TURN, Vector3(-35.62, 1.08, -0.30), -PI / 2.0, Vector3(0.30, 0.34, 0.16), {"label": "навесной замок", "todo": "Отпереть склад ключом или уйти", "amount": 1.2, "axis": Vector3.BACK, "hand": Vector3(0, -0.02, 0.05), "gone": true, "noise": 6.0}, [], [[Vector3(0.085, 0.095, 0.035), Vector3(0, -0.02, 0), "iron"], [Vector3(0.010, 0.07, 0.010), Vector3(-0.026, 0.055, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.010, 0.07, 0.010), Vector3(0.026, 0.055, 0), "tin", Vector3.ZERO, "o"], [Vector3(0.060, 0.012, 0.012), Vector3(0, 0.088, 0), "tin"], [Vector3(0.007, 0.05, 0.007), Vector3(0, -0.03, 0.040), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.030, 0.030, 0.006), Vector3(0, -0.03, 0.070), "tin"]])
	# Генератор: лицо смотрит на север
	var z := 21.84
	W.add("fuel_cap", K.TURN, Vector3(33.75, 1.16, z), PI, Vector3(0.30, 0.30, 0.34), {"label": "крышка бака", "todo": "Открутить крышку бака", "amount": 2.0, "axis": Vector3.BACK, "hand": Vector3(0.05, 0, 0.03), "gone": true}, [[Vector3(0.052, 0.16, 0.052), Vector3(0, 0, 0.05), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.09, 0.02, 0.09), Vector3(0, 0, 0.01), "tin", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.30, 0.05, 0.006), Vector3(0, 0.15, 0.008), "paper"]],
		[[Vector3(0.068, 0.035, 0.064), Vector3.ZERO, "red", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.12, 0.022, 0.024), Vector3(0, 0, 0.025), "red"]], Vector3(0, 0, 0.15))
	W.add("fuel_in", K.POUR, Vector3(33.75, 1.16, z), PI, Vector3(0.44, 0.44, 0.40), {"label": "горловина бака", "todo": "Залить топливо", "late": true, "need": "fuel", "amount": 5.5, "sound": "work_pour", "noise": 6.0}, [], [], Vector3(0, 0, 0.16))
	W.add("fuel_valve", K.TURN, Vector3(33.10, 0.62, z), PI, Vector3(0.34, 0.34, 0.24), {"label": "вентиль топлива", "todo": "Открыть вентиль топлива", "amount": 2.0, "axis": Vector3.BACK, "hand": Vector3(0.10, 0, 0.02)}, [[Vector3(0.022, 0.10, 0.022), Vector3(0, 0, 0.04), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.025, 0.9, 0.025), Vector3(0, 0, 0.015), "rust", Vector3(0, 0, PI / 2), "o"]], _wheel(0.10), Vector3(0, 0, 0.10))
	W.add("primer", K.PUMP, Vector3(32.45, 0.42, z), PI, Vector3(0.30, 0.60, 0.34), {"label": "ручной насос", "todo": "Качать насос и держать давление", "amount": 5.0, "leak": 0.075, "axis": Vector3.RIGHT, "angle": 0.95, "hand": Vector3(0, 0.30, 0), "sound": "work_pump", "noise": 9.0}, [[Vector3(0.055, 0.20, 0.055), Vector3(0, 0.02, 0.06), "iron", Vector3.ZERO, "o"], [Vector3(0.16, 0.05, 0.12), Vector3(0, -0.09, 0.05), "iron"]], _rod(0.32), Vector3(0, 0.12, 0.07))
	W.add("crank_in", K.SLOT, Vector3(31.10, 0.82, z), PI, Vector3(0.34, 0.34, 0.26), {"label": "пусковую рукоятку", "todo": "Вставить пусковую рукоятку", "need": "crank", "shows": "crank", "sound": "click"}, [[Vector3(0.075, 0.05, 0.075), Vector3(0, 0, 0.02), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.030, 0.07, 0.030), Vector3(0, 0, 0.03), "tin", Vector3(PI / 2, 0, 0), "o"]])
	W.add("battery_in", K.SLOT, Vector3(30.95, 0.30, z), PI, Vector3(0.70, 0.60, 0.50), {"label": "аккумулятор", "todo": "Подключить аккумулятор к генератору", "need": "battery", "sound": "work_done"}, [[Vector3(0.62, 0.04, 0.36), Vector3(0, -0.24, 0.20), "iron"], [Vector3(0.03, 0.34, 0.36), Vector3(-0.30, -0.08, 0.20), "iron"], [Vector3(0.03, 0.34, 0.36), Vector3(0.30, -0.08, 0.20), "iron"], [Vector3(0.012, 0.42, 0.012), Vector3(-0.14, 0.14, 0.10), "red", Vector3(0.3, 0, 0.2), "o"], [Vector3(0.012, 0.42, 0.012), Vector3(0.14, 0.14, 0.10), "black", Vector3(0.3, 0, -0.2), "o"]], [], Vector3(0, -0.09, 0.20))
	var crank = W.add("crank", K.CRANK, Vector3(31.10, 0.82, z), PI, Vector3(0.44, 0.44, 0.40), {"label": "рукоятка", "todo": "Раскрутить генератор, пока друг качает", "late": true, "pair": "primer", "amount": 16.0, "axis": Vector3.BACK, "hand": Vector3(0, 0.136, 0.10), "sound": "work_crank", "noise": 15.0}, [], [], Vector3(0, 0, 0.21))
	var cm := MeshInstance3D.new()
	cm.mesh = Things.model("crank")
	cm.rotation.y = PI
	crank.mover.add_child(cm)
	crank.mover.visible = false
	# Щит: предохранители и рубильники
	_put("fusebox", [[Vector3(0.62, 0.36, 0.09), Vector3(0, 0, -0.03), "iron"], [Vector3(0.56, 0.30, 0.02), Vector3(0, 0, 0.02), "black"], [Vector3(0.40, 0.05, 0.01), Vector3(0, 0.21, 0.0), "paper"]], Vector3(36.35, 1.42, 24.70), PI)
	for i in 3:
		W.add("fuse%d" % (i + 1), K.SLOT, Vector3(36.35 - (i - 1) * 0.18, 1.42, 24.63), PI, Vector3(0.17, 0.32, 0.22), {"label": "предохранитель", "todo": "Вставить предохранители в коробку у щита", "need": "fuse", "sound": "click"}, [[Vector3(0.05, 0.03, 0.05), Vector3(0, 0.085, 0), "tin"], [Vector3(0.05, 0.03, 0.05), Vector3(0, -0.085, 0), "tin"]])
	for i in 6:
		var k = W.add("knife%d" % (i + 1), K.PULL, knives[i].position - Vector3.UP * _w.base_y, 0.0, Vector3(0.18, 0.50, 0.26), {"label": "рубильник %d" % (i + 1), "todo": "Опустить рубильники по порядку. Порядок на плане", "axis": Vector3.RIGHT, "angle": 1.15, "hand": Vector3(0, 0.24, 0.0), "sound": "click"})
		k.mover = knives[i]
		k.setup()
	# Насосная: вода для лифта
	W.add("water_valve", K.DIAL, Vector3(37.5, 1.15, -45.55), 0.0, Vector3(0.80, 0.80, 0.34), {"label": "главная задвижка", "todo": "Настроить давление воды: насосная. Манометр у лифта", "amount": 4.0, "axis": Vector3.BACK, "hand": Vector3(0.28, 0, 0.03), "noise": 13.0}, [[Vector3(0.10, 0.24, 0.10), Vector3(0, 0, 0.04), "iron", Vector3(PI / 2, 0, 0), "o"], [Vector3(0.17, 0.9, 0.17), Vector3(0, -0.5, -0.02), "iron", Vector3.ZERO, "o"]], _wheel(0.28), Vector3(0, 0, 0.20))
	# Лифт: тормоз, рычаг, заклинивший трос, дверь кабины
	var h := LIFT_HALF + 0.25
	var left := LIFT + Vector3(-h - 1.1, 0, h + 0.4)
	_put("winch", [[Vector3(0.44, 0.95, 0.40), Vector3(0, 0.475, 0), "van"], [Vector3(0.50, 0.05, 0.46), Vector3(0, 0.97, 0), "iron"], [Vector3(0.05, 0.40, 0.05), Vector3(0, 1.18, -0.05), "iron", Vector3.ZERO, "o"]], left)
	W.add("brake", K.HOLD, left + Vector3(0, 0.62, 0.21), 0.0, Vector3(0.50, 0.50, 0.26), {"label": "тормоз лебёдки", "todo": "Держать тормоз лебёдки", "angle": 2.2, "leak": 0.9, "axis": Vector3.BACK, "hand": Vector3(0.16, 0, 0.02), "noise": 13.0}, [[Vector3(0.03, 0.10, 0.03), Vector3(0, 0, 0.03), "iron", Vector3(PI / 2, 0, 0), "o"]], _wheel(0.17), Vector3(0, 0, 0.09))
	# Манометр у лифта: по нему друг в насосной узнаёт, крутить ещё или хватит
	_gauge(left + Vector3(0, 1.52, 0.02), 0.0, false)
	_gauge(Vector3(36.6, 1.65, -45.70), 0.0, true)
	W.add("jam", K.PULL, left + Vector3(0, 1.0, 0.05), 0.0, Vector3(0.34, 0.80, 0.40), {"label": "рычаг лебёдки", "todo": "Лифт застрял! Дёрнуть рычаг лебёдки", "axis": Vector3.RIGHT, "angle": 1.0, "hand": Vector3(0, 0.50, 0), "sound": "work_pull", "noise": 18.0}, [], _rod(0.52, "black"), Vector3(0, 0.0, 0.08))
	W.add("lever", K.PULL, spots["lever"] - Vector3.UP * 1.1 + Vector3(0, 1.18, 0.05), 0.0, Vector3(0.36, 0.80, 0.42), {"label": "рычаг вызова", "todo": "Опустить рычаг, пока друг держит тормоз", "pair": "brake", "axis": Vector3.RIGHT, "angle": 1.0, "hand": Vector3(0, 0.52, 0), "sound": "work_pull", "noise": 13.0}, [], _rod(0.55), Vector3(0, 0, 0.05))
	W.add("cage_door", K.PULL, LIFT + Vector3(LIFT_HALF - 0.45, 1.45, LIFT_HALF - 0.40), PI, Vector3(0.40, 0.90, 0.40), {"label": "решётка кабины", "todo": "Все в кабину. Потом опустить решётку", "axis": Vector3.RIGHT, "angle": 1.1, "hand": Vector3(0, 0.40, 0), "sound": "work_pull", "noise": 0.0}, [], _rod(0.42), Vector3(0, -0.25, 0.0))


func _works_booth() -> void:
	var W: Node = _w.main.work
	var K = preload("res://scripts/work_part.gd").Kind
	var r: Rect2 = PLACES["Радиорубка"]
	var p := Vector3(r.end.x - 0.9, 0, r.get_center().y - 0.6)
	W.add("rack_power", K.PULL, p + Vector3(-0.42, 0.98, -1.15), -PI / 2.0, Vector3(0.30, 0.44, 0.30), {"label": "тумблер питания", "todo": "Подать питание на аппаратуру", "axis": Vector3.RIGHT, "angle": 1.2, "hand": Vector3(0, 0.16, 0), "sound": "work_pull", "noise": 5.0}, [[Vector3(0.12, 0.10, 0.10), Vector3(0, -0.04, 0), "iron"]], _rod(0.17, "black"), Vector3(0, 0.02, 0.0))
	W.add("reel_on", K.SLOT, p + Vector3(-0.40, 1.10, 0.80), -PI / 2.0, Vector3(0.62, 0.22, 0.40), {"label": "бобину № 41", "todo": "Поставить бобину № 41 на магнитофон", "need": "reel", "sound": "click", "noise": 3.0})
	W.add("reel_thread", K.TURN, p + Vector3(-0.40, 1.10, 0.80), -PI / 2.0, Vector3(0.62, 0.24, 0.42), {"label": "плёнка", "todo": "Заправить плёнку: крутить бобину", "late": true, "amount": 2.0, "axis": Vector3.UP, "hand": Vector3(0.08, 0.02, 0), "sound": "work_thread", "noise": 3.0}, [], [], Vector3(0, 0.02, 0))
	W.add("play", K.PULL, p + Vector3(-0.62, 1.03, 1.10), -PI / 2.0, Vector3(0.26, 0.26, 0.26), {"label": "клавиша пуска", "todo": "Включить запись", "axis": Vector3.RIGHT, "angle": 0.6, "hand": Vector3(0, 0.05, 0), "sound": "click", "noise": 3.0}, [], [[Vector3(0.05, 0.05, 0.03), Vector3(0, 0.02, 0), "red"]])
