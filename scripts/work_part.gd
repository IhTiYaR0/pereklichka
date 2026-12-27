extends Node3D
## Одна вещь, с которой работают руками: вентиль, рычаг, насос, гнездо, горловина. Сама ничего не решает.

enum Kind { TURN, PULL, PUMP, CRANK, POUR, SLOT, SEARCH, TOUCH, HOLD, DIAL }
var kind := Kind.TOUCH
var id := ""
var label := ""                # как называется в подсказке: «вентиль топлива»
var verb := ""                 # своё слово вместо «обыскать»
var todo := ""                 # строка задания
var pair := ""                 # работает, только пока другой держит эту вещь
var leak := 0.0                # сама падает, если бросить: доля в секунду
var aim := 0.6                 # DIAL: какое давление нужно
var need := ""                 # какая вещь нужна в руке
var amount := 4.0              # сколько оборотов или качков
var axis := Vector3.FORWARD    # вокруг чего поворачивается подвижная часть
var angle := 1.2               # на сколько поворачивается рычаг
var noise := 8.0               # как далеко слышно
var sound := "work_turn"
var value := 0.0               # сделано, 0..1
var shown := 0.0
var done := false
var mover: Node3D              # то, что двигается
var hand := Vector3.ZERO       # за что держаться, относительно mover
var gone := false              # сделано, и подвижной части больше нет (крышка, замок)
var late := false              # стоит на том же месте, что и предыдущая: до своей очереди её нет
var shows := ""                # после этого появляется другая вещь (рукоятка в гнезде)
var put: MeshInstance3D        # вставленная вещь
var shape: CollisionShape3D
var _stroke := 0.0
var _rest := Basis.IDENTITY


func setup() -> void:
	_rest = mover.basis if mover else Basis.IDENTITY


func grip() -> Vector3:
	return mover.global_transform * hand if mover else global_position


func stroke() -> void:
	_stroke = 1.0


func reset() -> void:
	value = 0.0
	done = false
	if mover and gone:
		mover.visible = true
	if shape:
		shape.disabled = false


func finish() -> void:
	done = true
	value = 1.0
	if put:
		put.visible = shows == ""
	if mover and gone:
		mover.visible = false
	if kind in [Kind.SLOT, Kind.POUR, Kind.SEARCH] and shape:       # больше не мешает тому, что за ним
		shape.disabled = true


func _process(delta: float) -> void:
	shown = lerpf(shown, value, 1.0 - exp(-12.0 * delta))
	_stroke = move_toward(_stroke, 0.0, delta * 2.6)
	if not mover:
		return
	match kind:
		Kind.TURN, Kind.CRANK, Kind.DIAL:
			mover.basis = _rest * Basis(axis, shown * amount * TAU)
		Kind.PULL, Kind.HOLD:
			mover.basis = _rest * Basis(axis, shown * angle)
		Kind.PUMP:
			mover.basis = _rest * Basis(axis, sin(_stroke * PI) * angle)
