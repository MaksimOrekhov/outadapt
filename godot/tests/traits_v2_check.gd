extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const R = Run.Rules
const Battle = Run.State.Combat
const E = Run.State.Evolution
var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func draft(key: String, tier := 0, side := 0) -> E:
	var evo := E.new()
	evo.history.append({"mutation": key, "share": E.SHARES[tier], "bonus": E.BENEFITS[tier][side]})
	return evo


func arena(evo: E) -> Battle:
	var state := Run.new(27).state
	for i in 4:
		state.cards.towers[5 + i] = {"kind": [R.BALLISTA, R.CANNON, R.FROST, R.BRAZIER][i],
			"level": 1, "mods": [], "branch": ""}
	var b := Battle.new(state.cards, state.route, 6, evo)
	b.remaining = 0
	return b


func _initialize() -> void:
	_bonuses()
	_responses()
	_formations()
	for key in E.TRAITS:
		_waves(key)
		_guardian(key)
	_cancel()
	print("traits_v2_check failures: ", errors)
	quit(1 if errors else 0)


func _bonuses() -> void:
	var evo := draft("cocoon")
	var s := Run.new(1).state
	s.cards.play(1, 5, "")
	var first := Battle.new(s.cards, s.route, 6, evo)
	s.cards.play(2, 6, "")
	var second := Battle.new(s.cards, s.route, 7, evo)
	check(is_equal_approx(R.reach(first.guns[5]), 4.6) and
		R.reach(second.guns[6]) == R.reach(first.guns[5]), "reach on existing and future guns")
	check(s.cards.towers[5].mods.is_empty() and R.reach(s.cards.towers[5]) == 4, "no local edits")
	var b := arena(draft("shell", 1))
	var gun: Dictionary = b.guns[5]
	var e := b.spawn(1000)
	b.shoot(gun, e)
	check(gun.ready == 33, "42 ticks at +30%")
	b = arena(draft("shell", 0, 1))
	e = b.spawn(1000)
	b.shoot(b.guns[5], e)
	check(is_equal_approx(b.events[0].damage, 26.4), "direct")
	b = arena(draft("shell", 1, 1))
	for kind in ["basic", "guardian", "heavy"]:
		e = b.spawn(1000)
		e.kind = kind
		b.shoot(b.guns[5], e)
		check(b.events.back().damage == (24 if kind == "basic" else 30), "hunter " + kind)
	b = arena(draft("shell", 2))
	e = b.spawn(1000)
	for i in 3:
		b.shoot(b.guns[5], e)
	check(b.events.size() == 4 and b.guns[5].shots == 3 and b.guns[6].shots == 0, "repeat once")
	b = arena(draft("shell", 2, 1))
	e = b.spawn(1000)
	var other := b.spawn(1000, 1)
	b.shoot(b.guns[5], e)
	check(e.hp == 976 and other.hp == 988 and b.events.size() == 2, "neighbor once")


func _responses() -> void:
	var b := arena(E.new())
	var e := b.spawn(1000)
	e.cover = 1
	b._hit(b.guns[6], e, 10, "blast")
	check(e.cover == 1, "ordinary splash")
	b._hit(b.guns[5], e, 10, "main")
	check(e.cover == 0 and b.events.back().damage == 3, "break plate")
	e.cover = 1
	b.guns[6].branch = "siege"
	b._hit(b.guns[6], e, 10, "main")
	check(e.cover == 0 and b.events.back().damage == 10, "siege breaks plate")
	e.mark = 0
	e.cocoon = true
	b._hit(b.guns[6], e, 100, "blast")
	check(b.events.back().damage == 65, "early cocoon")
	e.d = b.route.length / 3.0
	b._update_traits(e)
	b._hit(b.guns[5], e, 100, "main")
	check(b.events.back().damage == 100, "late focus")
	e.traits = ["molt"]
	b._ignite(b.guns[8], e, false)
	e.d = b.route.length * 0.5
	b._update_traits(e)
	check(e.burn == 0 and e.moulted, "cleanse")
	b._ignite(b.guns[8], e, false)
	b._update_traits(e)
	check(e.burn > 0, "reignite")
	e.traits = ["dash"]
	b._hit(b.guns[7], e, 1, "main")
	b.tick += 10
	b._hit(b.guns[7], e, 1, "main")
	check(e.dash == R.DASH_DELAY, "first slow only")
	b.guns.clear()
	b.tick = e.dash - 1
	var before: float = e.d
	b.step()
	check(is_equal_approx(e.d - before, R.STEP * R.DASH_SPEED), "accelerate")
	b.tick = e.dash + R.DASH_TIME - 1
	before = e.d
	b.step()
	check(is_equal_approx(e.d - before, R.STEP), "return to normal")


