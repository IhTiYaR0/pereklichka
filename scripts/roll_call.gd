extends RefCounted
## Перекличка: кого не хватает, где лежат его следы и что в них написано.
## Всё считается из номера леса, поэтому у всех игроков совпадает.

const TRACES := 3
const ROUNDS := 3             # столько имён за одну ночь
const KIDS := 12
const GREY := 12              # тринадцатый: его зовут только в последнюю ночь

# Правило ночи. Игроков не предупреждают, узнают в конце.
const RULES := {
	"fog": "Туман был гуще обычного",
	"steps": "Ваши шаги было слышно дальше",
	"keen": "Вожатый слышал лучше",
	"restless": "Тихий терял терпение вдвое быстрее",
	"liar": "Пульт показывал звуки, которых не было",
	"night": "День так и не начался",
}

# Пропавший отряд. squad это номер домика, note последняя запись.
const CHILDREN := [
	{"name": "Tommy Reed", "age": "9 лет", "squad": 1, "note": "Вожатый говорит: кто молчит, того он не найдёт."},
	{"name": "Alice Brown", "age": "10 лет", "squad": 2, "note": "Ночью меня позвала мама. Мама в городе."},
	{"name": "Ricky Moss", "age": "8 лет", "squad": 3, "note": "Нас двенадцать. Почему он всегда считает до тринадцати?"},
	{"name": "Kate Harlow", "age": "11 лет", "squad": 4, "note": "Он приходит и поправляет одеяло. У него очень длинные руки."},
	{"name": "Danny Cole", "age": "9 лет", "squad": 1, "note": "Громкоговоритель включается сам. Рубка заперта."},
	{"name": "Molly Finch", "age": "10 лет", "squad": 2, "note": "В тумане кто-то говорит моим голосом."},
	{"name": "Walter Pike", "age": "12 лет", "squad": 3, "note": "Если отозваться, перекличка закончится. Никто не отзывается."},
	{"name": "Susie Lane", "age": "8 лет", "squad": 4, "note": "Дождевик висел в сушилке. Утром он был мокрый."},
	{"name": "Dexter Hale", "age": "11 лет", "squad": 1, "note": "Мы нашли вожатого у озера. Но он же ведёт перекличку."},
	{"name": "Nora Blythe", "age": "9 лет", "squad": 2, "note": "Не бегать. Не кричать. Лежать в кровати. Тогда он уходит."},
	{"name": "Owen Marsh", "age": "10 лет", "squad": 3, "note": "Он ищет нас. Он не понимает, что нас уже нашёл."},
	{"name": "Ivy Carter", "age": "12 лет", "squad": 4, "note": "Когда назовут меня, скажите «здесь». Пожалуйста."},
	{"name": "Arthur Grey", "age": "вожатый", "squad": 0, "home": "Медпункт", "note": "Дети ушли к озеру. Я их найду. Пока не найду всех, отбоя не будет."},
]
# Что узнаём перед каждой ночью
const STORY := [
	"1987 год. Из лагеря «Пайнвуд» в тумане пропал отряд, двенадцать детей. Громкоговорители до сих пор зовут их каждый вечер.",
	"В старой газете написано про двенадцать детей. Про вожатого в ней ни слова.",
	"На списке отряда кто-то стёр последнюю строчку. Всего их было тринадцать.",
	"Вожатый Arthur Grey ушёл искать детей в туман. Утром его нашли в озере. Вечером он снова провёл перекличку.",
	"Двенадцать на месте, а он всё считает до тринадцати. Он не знает, что последний, кого нет, это он сам.",
]
const THINGS := ["Панамка", "Фонарик", "Компас", "Рисунок", "Сандалия", "Значок", "Кассета", "Губная гармошка", "Деревянный ножик", "Открытка", "Резиновый мяч"]
# Подсказка, где искать следующий след
const HINTS := {
	"Спальня": "«Всё ценное спрятано в большой спальне, под подушкой.»",
	"Столовая": "«Опять дежурство в столовой. Вещи остались за раздачей.»",
	"Клуб": "«Вечером репетиция. Всё сложено в клубе, у сцены.»",
	"Медпункт": "«Болит живот. Сегодня ночёвка в медпункте.»",
	"Генератор": "«Старшие показали, где генератор. Там тепло и гудит.»",
	"Баня": "«После бани всё забыто на лавке. Утром надо забрать.»",
	"Детская площадка": "«Встречаемся у качелей, когда все уснут.»",
	"Озеро": "«С причала видно огонёк на том берегу. Каждую ночь.»",
}


## Вся ночь: три имени подряд и одно скрытое правило.
static func make_night(world_seed: int, places: Array[String], saved: Array = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 77
	var far: Array[int] = []              # места, куда ведут подсказки, за ночь не повторяются
	for i in places.size():
		if HINTS.has(places[i]):
			far.append(i)
	var rounds: Array[Dictionary] = []
	if saved.size() >= KIDS:              # последняя ночь: ищем самого вожатого
		var lake := places.find("Озеро")
		far = far.filter(func(i): return places[i] != "Озеро" and places[i] != "Медпункт")
		rounds.append(_make_round(rng, places, GREY, far[rng.randi_range(0, far.size() - 1)], lake))
		return {"rounds": rounds, "rule": "night"}
	var left := range(KIDS).filter(func(c): return not saved.has(c))
	var used := []                        # и домики тоже разные
	for r in mini(ROUNDS, left.size()):
		var fresh := left.filter(func(c): return not used.has(CHILDREN[c].squad))
		var from: Array = fresh if fresh.size() else left     # под конец может остаться один домик
		var child: int = from[rng.randi_range(0, from.size() - 1)]
		left.erase(child)
		used.append(CHILDREN[child].squad)
		var second: int = far.pop_at(rng.randi_range(0, far.size() - 1))
		var third: int = far.pop_at(rng.randi_range(0, far.size() - 1))
		rounds.append(_make_round(rng, places, child, second, third))
	return {"rounds": rounds, "rule": RULES.keys()[rng.randi_range(0, RULES.size() - 1)]}


## places: где лежат вещи, по порядку. Первый след всегда в домике пропавшего.
static func _make_round(rng: RandomNumberGenerator, places: Array[String], child: int, second: int, third: int) -> Dictionary:
	var home: String = CHILDREN[child].get("home", "Домик %d" % CHILDREN[child].squad)
	var others := range(KIDS)
	others.erase(child)
	var kinds := THINGS.duplicate()
	var things: Array[Dictionary] = []
	for i in places.size():
		var kind: String = kinds.pop_at(rng.randi_range(0, kinds.size() - 1)) if kinds.size() else "Тетрадь"
		if places[i] == home:
			things.append({"owner": child, "step": 1, "text": ("Журнал вожатого" if child == GREY else "Тетрадь") + ". На обложке: %s. %s" % [CHILDREN[child].name, HINTS[places[second]]]})
		elif i == second:
			things.append({"owner": child, "step": 2, "text": "%s, внутри записка. %s" % [kind, HINTS[places[third]]]})
		elif i == third:
			things.append({"owner": child, "step": 3, "text": "%s и последняя запись: «%s»" % [kind, CHILDREN[child].note]})
		else:
			var owner: int = others.pop_at(rng.randi_range(0, others.size() - 1))
			things.append({"owner": owner, "step": 0, "text": "%s. Подписано: %s. Это не то, что мы ищем" % [kind, CHILDREN[owner].name]})
	return {"child": child, "home": home, "things": things}
