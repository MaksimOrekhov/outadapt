extends RefCounted

const R = preload("rules.gd")
const Observations = preload("observations.gd")
const Carriers = preload("carriers.gd")
const Cards = preload("cards.gd")
const RISKS := ["Низкий", "Средний", "Высокий"]
const SHARES := [0.1, 0.2, 0.3]
const BENEFITS := [
	[{"id": "reach", "amount": 0.15, "label": "Дальность +15%"},
	 {"id": "direct", "amount": 0.10, "label": "Прямой урон +10%"}],
	[{"id": "rate", "amount": 0.30, "label": "Частота атак +30%"},
	 {"id": "hunter", "amount": 0.25, "label": "По тяжёлым и боссам +25%"}],
	[{"id": "repeat", "every": 3, "label": "Повтор каждой третьей атаки"},
	 {"id": "neighbor", "amount": 0.50, "label": "Соседней цели ещё 50%"}],
]
const TRAITS := {
	"shell": ["Панцирь", "ослабит первый удар"],
	"scatter": ["Рассеивание", "выпустит две группы"],
	"dash": ["Рывок", "ускорится на 2 с"],
	"cocoon": ["Кокон", "получит защиту на 3 с"],
	"escort": ["Сопровождение", "вызовет охрану"],
	"molt": ["Линька", "сбросит горение"],
}
const RESERVE := ["shell", "scatter", "cocoon", "escort"]

var stats := Observations.new()
var offers := []
var history := []


static func required(wave: int, short_run: bool) -> bool:
	return wave == 5 or (not short_run and wave in [10, 15, 20, 25])


func snapshot() -> Dictionary:
	return {"stats": stats.data.duplicate(true), "offers": offers.duplicate(true),
		"history": history.duplicate(true)}


func find_pair(id: String) -> Dictionary:
	for pair in offers:
		if pair.id == id:
			return pair
	return {}


func commit(pair: Dictionary) -> void:
	history.append(pair)
	offers.clear()
	stats = Observations.new()


# Separate current coverage from options in hand. A future draft never counts.
static func _coverage(cards: Cards, route: TDMap) -> Dictionary:
	var built := {}
	for cell in cards.towers:
		var tower: Dictionary = cards.towers[cell]
		if tower.kind not in R.REACH:
			continue
		var center := Vector2(Cards.position(cell)) + Vector2.ONE * 0.5
		for step in range(ceili(route.length) + 1):
			if center.distance_to(route.pos_at(step)) <= R.reach(tower):
				built[tower.kind] = true
				if step >= route.length / 3.0:
					built["late"] = true
				if tower.kind == R.BRAZIER and step >= route.length / 2.0:
					built["relight"] = true
	if built.is_empty():
		return {}
	for card in cards.hand:
		if card.kind not in R.REACH:
			continue
		var gun := {"kind": card.kind, "mods": []}
		for cell in TDConfig.COLS * TDConfig.ROWS:
			if cards.options(card.kind, cell).is_empty() or cards.towers.has(cell):
				continue
			var center := Vector2(Cards.position(cell)) + Vector2.ONE * 0.5
			for step in range(ceili(route.length / 3.0), ceili(route.length) + 1):
				if center.distance_to(route.pos_at(step)) <= R.reach(gun):
					built["hand_late"] = true
					if card.kind in [R.BALLISTA, R.FROST]:
						built["hand_direct"] = true
					break
			if built.has("hand_direct"):
				break
	return built


