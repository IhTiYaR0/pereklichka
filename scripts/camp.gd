extends "res://scripts/builder.gd"
## Лагерь «Пайнвуд». Где что стоит и из чего сделано. Преграды простые,
## поверх них украшения: крыши, рамы, двери, мебель. Они проходам не мешают.
## Север (ворота) это -Z, юг (тропа, начало игры) это +Z. Размеры в метрах.

# Имя: прямоугольник на земле (x, z, ширина, глубина)
const PLACES := {
	"Площадь": Rect2(-13, -10, 26, 20),
	"Радиорубка": Rect2(-3.5, -24, 7, 6),
	"Спальня": Rect2(-65, -8, 18, 8),
	"Столовая": Rect2(42, -12, 16, 10),
	"Клуб": Rect2(36, -62, 14, 12),
	"Медпункт": Rect2(-26, -50, 8, 6),
	"Генератор": Rect2(-62, -54, 5, 5),
	"Домик 1": Rect2(-30, 38, 6, 6),
	"Домик 2": Rect2(-50, 30, 6, 6),
	"Домик 3": Rect2(-72, 42, 6, 6),
	"Домик 4": Rect2(-46, 62, 6, 6),
	"Детская площадка": Rect2(24, 20, 12, 10),
	"Баня": Rect2(28, 66, 6, 5),
	"Озеро": Rect2(40, 44, 50, 38),
}
const PATHS := [              # тропинки: от точки до точки
	[Vector2(0, 92), Vector2(0, 10)], [Vector2(0, -10), Vector2(0, -18)], [Vector2(7, -10), Vector2(7, -28)], [Vector2(7, -28), Vector2(0, -38)], [Vector2(0, -38), Vector2(0, -98)],
	[Vector2(-13, 1), Vector2(-56, 3)], [Vector2(-56, 3), Vector2(-56, 38)], [Vector2(-56, 38), Vector2(-47, 38)],
	[Vector2(0, 47), Vector2(-27, 46)], [Vector2(-27, 46), Vector2(-47, 38)], [Vector2(-56, 38), Vector2(-69, 50)], [Vector2(-27, 46), Vector2(-43, 70)],
	[Vector2(-13, -7), Vector2(-59.5, -47)], [Vector2(-22, -42), Vector2(0, -38)], [Vector2(13, -4), Vector2(42, -7)], [Vector2(7, -28), Vector2(43, -48)],
	[Vector2(12, 10), Vector2(26, 22)], [Vector2(32, 30), Vector2(51, 56)], [Vector2(0, 73), Vector2(31, 73)],
]
const SPEAKERS: Array[Vector3] = [Vector3(-32, 0, -26), Vector3(32, 0, -32), Vector3(-18, 0, 28), Vector3(20, 0, 50)]
const PIER := Rect2(50, 56, 2.4, 14)

var item_spots: Array[Vector3] = []
var item_places: Array[String] = []
var board := Vector3.ZERO     # доска со списком отряда
var console := Vector3.ZERO   # пульт в рубке
var beds: Array[Vector3] = [] # кровати в спальне, 12 штук


func build(world: Node3D) -> void:
	_w = world
	_square()
	_booth()
	_dormitory()
	_canteen()
	_generator()
	for i in 4:
		_cabin(PLACES["Домик %d" % (i + 1)], i)
	_club()
	_medical()
	_bath()
	_playground()
	_lake()
	for s in SPEAKERS:
		_speaker(s)


