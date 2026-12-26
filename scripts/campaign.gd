extends RefCounted
## Прохождение: кого уже нашли. Хранится у хоста, друзья видят его прогресс.
## 12 детей по трое за ночь, потом последняя ночь.

const KIDS := 12

var path := ""                # пусто: ничего не пишем на диск (в тестах)
var saved: Array[int] = []    # номера найденных детей
var wins := 0                 # сколько раз дошли до хорошего конца


func load_from(file: String) -> void:
	path = file
	var c := ConfigFile.new()
	if path == "" or c.load(path) != OK:
		return
	wins = maxi(0, int(c.get_value("campaign", "wins", 0)))
	saved.clear()
	for v in c.get_value("campaign", "saved", []):
		if v is int and v >= 0 and v < KIDS and not saved.has(v):
			saved.append(v)


func store() -> void:
	if path == "":
		return
	var c := ConfigFile.new()
	c.set_value("campaign", "saved", saved)
	c.set_value("campaign", "wins", wins)
	c.save(path)


func add(child: int) -> void:
	if child < KIDS and not saved.has(child):
		saved.append(child)
		store()


## Никто не сбежал: последнего, за кого ответили, забирают обратно.
func lose(child: int) -> void:
	saved.erase(child)
	store()


func restart(won := false) -> void:
	saved.clear()
	if won:
		wins += 1
	store()


static func is_finale(list: Array) -> bool:
	return list.size() >= KIDS


## Какая это по счёту ночь, с нуля. 4 это последняя.
static func stage(list: Array) -> int:
	return clampi(list.size() / 3, 0, 4)