static func _answer(key: String, built: Dictionary, benefit: String) -> String:
	var direct := R.BALLISTA in built or R.FROST in built
	match key:
		"shell":
			if not direct:
				return ""
			return "Снимите пластину первым выстрелом"
		"scatter":
			return "Сосредоточьте огонь на переднем враге"
		"escort":
			return "Выберите приоритет «Сильнейший»"
		"dash":
			return "Добивайте ускорившихся первыми" if R.FROST in built else ""
		"molt":
			if R.BRAZIER not in built:
				return ""
			if direct or "hand_direct" in built:
				return "Добивайте прямым уроном"
			return "Подожгите повторно на второй половине пути" if "relight" in built else ""
		"cocoon":
			if "late" in built:
				return "Сосредоточьте огонь на выходе из защиты"
			if "hand_late" in built:
				return "Поставьте башню из руки за первым поворотом"
			return "Усильте обстрел у входа" if benefit != "reach" else "Расширьте зону обстрела"
	return ""


func _bonus(tier: int, built: Dictionary, groups: Array, rng: TDRng) -> Dictionary:
	var secondary := true
	var weight := 0.5
	if tier == 0:
		secondary = R.BALLISTA in built or R.FROST in built
		if stats.data.damage > 0:
			weight = 0.25 + 0.5 * stats.data.shell / stats.data.damage
	elif tier == 1:
		secondary = groups.any(func(g): return g.kind == "heavy")
		if R.BALLISTA in built:
			weight = 0.65
	elif tier == 2:
		secondary = groups.any(func(g): return g.count >= 2)
		if R.CANNON in built:
			weight = 0.65
	return BENEFITS[tier][int(secondary and rng.next() < weight)].duplicate(true)


func generate(wave: int, cards: Cards, route: TDMap, groups: Array, rng: TDRng) -> bool:
	if not offers.is_empty():
		return true
	var built := _coverage(cards, route)
	if built.is_empty():
		return false
	var facts := {}
	var keys := []
	for fact in stats.ranked():
		facts[fact.key] = fact
		keys.append(fact.key)
	var reserve := RESERVE.duplicate()
	while not reserve.is_empty():
		var key: String = reserve.pop_at(int(rng.next() * reserve.size()))
		if key not in keys:
			keys.append(key)
	var seen := history.map(func(pair): return pair.mutation)
	var order := keys.filter(func(k): return k not in seen) + keys.filter(func(k): return k in seen)
	var tiers := [0, 1, 2]
	var bonuses := []
	for tier in 3:
		bonuses.append(_bonus(tier, built, groups, rng))
	var reactions := 0
	for key in order:
		if tiers.is_empty():
			break
		var slot := int(rng.next() * tiers.size())
		var tier: int = tiers[slot]
		var answer := _answer(key, built, bonuses[tier].id)
		if answer.is_empty():
			continue
		var pair := {"wave": wave, "risk": tier, "share": SHARES[tier], "bonus": bonuses[tier],
			"mutation": key, "boss": TRAITS[key][1], "answer": answer,
			"id": "%d/%d/%s/%s" % [wave, tier, bonuses[tier].id, key]}
		var plan := Carriers.plan(groups, history + [pair])
		if plan.back().is_empty() or _displaces(plan, groups):
			continue
		pair.carriers = plan.back()
		pair.plan = plan
		pair.fact = facts.get(key, {}) if reactions < 2 else {}
		pair.reason = pair.fact.get("reason", "Новая тактика улья")
		reactions += int(not pair.fact.is_empty())
		offers.append(pair)
		tiers.remove_at(slot)
	if not tiers.is_empty():
		offers.clear()
		return false
	offers.sort_custom(func(a, b): return a.risk < b.risk)
	return true


# A new formation cannot consume carriers already reserved for an earlier one.
func _displaces(plan: Array, groups: Array) -> bool:
	if history.is_empty():
		return false
	var before := Carriers.plan(groups, history)
	for i in history.size():
		if plan[i].size() < before[i].size():
			return true
	return false


func boosted(tower: Dictionary) -> Dictionary:
	var gun := tower.duplicate(true)
	gun.reach_bonus = 0.0
	gun.rate_bonus = 0.0
	if gun.kind != R.GENERATOR:
		for pair in history:
			match pair.bonus.id:
				"reach": gun.reach_bonus += pair.bonus.amount
				"rate": gun.rate_bonus += pair.bonus.amount
	return gun
