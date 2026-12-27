extends SceneTree
## Ищет, сквозь что можно пройти: берёт точки на поверхности каждого предмета на высоте тела игрока
## и смотрит, может ли тело игрока туда залезть. Ещё проверяет, во что упирается открытая дверь.
## godot --headless --path . -s tests/solid_test.gd [-- подробно]

const SKIP := ["RigidBody3D", "CharacterBody3D"]
var main: Node
var bad := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.settings_path = ""
	main.grab_mouse = false
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	seed(4)
	main.mic.muted = true
	main.names = {1: "Я"}
	main._start(4242, main.names, [], "story")
	var w = main.world
	for p in main.players.values():
		p.collision_layer = 0
		p.set_physics_process(false)
	for i in 4:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.3                        # без ступней: низкий порог не считаем
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1
	var dot := SphereShape3D.new()
	dot.radius = 0.10
	var q2 := PhysicsShapeQueryParameters3D.new()
	q2.shape = dot
	q2.collision_mask = 1
	var found := {}
	var seen := 0
	for m: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		if not m.mesh or not m.is_visible_in_tree() or _moves(m) or m.global_position.length() > 140.0:
			continue
		var box: AABB = m.global_transform * m.get_aabb()
		if box.size.x > 60.0 or box.size.z > 60.0:
			continue
		seen += 1
		var faces := m.mesh.get_faces()
		var points := []
		var step := maxi(1, faces.size() / 3 / 260)
		for t in range(0, faces.size() / 3, step):
			var a := m.global_transform * faces[t * 3]
			var b := m.global_transform * faces[t * 3 + 1]
			var c := m.global_transform * faces[t * 3 + 2]
			var n := clampi(int(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.35), 1, 12)
			for i in n + 1:
				for j in n + 1 - i:
					points.append(a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n))
		points.shuffle()
		var deep := 0
		var where := Vector3.ZERO
		for at: Vector3 in points.slice(0, 220):
			var ground := _floor(space, at)
			if at.y - ground < 0.32 or at.y - ground > 1.72:
				continue
			q2.transform = Transform3D(Basis.IDENTITY, at)
			if space.intersect_shape(q2, 1).size():
				continue                      # рядом есть преграда
			for i in 8:
				var d := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * 0.18
				q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x + d.x, ground + 1.05, at.z + d.z))
				if space.intersect_shape(q, 1).is_empty():
					deep += 1
					where = at
					break
		if deep >= 3:
			var key := "%s %s" % [m.mesh.resource_name, (box.size * 10.0).round() / 10.0]
			if not found.has(key):
				found[key] = []
			found[key].append([m.global_position.snapped(Vector3.ONE * 0.1), deep, where.snapped(Vector3.ONE * 0.1)])
	print("предметов проверено ", seen)
	for n: String in w.plan.PLACES:                  # земля не лезет в дома
		var r: Rect2 = w.plan.PLACES[n]
		if n == "Радиорубка":
			continue
		var top := -9.0
		for ix in 9:
			for iz in 9:
				top = maxf(top, w.height(r.position.x + r.size.x * ix / 8.0, r.position.y + r.size.y * iz / 8.0))
		if top > 0.03:
			bad += 1
			print("ЗЕМЛЯ в доме: %s, на %.2f м" % [n, top])
	for k in found:
		bad += found[k].size()
		print("НАСКВОЗЬ  ", k, "  x", found[k].size(), "  ", found[k].slice(0, 3))
	_doors(space)
	await _paths()
	print("ИТОГ: ошибок ", bad)
	quit(1 if bad else 0)


func _moves(m: Node) -> bool:
	var n := m
	while n and n != main.world:
		if n.get_class() in SKIP or n == main.world.cage or n.has_method("grip") or n == main.story.grisha or m.mesh is QuadMesh or n.has_meta("air") or n.has_meta("note"):
			return true
		n = n.get_parent()
	return false


func _floor(space: PhysicsDirectSpaceState3D, at: Vector3) -> float:
	var g: float = main.world.height(at.x, at.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, g + 0.5, at.z), Vector3(at.x, g - 0.5, at.z), 1))
	return hit.position.y if hit else g


## Со всеми открытыми дверями и со всеми закрытыми можно дойти от машины до каждого дела, двери и вещи.
func _paths() -> void:
	var w = main.world
	var t = main.things
	for open in [false, true]:
		for i in t.doors.size():
			t._door(i, open, true)
		for i in 100:
			await physics_frame
		var from := Vector3(0, 0, 40)
		var goals := {}
		for k in w.spots:
			goals["дело " + k] = w.spots[k]
		for i in t.doors.size():
			if t.doors[i].root.wide < 1.5:            # в будку враги не пролезают, человек проходит
				continue
			for side in [-1.4, 1.4]:
				goals["дверь %d с %d" % [i, signf(side)]] = t.doors[i].mid + Vector3(0, 0, side).rotated(Vector3.UP, t.doors[i].yaw)
		for i in t.items.size():
			goals["вещь %s %d" % [t.items[i].get_meta("kind"), i]] = t.items[i].global_position
		for i in w.beds.size():
			goals["койка %d" % i] = w.bedside(w.beds[i])
		for k in goals:
			var at: Vector3 = goals[k]
			var way: PackedVector2Array = w.nav.find_path(from, at)
			var gap := way[-1].distance_to(Vector2(at.x, at.z)) if way.size() else 99.0
			var limit := 2.9 if k.begins_with("вещь") else (0.9 if k.begins_with("койка") else (1.1 if k.begins_with("дверь") else 2.3))
			if gap > limit and k != "дело road":
				bad += 1
				print("НЕ ДОЙТИ  %s %s, двери %s: ближе %.1f м не подойти" % [k, at.snapped(Vector3.ONE * 0.1), "открыты" if open else "закрыты", gap])


## Открытая и закрытая створка не должна сидеть в стене или мебели.
func _doors(space: PhysicsDirectSpaceState3D) -> void:
	var t = main.things
	for i in t.doors.size():
		var d: Dictionary = t.doors[i]
		var col: CollisionShape3D = d.shape
		var size: Vector3 = col.shape.size
		for k in [0.0, 0.35, 0.7, 1.0]:
			var turn := Transform3D(Basis(Vector3.UP, d.yaw + d.swing * k), d.root.position)
			var b := BoxShape3D.new()
			b.size = Vector3(size.x - 0.14, size.y - 0.4, 0.03)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = b
			q.collision_mask = 1
			q.transform = turn * Transform3D(Basis.IDENTITY, col.position + Vector3(0.04, 0.05, 0))
			q.exclude = [col.get_parent().get_rid()]
			for hit in space.intersect_shape(q, 3):
				bad += 1
				var node: Node3D = hit.collider
				print("ДВЕРЬ %d у %s при повороте %d%% задевает %s в %s" % [i, d.mid.snapped(Vector3.ONE * 0.1), k * 100, node.get_class(), node.global_position.snapped(Vector3.ONE * 0.1)])
