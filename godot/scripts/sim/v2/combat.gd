extends RefCounted

const R = preload("rules.gd")
const Cards = preload("cards.gd")
const Observations = preload("observations.gd")
var observations: Observations

var enemies: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var events: Array[Dictionary] = []
var guns := {}
var tick := 0
var remaining := 0
var groups: Array[Dictionary]
var arrivals: Array[Dictionary] = []
var group_index := 0
var in_group := 0
var guardian_passed := false
var breaches: Array[int] = []
var serial := 0
var route: TDMap


func _init(cards: Cards, path: TDMap, wave: int) -> void:
	route = path
	groups = R.forecast(wave)
	for group in groups:
		remaining += group.count
	var cells := cards.towers.keys()
	cells.sort()
	for cell in cells:
		var t: Dictionary = cards.towers[cell].duplicate(true)
		t.merge({"at": Vector2(Cards.position(cell)) + Vector2.ONE * 0.5,
			"cell": cell, "speed": 1.0, "ready": 0, "shots": 0, "charge": 0, "coils": []})
		guns[cell] = t
	_connect_generators()


func snapshot() -> Dictionary:
	return {"tick": tick, "remaining": remaining, "arrivals": arrivals.duplicate(true),
		"group": group_index, "in_group": in_group, "guardian_passed": guardian_passed, "serial": serial,
		"guns": guns.duplicate(true), "enemies": enemies.duplicate(true), "zones": zones.duplicate(true)}


func _connect_generators() -> void:
	for gen in guns.values():
		if gen.kind != R.GENERATOR:
			continue
		var closest := {}
		var best := INF
		for gun in guns.values():
			var d: float = gun.at.distance_to(gen.at)
			if gun.kind == R.GENERATOR or d > R.reach(gen):
				continue
			gun.speed = maxf(gun.speed, R.AURA_SPEED)
			if d < best:
				best = d
				closest = gun
			if gen.branch == "coil":
				gun.coils.append(gen.cell)
		if gen.branch == "turbine" and not closest.is_empty():
			closest.speed = maxf(closest.speed, R.TURBINE_SPEED)


func spawn(hp: float, distance := 0.0, cover := 0) -> Dictionary:
	serial += 1
	var e := {"id": serial, "kind": "basic", "speed": 1.0, "loss": 1, "hp": hp, "max_hp": hp, "d": distance, "at": route.pos_at(distance),
		"cover": cover, "mark": 0, "slows": {}, "brittle": 0, "burn": 0, "source": -1,
		"forge": 0, "spread": 0, "spread_source": -1, "next_burn": 0}
	enemies.append(e)
	return e


func slow(e: Dictionary) -> float:
	var amount := 0.0
	for until in e.slows.values():
		if until > tick:
			amount += R.SLOW
	return minf(amount, R.SLOW_CAP)


func _rank(gun: Dictionary, e: Dictionary) -> float:
	match gun.get("mode", "first"):
		"strong":
			return e.hp
		"marked":
			return float(e.mark > tick)
		"fresh":
			return float(slow(e) == 0.0) if gun.kind == R.FROST else float(e.burn <= tick)
	return 0.0


func target(gun: Dictionary) -> Dictionary:
	var best := {}
	var score := -INF
	for e in enemies:
		if e.hp <= 0 or gun.at.distance_to(e.at) > R.reach(gun):
			continue
		var rank := _rank(gun, e)
		if rank > score or (rank == score and e.d > best.d):
			best = e
			score = rank
	return best


func _near(at: Vector2, radius: float, skip: Array = []) -> Dictionary:
	var best := {}
	var dist := INF
	for e in enemies:
		if e.hp <= 0 or e.id in skip:
			continue
		var d := at.distance_to(e.at)
		if d <= radius and d < dist:
			dist = d
			best = e
	return best


func _ignite(gun: Dictionary, e: Dictionary, transferable: bool) -> void:
	if e.burn <= tick:
		e.next_burn = tick + R.FIRE_PERIOD
	e.burn = tick + R.BURN_TIME
	e.source = gun.cell
	if gun.branch == "forge":
		e.forge = e.burn
	if transferable and gun.branch == "wildfire":
		e.spread = e.burn
		e.spread_source = gun.cell


func _hit(gun: Dictionary, e: Dictionary, amount: float, tag: String) -> void:
	if e.hp <= 0:
		return
	var main := tag == "main"
	var direct: bool = gun.kind in [R.BALLISTA, R.FROST] and tag in ["main", "repeat", "pierce"]
	var plates: int = e.cover
	var marked := false
	if direct and e.cover > 0:
		e.cover = maxi(0, e.cover - (2 if R.SPLIT in gun.mods else 1))
		amount *= R.COVER_FACTOR
	if main and gun.branch == "siege":
		e.cover = 0
	if gun.kind in [R.BALLISTA, R.CANNON] and e.forge > tick:
		amount *= R.FORGE_BONUS
	if main and gun.kind == R.BALLISTA:
		if gun.branch == "sniper" and e.hp >= e.max_hp * R.SNIPER_HP:
			amount *= R.SNIPER_BONUS
		if e.mark > tick:
			marked = true
			e.mark = 0
			amount *= R.MARK_BONUS
		if e.brittle > tick:
			e.brittle = 0
			amount *= R.BRITTLE_BONUS
	if main and (R.TRACER in gun.mods or gun.branch == "siege"):
		e.mark = tick + R.MARK_TIME
	if gun.kind == R.FROST:
		var until: int = tick + R.SLOW_TIME[mini(gun.level, 2) - 1]
		e.slows[gun.cell] = until
		if gun.branch == "brittle":
			e.brittle = until
	var dealt := minf(e.hp, amount)
	e.hp -= dealt
	events.append({"tick": tick, "cell": gun.cell, "kind": gun.kind, "target": e.id,
		"position": e.at, "distance": e.d, "tag": tag, "direct": direct, "damage": dealt,
		"removed": plates - e.cover, "marked": marked, "kill": e.hp <= 0})
	if observations:
		observations.hit(e, events.back(), route.length)
	if e.hp <= 0 and e.spread > tick:
		var other := _near(e.at, R.SPREAD_RADIUS)
		if not other.is_empty():
			_ignite(guns[e.spread_source], other, false)


