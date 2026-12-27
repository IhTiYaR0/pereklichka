extends RefCounted
## Помощник проверок: делает дела руками так же, как человек. Смотрит на вещь, держит E и двигает мышью.

var main: Node
var tree: SceneTree
var bad := []


func _init(m: Node) -> void:
	main = m
	tree = m.get_tree()


## Где встать перед вещью.
func front(id: String, far := 1.15) -> Vector3:
	var part: Node3D = main.work.parts[id]
	var at: Vector3 = part.global_position + part.global_transform.basis.z.normalized() * far
	if id.begins_with("knife"):
		at = part.global_position + Vector3(0, 0, -far)
	at.y = main.story.scares._floor(Vector3(at.x, part.global_position.y, at.z)) + 0.03
	return at


func aim(id: String) -> void:
	var p: Node3D = main.local_player()
	var d: Vector3 = main.work.parts[id].shape.global_position - p.camera.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p._pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.camera.rotation.x = p._pitch


## Сделать одно дело, стоя перед ним. Возвращает, получилось ли.
func do(id: String, limit := 20.0) -> bool:
	var p: Node3D = main.local_player()
	var part = main.work.parts[id]
	var t := 0.0
	var i := 0
	aim(id)
	for k in 6:
		await tree.physics_frame
		if main.work.grab == "":
			aim(id)
	if not p.hint.contains(part.label) and not p.hint.to_lower().contains(part.label):
		bad.append("%s: подсказка «%s»" % [id, p.hint])
	await tree.process_frame
	Input.action_press("use")
	while not part.done and t < limit and main.playing and p.is_active():
		if (part.kind == 8 or part.leak > 0.0) and part.value > 0.97:          # держать или качать: набрали, пора к другому делу
			break
		await tree.physics_frame
		t += 1.0 / 60.0
		i += 1
		if main.work.grab == "" and i % 20 == 0:                 # сорвалось: взяться снова
			Input.action_release("use")
			await tree.process_frame
			aim(id)
			await tree.physics_frame
			await tree.process_frame
			Input.action_press("use")
		var e := InputEventMouseMotion.new()
		if part.kind == 9:                       # манометр: крутим к зелёной черте и отпускаем
			var off: float = part.aim - part.value
			if absf(off) < 0.02:
				Input.action_release("use")
				for k in 170:
					await tree.physics_frame
					if part.done:
						break
				t += 3.0
				if not part.done:
					await tree.process_frame
					Input.action_press("use")
				continue
			e.relative = Vector2(clampf(off * 700.0, -60.0, 60.0) + signf(off) * 3.0, 0)
		match part.kind:
			0, 3: e.relative = Vector2(cos(i * 0.5), sin(i * 0.5)) * 46.0
			1: e.relative = Vector2(0, 16)
			2: e.relative = Vector2(0, 26.0 if i / 6 % 2 else -26.0)
		if main.work.grab != "" and e.relative != Vector2.ZERO:
			p._unhandled_input(e)
		if id.begins_with("knife") and part.value <= 0.0 and i > 60:
			break
	Input.action_release("use")
	await tree.physics_frame
	return part.done or (part.kind == 8 or part.leak > 0.0) and part.value > 0.9