## Здесь нельзя сажать деревья.
static func is_reserved(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for r: Rect2 in PLACES.values():
		if r.grow(1.6).has_point(q):
			return true
	for line in PATHS:
		if Geometry2D.get_closest_point_to_segment(q, line[0], line[1]).distance_to(q) < 2.0:
			return true
	return SPEAKERS.any(func(s): return Vector2(s.x, s.z).distance_to(q) < 1.8)


static func place_at(p: Vector3) -> String:
	for n: String in PLACES:
		if PLACES[n].grow(0.5).has_point(Vector2(p.x, p.z)):
			return n
	return "Лес"


func _spot(x: float, z: float) -> void:
	_box(Vector3(0.5, 0.6, 0.5), Vector3(x, 0.3, z), WOOD)
	item_spots.append(Vector3(x, 0.72, z))
	item_places.append(place_at(Vector3(x, 0, z)))


# --- Места ----------------------------------------------------------------

## Тропинки рисуем на земле: r насколько вытоптано, g где дом и трава не растёт.
static func ground_mask(side: float, half: float) -> Image:
	var n := int(side)
	var k := n / (half * 2.0)                        # точек на метр
	var data := PackedByteArray()
	data.resize(n * n * 2)
	var put := func(area: Rect2, value: Callable, channel: int) -> void:
		for y in range(maxi(0, int((area.position.y + half) * k)), mini(n, int((area.end.y + half) * k) + 1)):
			for x in range(maxi(0, int((area.position.x + half) * k)), mini(n, int((area.end.x + half) * k) + 1)):
				var v: float = value.call(Vector2((x + 0.5) / k - half, (y + 0.5) / k - half))
				var at := (y * n + x) * 2 + channel
				data[at] = maxi(data[at], int(clampf(v, 0.0, 1.0) * 255.0))
	for line in PATHS:
		var area := Rect2(line[0], Vector2.ZERO).expand(line[1]).grow(3.0)
		put.call(area, func(p): return 1.0 - smoothstep(0.6, 2.4, Geometry2D.get_closest_point_to_segment(p, line[0], line[1]).distance_to(p)), 0)
	for title: String in PLACES:
		var r: Rect2 = PLACES[title]
		if title == "Озеро":
			var c := r.get_center()
			put.call(r.grow(4.0), func(p): return 1.25 - ((p - c) / (r.size / 2.0)).length(), 1)
			put.call(r.grow(4.0), func(p): return 3.2 - 2.4 * ((p - c) / (r.size / 2.0)).length(), 0)
			continue
		var open: bool = title in ["Площадь", "Детская площадка"]
		var edge := func(p: Vector2) -> float:
			var d := (p - r.get_center()).abs() - r.size / 2.0
			return 1.0 - smoothstep(0.0, 2.2, Vector2(maxf(d.x, 0), maxf(d.y, 0)).length())
		put.call(r.grow(2.4), func(p): return edge.call(p) * (0.9 if open else 0.75), 0)
		if not open:
			put.call(r.grow(0.3), func(_p): return 1.0, 1)
	return Image.create_from_data(n, n, false, Image.FORMAT_RG8, data)


func _square() -> void:
	_box(Vector3(0.14, 8, 0.14), Vector3(0, 4, 0), IRON)                      # флагшток
	_box(Vector3(1.2, 0.25, 1.2), Vector3(0, 0.12, 0), PALE, false)
	for x in [-8.0, 8.0]:
		for z in [-4.0, 4.0]:
			_bench(Vector3(x, 0, z), 2.6, PI / 2.0)
	board = Vector3(-7.0, 1.1, -8.2)                                          # доска со списком отряда
	_box(Vector3(3.0, 2.2, 0.15), board, PALE)
	_sign("Список отряда", board + Vector3(0, 0.75, 0.1), 0.0)


func _booth() -> void:
	var r: Rect2 = PLACES["Радиорубка"]
	_house(r, PALE, "Радиорубка", {"s": [_window(2.0, 2.4)], "e": [_door(2.0)], "w": [_window(3.0)]})
	_box(Vector3(3.2, 0.85, 0.8), Vector3(r.position.x + 2.0, 0.425, r.end.y - 0.7), IRON)       # пульт
	var parts := [[Vector3(2.6, 0.5, 0.3), Vector3(0, 1.08, 0.22), IRON, Vector3(0.25, 0, 0)], [Vector3(0.05, 0.3, 0.05), Vector3(0.35, 1.0, -0.2), "black", Vector3(0.3, 0, 0)],
		[Vector3(0.09, 0.14, 0.09), Vector3(0.35, 1.17, -0.25), "black"], [Vector3(0.5, 0.03, 0.36), Vector3(-0.7, 0.87, -0.12), SHEET, Vector3(0, 0.2, 0)]]
	for i in 10:
		parts.append([Vector3(0.07, 0.07, 0.06), Vector3(-1.1 + i * 0.24, 1.0 + 0.14 * (i % 2), 0.05), "black"])
	_put("desk", parts, Vector3(r.position.x + 2.0, 0, r.end.y - 0.7))
	_w.add_lamp(Vector3(r.position.x + 3.2, 1.28, r.end.y - 0.66))
	console = Vector3(r.position.x + 2.0, 0.9, r.end.y - 0.7)
	_box(Vector3(0.5, 0.5, 0.5), Vector3(r.position.x + 2.0, 0.25, r.end.y - 1.8), WOOD)
	_box(Vector3(1.6, 2.2, 0.5), Vector3(r.position.x + 1.4, 1.1, r.position.y + 0.45), IRON)    # шкаф с плёнками
	_box(Vector3(0.2, 9.0, 0.2), Vector3(r.position.x - 0.8, 4.5, r.position.y - 0.8), IRON)     # антенна


func _dormitory() -> void:
	var r: Rect2 = PLACES["Спальня"]
	_house(r, PALE, "Спальня", {"s": [_window(3.0), _door(9.0), _window(15.0)], "n": [_window(4.5), _window(9.0), _window(13.5)], "e": [_door(4.0)]})
	for i in 6:                                                               # 12 кроватей, проход между рядами
		var x := r.position.x + 1.4 + i * 2.7
		_bed(Vector3(x, 0, r.position.y + 1.3))
		if absf(x - (r.position.x + 9.0)) > 1.5:
			_bed(Vector3(x, 0, r.end.y - 1.3))
	_bed(Vector3(r.position.x + 7.0, 0, r.end.y - 1.3))
	_spot(r.position.x + 5.0, r.position.y + 4.0)
	for b in _dorm_beds:
		beds.append(b + Vector3.UP * 0.58)


var _dorm_beds: Array[Vector3] = []


func _bed(p: Vector3) -> void:
	if PLACES["Спальня"].has_point(Vector2(p.x, p.z)):
		_dorm_beds.append(p)
	_bed_at(p, 0.0 if PLACES.values().any(func(r): return r.has_point(Vector2(p.x, p.z)) and p.z < r.get_center().y) else PI)


func _canteen() -> void:
	var r: Rect2 = PLACES["Столовая"]
	_house(r, BRICK, "Столовая", {"w": [_door(5.0)], "s": [_window(3.5), _window(8.0), _window(12.5)], "n": [_door(13.5), _window(4.0)]})
	for x in [3.6, 7.6]:
		for z in [2.4, 7.4]:
			_table(Vector3(r.position.x + x, 0, r.position.y + z))
	_box(Vector3(0.8, 1.0, 6.4), Vector3(r.position.x + 11.0, 0.5, r.position.y + 6.6), IRON)    # раздача
	_spot(r.position.x + 13.2, r.position.y + 6.5)


func _generator() -> void:
	var r: Rect2 = PLACES["Генератор"]
	_house(r, IRON, "Генератор", {"s": [_door(2.5)]})
	_box(Vector3(2.4, 1.3, 1.2), Vector3(r.position.x + 1.7, 0.65, r.position.y + 1.1), IRON)
	_spot(r.position.x + 1.0, r.position.y + 3.4)


func _cabin(r: Rect2, i: int) -> void:
	_house(r, WOOD, "Домик %d" % (i + 1), {"s": [_door(3.0)], "w": [_window(3.0)], "e": [_window(3.0)]})
	for x in [0.9, 5.1]:
		_bed(Vector3(r.position.x + x, 0, r.position.y + 1.3))
	_spot(r.position.x + 2.6, r.position.y + 1.0)


func _club() -> void:
	var r: Rect2 = PLACES["Клуб"]
	_house(r, BRICK, "Клуб", {"s": [_door(7.0)], "w": [_window(3.0), _window(9.0)], "e": [_door(9.0)]})
	_box(Vector3(8.0, 0.7, 2.6), Vector3(r.position.x + 6.0, 0.35, r.position.y + 1.6), WOOD)     # сцена
	for z in 3:
		for x in [3.4, 10.4]:
			_bench(Vector3(r.position.x + x, 0, r.position.y + 5.0 + z * 1.9), 4.0, 0.0)
	_spot(r.position.x + 12.2, r.position.y + 1.4)


func _medical() -> void:
	var r: Rect2 = PLACES["Медпункт"]
	_house(r, PALE, "Медпункт", {"s": [_door(4.0)], "w": [_window(3.0)], "e": [_window(3.0)]})
	for x in [1.0, 7.0]:
		_bed(Vector3(r.position.x + x, 0, r.position.y + 1.3))
	_box(Vector3(1.8, 2.0, 0.5), Vector3(r.position.x + 4.0, 1.0, r.position.y + 0.45), PALE)
	_spot(r.position.x + 1.1, r.position.y + 4.6)


func _bath() -> void:
	var r: Rect2 = PLACES["Баня"]
	_house(r, WOOD, "Баня", {"s": [_door(3.0)]})
	_box(Vector3(5.4, 0.5, 0.8), Vector3(r.get_center().x, 0.25, r.position.y + 0.6), WOOD)
	_spot(r.position.x + 0.9, r.position.y + 3.2)


func _playground() -> void:
	var r: Rect2 = PLACES["Детская площадка"]
	var c := r.get_center()
	for x in [-2.2, 2.2]:                                                     # качели
		_box(Vector3(0.14, 2.6, 0.14), Vector3(c.x + x, 1.3, c.y - 2.5), IRON)
	_box(Vector3(4.6, 0.12, 0.12), Vector3(c.x, 2.6, c.y - 2.5), IRON, false)
	for x in [-1.0, 1.0]:
		_box(Vector3(0.6, 0.06, 0.3), Vector3(c.x + x, 0.55, c.y - 2.5), WOOD, false)
		for s in [-0.27, 0.27]:
			_box(Vector3(0.03, 2.0, 0.03), Vector3(c.x + x + s, 1.57, c.y - 2.5), IRON, false)
	_box(Vector3(2.6, 0.35, 2.6), Vector3(c.x + 3.0, 0.17, c.y + 2.6), WOOD)  # песочница
	_box(Vector3(1.0, 1.7, 1.0), Vector3(c.x - 3.4, 0.85, c.y + 2.6), HIDDEN)  # горка
	var parts := [[Vector3(1.0, 0.06, 1.0), Vector3(0, 1.67, 0), WOOD], [Vector3(0.62, 0.04, 2.5), Vector3(0, 0.88, -1.45), IRON, Vector3(-0.72, 0, 0)]]
	for x in [-0.46, 0.46]:
		for z in [-0.46, 0.46]:
			parts.append([Vector3(0.07, 2.5, 0.07), Vector3(x, 1.25, z), IRON])
		parts.append([Vector3(0.05, 0.05, 1.0), Vector3(x, 2.45, 0), IRON])
		parts.append([Vector3(0.04, 0.16, 2.5), Vector3(x * 0.72, 0.95, -1.42), IRON, Vector3(-0.72, 0, 0)])
	for i in 5:
		parts.append([Vector3(0.9, 0.05, 0.07), Vector3(0, 0.3 + i * 0.3, 0.5), WOOD])
	_put("slide", parts, Vector3(c.x - 3.4, 0, c.y + 2.6))
	_spot(c.x, c.y + 0.8)


func _lake() -> void:
	var r: Rect2 = PLACES["Озеро"]
	var water := MeshInstance3D.new()                                         # мелко, можно зайти
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	water.mesh = disc
	var m: StandardMaterial3D = _w._mat(Color(0.02, 0.032, 0.038))
	m.roughness = 0.12
	m.metallic_specular = 0.8
	water.material_override = m
	_w.add_child(water)
	water.position = Vector3(r.get_center().x, 0.03, r.get_center().y)
	water.scale = Vector3(r.size.x / 2.0, 1, r.size.y / 2.0)
	var p := PIER.get_center()
	_box(Vector3(PIER.size.x, 0.08, PIER.size.y), Vector3(p.x, 0.04, p.y), WOOD)
	for z in 4:
		for s in [-1.0, 1.0]:
			_box(Vector3(0.16, 0.9, 0.16), Vector3(p.x + s * PIER.size.x / 2.0, 0.45, PIER.position.y + 1.0 + z * 3.0), WOOD)
	_box(Vector3(1.3, 0.5, 3.2), Vector3(p.x + 3.2, 0.25, p.y + 1.0), HIDDEN)   # лодка
	_put("boat", [[Vector3(0.9, 0.06, 2.6), Vector3(0, 0.1, 0), WOOD], [Vector3(0.05, 0.5, 2.9), Vector3(-0.55, 0.3, 0), PALE, Vector3(0, 0, 0.3)],
		[Vector3(0.05, 0.5, 2.9), Vector3(0.55, 0.3, 0), PALE, Vector3(0, 0, -0.3)], [Vector3(1.0, 0.45, 0.05), Vector3(0, 0.3, 1.42), PALE],
		[Vector3(0.7, 0.45, 0.05), Vector3(0, 0.3, -1.45), PALE], [Vector3(1.05, 0.05, 0.3), Vector3(0, 0.42, 0.5), WOOD], [Vector3(1.0, 0.05, 0.3), Vector3(0, 0.42, -0.6), WOOD]],
		Vector3(p.x + 3.2, 0.02, p.y + 1.0))
	_spot(p.x - 0.7, PIER.end.y - 0.7)


func _speaker(at: Vector3) -> void:
	_box(Vector3(0.2, 5.5, 0.2), at + Vector3.UP * 2.75, WOOD)
	for s in [-1.0, 1.0]:
		var horn := CylinderMesh.new()
		horn.top_radius = 0.07
		horn.bottom_radius = 0.34
		horn.height = 0.6
		horn.radial_segments = 14
		_show(horn, at + Vector3(0, 5.2, s * 0.5), Basis(Vector3.RIGHT, -s * PI / 2.0 + 0.12), IRON)
	_put("pole", [[Vector3(0.16, 0.16, 0.9), Vector3(0, 5.2, 0), IRON], [Vector3(0.34, 0.5, 0.24), Vector3(0.14, 1.5, 0), IRON],
		[Vector3(0.03, 3.6, 0.03), Vector3(0.12, 3.4, 0), "black"]], at)