func _formations() -> void:
	var b := arena(E.new())
	var guard := b.spawn(60, 2)
	var heavy := b.spawn(200, 1)
	heavy.kind = "heavy"
	var gun: Dictionary = b.guns[5]
	gun.at = b.route.pos_at(0)
	check(b.target(gun) == guard, "guard draws first priority")
	gun.mode = "strong"
	check(b.target(gun) == heavy, "strong priority bypasses escort")
	gun.branch = "pierce"
	b.shoot(gun, heavy)
	check(heavy.hp < 200 and guard.hp < 60, "pierce both")
	# Separated pairs can still be hit individually or pierced on a straight.
	b = arena(E.new())
	gun = b.guns[5]
	gun.at = b.route.pos_at(0)
	var first := b.spawn(100, 1)
	var second := b.spawn(100, 1.6)
	var third := b.spawn(100, 3.8)
	gun.branch = "pierce"
	b.shoot(gun, first)
	check(second.hp < 100 and third.hp < 100, "line through gap")
	gun.branch = "sniper"
	b.shoot(gun, third)
	check(b.events.back().damage > R.DAMAGE[R.BALLISTA], "single focused hit")


func _waves(key: String) -> void:
	var s := Run.new(27).state
	for wave in range(6, 11):
		for tier in 3:
			var evo := draft(key, tier)
			var b := Battle.new(s.cards, s.route, wave, evo)
			var ids: Array = E.Carriers.plan(R.forecast(wave), evo.history)[0]
			check(not ids.is_empty(), key + " carriers")
			for i in 2000:
				if b.remaining == 0:
					break
				b.step()
			check(b.remaining == 0 and b.arrivals.size() == b.queue.size(), "complete schedule")
			for i in b.arrivals.size():
				var a: Dictionary = b.arrivals[i]
				check(a.tick == b.queue[i].tick and (key in a.traits) == (a.id in ids), "actual carriers")
				if key == "escort" and key in a.traits and a.kind == "heavy":
					check(i > 0 and b.arrivals[i-1].kind != "heavy" and
						a.tick - b.arrivals[i-1].tick == R.IN_PAIR, "guard precedes heavy")
			if key == "scatter":
				var first := b.arrivals.find_custom(func(a): return "scatter" in a.traits)
				check(b.arrivals[first + 1].tick - b.arrivals[first].tick == R.IN_PAIR and
					b.arrivals[first + 2].tick - b.arrivals[first + 1].tick == R.PAIR_GAP, "pair spacing")
			var starts := b.activations.filter(func(a): return a.action == "start" and not a.boss)
			check(starts.size() == ids.size(), "one activation per carrier")


func _guardian(key: String) -> void:
	var s := Run.new(27).state
	var b := Battle.new(s.cards, s.route, 10, draft(key))
	var boss := {}
	for i in 1000:
		b.step()
		if not b.enemies.is_empty() and b.enemies.back().kind == "guardian":
			boss = b.enemies.back()
			break
	check(not boss.is_empty() and boss.traits.is_empty() and boss.boss == key, "unique boss trait")
	if key == "shell":
		check(boss.cover == 1, "one plate")
	if key == "escort":
		check(b.arrivals[-2].retinue, "boss guard")
	if key == "cocoon":
		check(boss.cocoon, "shield on spawn")
	for i in 500:
		b.step()
	check(not boss.cocoon, "temporary shield expires")
	var log_entries := b.activations.filter(func(a): return a.boss)
	check(log_entries.filter(func(a): return a.action == "start").size() == 1, "single technique")
	if key == "cocoon":
		check(log_entries.back().tick - boss.born == 180, "three seconds")
	if key == "dash":
		check(log_entries.back().action == "end" and log_entries.back().tick - boss.born == 180, "boss dash")
	if key == "molt":
		check(boss.moulted, "boss molt")
	if key == "scatter":
		var adds := b.arrivals.filter(func(a): return a.retinue)
		check(adds.size() == 4 and adds[2].tick - adds[1].tick == R.PAIR_GAP, "two cohorts")


func _cancel() -> void:
	var s := Run.new(27).state
	var b := Battle.new(s.cards, s.route, 10, draft("scatter"))
	var gun: Dictionary = arena(E.new()).guns[5]
	for i in 1000:
		b.step()
		if not b.enemies.is_empty() and b.enemies.back().kind == "guardian":
			b._hit(gun, b.enemies.back(), 10000, "main")
			break
	for i in 500:
		b.step()
	check(b.cancelled.size() == 4 and b.remaining == 0, "cancel pending cohorts")
	check(b.arrivals.size() + b.cancelled.size() == b.queue.size(), "keep unrelated spawns")
