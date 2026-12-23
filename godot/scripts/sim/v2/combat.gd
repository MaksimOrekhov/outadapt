extends RefCounted

const R = preload("rules.gd")
const Cards = preload("cards.gd")
const Observations = preload("observations.gd")
const Schedule = preload("schedule.gd")
const Evolution = preload("evolution.gd")
var observations: Observations

var enemies: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var events: Array[Dictionary] = []
var guns := {}
var tick := 0
var remaining := 0
var groups: Array[Dictionary]
var arrivals: Array[Dictionary] = []
var queue: Array
var cursor := 0
var activations := []
var cancelled := []
var boss_dead := false
var bonuses := []
var direct_bonus := 0.0
var hunter_bonus := 0.0
var guardian_passed := false
var breaches: Array[int] = []
var escaped: Array[Dictionary] = []
var serial := 0
var route: TDMap


func _init(cards: Cards, path: TDMap, wave: int, evolution := Evolution.new()) -> void:
	route = path
	groups = R.forecast(wave)
	queue = Schedule.build(groups, evolution.history)
	remaining = queue.size()
	for pair in evolution.history:
		bonuses.append(pair.bonus)
		match pair.bonus.id:
			"direct": direct_bonus += pair.bonus.amount
			"hunter": hunter_bonus += pair.bonus.amount
	var cells := cards.towers.keys()
	cells.sort()
	for cell in cells:
		var t: Dictionary = evolution.boosted(cards.towers[cell])
		t.merge({"at": Vector2(Cards.position(cell)) + Vector2.ONE * 0.5,
			"cell": cell, "speed": 1.0, "ready": 0, "shots": 0, "charge": 0, "coils": []})
		guns[cell] = t
	_connect_generators()


func snapshot() -> Dictionary:
	return {"tick": tick, "remaining": remaining, "arrivals": arrivals.duplicate(true),
		"queue": queue.duplicate(true), "cursor": cursor, "activations": activations.duplicate(true),
		"cancelled": cancelled.duplicate(), "boss_dead": boss_dead, "guardian_passed": guardian_passed, "serial": serial,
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
		"traits": [], "boss": "", "dash": -1, "moulted": false, "cocoon": false,
		"born": tick, "cover": cover, "mark": 0, "slows": {}, "brittle": 0, "burn": 0, "source": -1,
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
	var extra := direct_bonus if direct else 0.0
	if e.kind in ["heavy", "guardian"]:
		extra += hunter_bonus
	amount *= 1.0 + extra
	if e.cocoon:
		amount *= R.COCOON_FACTOR
	var plates: int = e.cover
	var marked := false
	if direct and e.cover > 0:
		e.cover = maxi(0, e.cover - (2 if R.SPLIT in gun.mods else 1))
		amount *= R.COVER_FACTOR
	if main and gun.branch == "siege":
		e.cover = 0
	if plates > e.cover:
		_log(e, "shell", "break")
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
		if "dash" in e.traits and e.dash < 0:
			_warn(e)
		if gun.branch == "brittle":
			e.brittle = until
	var dealt := minf(e.hp, amount)
	e.hp -= dealt
	# Burning can tick long after a target has left a firing arc.
	if tag != "burn" and dealt > 0:
		e.last_hit = {"cell": gun.cell, "kind": gun.kind, "distance": e.d, "tick": tick}
	events.append({"tick": tick, "cell": gun.cell, "kind": gun.kind, "target": e.id,
		"position": e.at, "distance": e.d, "tag": tag, "direct": direct, "damage": dealt,
		"removed": plates - e.cover, "marked": marked, "kill": e.hp <= 0})
	if observations:
		observations.hit(e, events.back(), route.length)
	if e.hp <= 0 and e.kind == "guardian":
		_cancel_retinue()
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
	# Bonus hits never call shoot, increment counters or trigger generator charge.
	for bonus in bonuses:
		if bonus.id == "repeat" and gun.shots % bonus.every == 0:
			var next := e if e.hp > 0 else target(gun)
			if not next.is_empty():
				_hit(gun, next, damage, "repeat")
		elif bonus.id == "neighbor":
			var other := _near(e.at, R.NEIGHBOR_RADIUS, [e.id])
			if not other.is_empty():
				_hit(gun, other, damage * bonus.amount, "neighbor")
	for cell in gun.coils:
		_charge(guns[cell], e.at)


func _heat(zone: Dictionary) -> void:
	for e in enemies:
		if e.hp > 0 and zone.at.distance_to(e.at) <= R.FIRE_RADIUS:
			_ignite(guns[zone.cell], e, true)


func _log(e: Dictionary, key: String, action: String) -> void:
	activations.append({"tick": tick, "id": e.id, "mutation": key, "action": action,
		"boss": e.kind == "guardian", "position": e.at})


func _warn(e: Dictionary) -> void:
	e.dash = tick + R.DASH_DELAY
	_log(e, "dash", "warning")


func _activate(e: Dictionary, key: String) -> void:
	_log(e, key, "start")
	match key:
		"shell": e.cover = 1
		"cocoon": e.cocoon = true
		"dash":
			if e.kind == "guardian":
				_warn(e)


func _cancel_retinue() -> void:
	if boss_dead:
		return
	boss_dead = true
	for i in range(cursor, queue.size()):
		if queue[i].retinue:
			cancelled.append(queue[i].id)
			remaining -= 1


func _spawn_due() -> void:
	while cursor < queue.size() and queue[cursor].id in cancelled:
		cursor += 1
	if remaining == 0 or tick != queue[cursor].tick:
		return
	var row: Dictionary = queue[cursor]
	var group := groups[row.group]
	var e := spawn(group.hp)
	e.id = row.id
	e.kind = row.kind
	e.speed = group.speed
	e.loss = row.loss
	e.traits = row.traits.duplicate()
	e.boss = row.boss
	if not e.boss.is_empty():
		_activate(e, e.boss)
	for key in e.traits:
		_activate(e, key)
	arrivals.append({"id": e.id, "tick": tick, "kind": e.kind, "loss": e.loss,
		"traits": e.traits.duplicate(), "boss": e.boss, "retinue": row.retinue})
	remaining -= 1
	cursor += 1


func _update_traits(e: Dictionary) -> void:
	if e.cocoon:
		var expired: bool = tick - e.born >= R.BOSS_COCOON if e.kind == "guardian" else e.d >= route.length / 3.0
		if expired:
			e.cocoon = false
			_log(e, "cocoon", "end")
	if not e.moulted and ("molt" in e.traits or e.boss == "molt") and e.d >= route.length * 0.5:
		e.moulted = true
		e.burn = 0
		e.forge = 0
		e.spread = 0
		e.next_burn = 0
		_log(e, "molt", "cleanse")
	if e.dash >= 0:
		if e.dash == tick:
			_log(e, "dash", "boost")
		elif tick == e.dash + R.DASH_TIME:
			_log(e, "dash", "end")


func step() -> void:
	tick += 1
	events.clear()
	breaches.clear()
	escaped.clear()
	_spawn_due()
	for e in enemies:
		_update_traits(e)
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
		var rushing: bool = e.dash >= 0 and tick >= e.dash and tick < e.dash + R.DASH_TIME
		e.d += R.STEP * e.speed * (1.0 - reduction) * (R.DASH_SPEED if rushing else 1.0)
		e.at = route.pos_at(e.d)
		if e.d >= route.length:
			breaches.append(e.loss)
			escaped.append({"id": e.id, "kind": e.kind, "tick": tick, "last": e.get("last_hit", {})})
			if e.kind == "guardian":
				guardian_passed = true
			enemies.remove_at(i)
