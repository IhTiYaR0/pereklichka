extends "res://scripts/builder.gd"
## Мелкие детали и украшения станции поверх того, что строит station.gd: трубы, кабели, водостоки, вещи в комнатах.
## Здесь только вид. Дела по сюжету, двери, предметы и места для них живут в station.gd, их не трогать.


## plan: station.gd уже всё построил. Места: plan.PLACES, важные точки: plan.spots.
func build(world: Node3D, plan: RefCounted) -> void:
	_w = world
	_eaves(plan)


## Вода с карнизов. Скатные крыши: [место, высота карниза], плоские с навесом: ещё и вылет.
func _eaves(plan: RefCounted) -> void:
	for h in [["Гараж", 4.6], ["Котельная", 7.0], ["Мастерская", 3.6], ["Склад ГСМ", 3.4], ["Насосная", 4.0]]:
		var r: Rect2 = plan.PLACES[h[0]]
		var y: float = h[1] + 0.03
		if r.size.x >= r.size.y:
			for z in [r.position.y - 0.72, r.end.y + 0.72]:
				_w.weather.eave(Vector3(r.position.x - 0.6, y, z), Vector3(r.end.x + 0.6, y, z), y)
		else:
			for x in [r.position.x - 0.72, r.end.x + 0.72]:
				_w.weather.eave(Vector3(x, y, r.position.y - 0.6), Vector3(x, y, r.end.y + 0.6), y)
	for h in [["Лаборатория", 3.6, 0.42, 0.0], ["Радиорубка", 3.6, 0.52, 3.6]]:
		var r: Rect2 = (plan.PLACES[h[0]] as Rect2).grow(h[2])
		var y: float = h[1] + h[3]
		for z in [r.position.y, r.end.y]:
			_w.weather.eave(Vector3(r.position.x, y, z), Vector3(r.end.x, y, z), h[1])