func _area(gun: Dictionary, at: Vector2, radius: float, damage: float, tag: String, skip := -1) -> void:
	for other in enemies:
		if other.id != skip and at.distance_to(other.at) <= radius:
			_hit(gun, other, damage, tag)


func _pierce(gun: Dictionary, e: Dictionary) -> void:
	var axis: Vector2 = gun.at.direction_to(e.at)
	var hits := []
	for other in enemies:
		var delta: Vector2 = other.at - e.at
		if other.hp <= 0 or other.id == e.id or gun.at.distance_to(other.at) > R.reach(gun):
			continue
		if (other.at - gun.at).dot(axis) > 0 and absf(delta.cross(axis)) <= R.PIERCE_WIDTH:
			hits.append(other)
	hits.sort_custom(func(a, b):
		var da: float = (a.at - gun.at).dot(axis)
		var db: float = (b.at - gun.at).dot(axis)
		return a.id < b.id if da == db else da < db)
	for i in mini(hits.size(), R.PIERCE_EXTRA):
		_hit(gun, hits[i], R.DAMAGE[R.BALLISTA], "pierce")


func _charge(gen: Dictionary, origin: Vector2) -> void:
	gen.charge += 1
	if gen.charge < R.CHARGE:
		return
	gen.charge = 0
	var seen := []
	for i in R.CHAIN:
		var e := _near(origin, R.JUMP, seen)
		if e.is_empty():
			break
		seen.append(e.id)
		_hit(gen, e, R.SHOCK, "chain")
		origin = e.at


func shoot(gun: Dictionary, e: Dictionary) -> void:
	gun.shots += 1
	gun.ready = tick + R.period(gun, gun.speed)
	var damage: float = R.DAMAGE[gun.kind]
	var index := mini(gun.level, 2) - 1
	_hit(gun, e, damage, "main")
	match gun.kind:
		R.BALLISTA:
			if gun.branch == "pierce":
				_pierce(gun, e)
		R.CANNON:
			_area(gun, e.at, R.BLAST[index], damage, "blast", e.id)
			if gun.branch == "grapeshot":
				var behind: Vector2 = e.at + gun.at.direction_to(e.at) * R.SECOND_OFFSET
				_area(gun, behind, R.BLAST[index], damage * R.SECOND_DAMAGE, "secondary")
		R.FROST:
			if gun.branch == "blizzard":
				_area(gun, e.at, R.BLIZZARD_RADIUS, damage, "blizzard", e.id)
		R.BRAZIER:
			zones.append({"cell": gun.cell, "at": e.at, "end": tick + R.FIRE_TIME[index]})
			_heat(zones.back())
	if R.DOUBLE in gun.mods and gun.shots % R.EXTRA_EVERY == 0:
		_hit(gun, e, damage * 0.5, "repeat")
	for cell in gun.coils:
		_charge(guns[cell], e.at)


func _heat(zone: Dictionary) -> void:
	for e in enemies:
		if e.hp > 0 and zone.at.distance_to(e.at) <= R.FIRE_RADIUS:
			_ignite(guns[zone.cell], e, true)


func _spawn_due() -> void:
	if remaining == 0:
		return
	var group := groups[group_index]
	if tick != group.first + in_group * group.gap:
		return
	var e := spawn(group.hp)
	e.kind = group.kind
	e.speed = group.speed
	e.loss = group.loss
	arrivals.append({"id": e.id, "tick": tick, "kind": e.kind, "loss": e.loss})
	remaining -= 1
	in_group += 1
	if in_group == group.count:
		group_index += 1
		in_group = 0


func step() -> void:
	tick += 1
	events.clear()
	breaches.clear()
	_spawn_due()
	for zone in zones.duplicate():
		if zone.end <= tick:
			zones.erase(zone)
		else:
			_heat(zone)
	for e in enemies:
		if e.burn > tick and e.next_burn <= tick:
			e.next_burn = tick + R.FIRE_PERIOD
			_hit(guns[e.source], e, R.BURN_DAMAGE, "burn")
	for gun in guns.values():
		if gun.kind != R.GENERATOR and tick >= gun.ready:
			var e := target(gun)
			if not e.is_empty():
				shoot(gun, e)
	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		if e.hp <= 0:
			enemies.remove_at(i)
			continue
		var reduction := slow(e)
		if observations:
			observations.travel(e, reduction > 0)
		e.d += R.STEP * e.speed * (1.0 - reduction)
		e.at = route.pos_at(e.d)
		if e.d >= route.length:
			breaches.append(e.loss)
			if e.kind == "guardian":
				guardian_passed = true
			enemies.remove_at(i)
