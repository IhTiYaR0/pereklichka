extends RefCounted
## Карта проходов для монстра: клетки по полметра, занятые стенами и деревьями.

const CELL := 0.5
const BODY := 0.42            # запас на ширину монстра

var _grid := AStarGrid2D.new()
var _half: int


func _init(half_size: float) -> void:
	_half = int(half_size / CELL)
	_grid.region = Rect2i(-_half, -_half, _half * 2, _half * 2)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.offset = Vector2.ONE * CELL * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()


func block_rect(r: Rect2) -> void:
	r = r.grow(BODY)
	var a := Vector2i((r.position / CELL).floor())
	var b := Vector2i((r.end / CELL).ceil())
	for x in range(maxi(a.x, -_half), mini(b.x, _half)):
		for y in range(maxi(a.y, -_half), mini(b.y, _half)):
			if r.has_point((Vector2(x, y) + Vector2.ONE * 0.5) * CELL):
				_grid.set_point_solid(Vector2i(x, y))


## Распахнутая створка торчит в проход: пока открыта, её обходят. У закрытой клетки снова свободны, дверь ведь откроют.
var _leaves := {}


func leaf(id: int, open: bool, a := Vector2.ZERO, b := Vector2.ZERO) -> void:
	for c: Vector2i in _leaves.get(id, []):
		_grid.set_point_solid(c, false)
	_leaves.erase(id)
	if not open:
		return
	var mine: Array[Vector2i] = []
	var from := Vector2i(((a.min(b) - Vector2.ONE) / CELL).floor())
	var to := Vector2i(((a.max(b) + Vector2.ONE) / CELL).ceil())
	for x in range(from.x, to.x):
		for y in range(from.y, to.y):
			var c := Vector2i(x, y)
			var p := (Vector2(c) + Vector2.ONE * 0.5) * CELL
			if _grid.is_in_boundsv(c) and not _grid.is_point_solid(c) and Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 0.40:
				_grid.set_point_solid(c)
				mine.append(c)
	_leaves[id] = mine


## Повёрнутый предмет: занимаем только то, что под ним.
func block_turned(t: Transform3D, box: AABB) -> void:
	var world := t * box
	var back := t.affine_inverse()
	var a := Vector2i(((Vector2(world.position.x, world.position.z) - Vector2.ONE * BODY) / CELL).floor())
	var b := Vector2i(((Vector2(world.end.x, world.end.z) + Vector2.ONE * BODY) / CELL).ceil())
	for x in range(maxi(a.x, -_half), mini(b.x, _half)):
		for y in range(maxi(a.y, -_half), mini(b.y, _half)):
			var p := back * Vector3((x + 0.5) * CELL, world.get_center().y, (y + 0.5) * CELL)
			var near := Vector2(clampf(p.x, box.position.x, box.end.x), clampf(p.z, box.position.z, box.end.z))
			if near.distance_to(Vector2(p.x, p.z)) < BODY:
				_grid.set_point_solid(Vector2i(x, y))


func block_circle(center: Vector2, radius: float) -> void:
	radius += BODY
	var a := Vector2i(((center - Vector2.ONE * radius) / CELL).floor())
	var b := Vector2i(((center + Vector2.ONE * radius) / CELL).ceil())
	for x in range(maxi(a.x, -_half), mini(b.x, _half)):
		for y in range(maxi(a.y, -_half), mini(b.y, _half)):
			if center.distance_to((Vector2(x, y) + Vector2.ONE * 0.5) * CELL) < radius:
				_grid.set_point_solid(Vector2i(x, y))


func is_free(p: Vector3) -> bool:
	return not _grid.is_point_solid(_clamp(p))


## Точки пути от a до b. Если цель внутри стены, ведёт к ближайшему свободному месту.
func find_path(a: Vector3, b: Vector3) -> PackedVector2Array:
	return _grid.get_point_path(_nearest(_clamp(a)), _nearest(_clamp(b)), true)


func _clamp(p: Vector3) -> Vector2i:
	return Vector2i((Vector2(p.x, p.z) / CELL).floor()).clamp(Vector2i.ONE * -_half, Vector2i.ONE * (_half - 1))


func _nearest(c: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 12):
		var best := c
		var dist := 1e9
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and _grid.is_in_boundsv(q) and not _grid.is_point_solid(q) and Vector2(x, y).length() < dist:
					best = q
					dist = Vector2(x, y).length()
		if best != c:
			return best
	return c
