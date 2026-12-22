extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const R = Run.Rules
const Battle = Run.State.Combat
const C = Run.Cmd
var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func tower(kind: String, level := 1, branch := "", mods := []) -> Dictionary:
	return {"kind": kind, "level": level, "branch": branch, "mods": mods}


func arena(items: Dictionary) -> Battle:
	var state := Run.new(23).state
	state.cards.towers = items
	var battle := Battle.new(state.cards, state.route, 1)
	battle.remaining = 0
	return battle


func _initialize() -> void:
	var count := 0
	for kind in R.BRANCHES:
		for spec in ["I", "II"] + R.BRANCHES[kind]:
			var level := 1 if spec == "I" else (2 if spec == "II" else 3)
			var items := {5: tower(kind, level, spec if level == 3 else "")}
			if kind == R.GENERATOR:
				items[6] = tower(R.BALLISTA)
			var b := arena(items)
			var e := b.spawn(200, 5)
			b.step()
			check(e.hp < 200, kind + spec)
			count += 1
	check(count == 20, "variants")
	_priorities()
	_mark()
	_bolts()
	_cannon()
	_support()
	_ice()
	_fire()
	_replay()
	_compare()
	print("combat_v2_check variants=", count, " failures=", errors)
	quit(1 if errors else 0)


func _priorities() -> void:
	var b := arena({5: tower(R.FROST)})
	var x := b.spawn(80, 5)
	var y := b.spawn(100, 5)
	var gun: Dictionary = b.guns[5]
	check(b.target(gun).id == x.id, "spawn tie")
	gun.mode = "strong"
	check(b.target(gun).id == y.id, "strong")
	gun.mode = "fresh"
	b.shoot(gun, x)
	check(b.target(gun).id == y.id, "fresh")
	b.shoot(gun, y)
	check(b.target(gun).id == x.id, "fresh fallback")


func _mark() -> void:
	var b := arena({4: tower(R.CANNON, 1, "", [R.TRACER]), 5: tower(R.BALLISTA), 6: tower(R.BALLISTA)})
	var leader := b.spawn(200, 5)
	var tail := b.spawn(200, 4)
	b.guns[5].mode = "marked"
	b.step()
	check(b.events[2].marked and b.events[2].damage == 36, "marked bolt")
	check(not b.events[3].marked and b.events[3].damage == 24, "no double spend")
	check(leader.hp == 124 and tail.hp == 184 and tail.mark == 0, "primary only")
	print("Tracer + Ballista: ", b.events[2].damage, " then ", b.events[3].damage)
	tail.mark = b.tick + R.MARK_TIME
	check(b.target(b.guns[5]).id == tail.id, "marked priority")
	b.tick += R.MARK_TIME
	check(b.target(b.guns[5]).id == leader.id, "expired mark")


func _bolts() -> void:
	var b := arena({5: tower(R.BALLISTA, 3, "sniper", [R.SPLIT, R.DOUBLE])})
	var gun: Dictionary = b.guns[5]
	var e := b.spawn(500, 5, 2)
	b.shoot(gun, e)
	check(e.cover == 0 and is_equal_approx(b.events[0].damage, 12.6), "split and sniper")
	check(gun.ready < R.period(tower(R.BALLISTA)), "faster level II")
	for i in 3:
		b.shoot(gun, e)
	check(b.events.size() == 5 and b.events.back().damage == 12, "one half repeat")
	var far := tower(R.BALLISTA, 1, "", [R.RANGE])
	check(R.reach(far) > R.reach(gun) and R.period(far) > R.period(tower(R.BALLISTA)), "range cost")
	b = arena({30: tower(R.BALLISTA, 3, "pierce")})
	for d in [13, 11, 12, 10, 9.5]:
		b.spawn(80, d)
	b.step()
	check(b.events.size() == 3 and b.events[1].target == 3 and b.enemies[3].hp == 80, "ordered pierce cap")


func _cannon() -> void:
	for level in [1, 2]:
		var b := arena({5: tower(R.CANNON, level)})
		b.spawn(100, 5)
		var other := b.spawn(100, 3.5)
		b.step()
		check((other.hp < 100) == (level == 2), "blast radius")
	var siege := arena({5: tower(R.CANNON, 3, "siege")})
	var e := siege.spawn(100, 5, 2)
	siege.step()
	check(e.cover == 0 and e.mark == 121, "siege")
	var b := arena({5: tower(R.CANNON, 3, "grapeshot")})
	b.spawn(100, 5)
	b.step()
	check(b.events.size() == 2 and b.events[1].tag == "secondary", "second burst")


func _support() -> void:
	var b := arena({4: tower(R.GENERATOR), 5: tower(R.BALLISTA), 6: tower(R.GENERATOR)})
	check(b.guns[5].speed == R.AURA_SPEED, "no stacking")
	b = arena({3: tower(R.BALLISTA), 5: tower(R.GENERATOR, 3, "turbine"), 6: tower(R.CANNON)})
	check(b.guns[3].speed == R.AURA_SPEED and b.guns[6].speed == R.TURBINE_SPEED, "wide turbine")
	b = arena({4: tower(R.GENERATOR, 3, "coil"), 5: tower(R.BALLISTA, 1, "", [R.DOUBLE])})
	for i in 4:
		b.spawn(1000, 5 + i)
	for i in 4:
		b.shoot(b.guns[5], b.enemies.front())
	check(b.events.size() == 8 and b.guns[4].charge == 0, "four shots, repeat, three jumps")
	check(b.enemies[1].hp == 988 and b.enemies[3].hp == 1000, "distinct jumps")


func _ice() -> void:
	var b := arena({4: tower(R.FROST), 5: tower(R.FROST, 3, "blizzard")})
	var e := b.spawn(100, 5)
	var second := b.spawn(100, 4)
	b.step()
	check(b.slow(e) == 0.6 and b.slow(second) == 0.35, "slow cap and blizzard")
	b.tick += R.SLOW_TIME[0]
	check(b.slow(e) == 0.35, "longer control")
	b = arena({4: tower(R.FROST, 3, "brittle"), 5: tower(R.BALLISTA), 6: tower(R.BALLISTA)})
	b.spawn(100, 5)
	b.step()
	check(b.events[1].damage == 36 and b.events[2].damage == 24, "brittle once")


func _fire() -> void:
	var b := arena({4: tower(R.BRAZIER, 3, "forge"), 5: tower(R.BALLISTA)})
	b.spawn(100, 5)
	b.step()
	check(is_equal_approx(b.events[1].damage, 33.6), "forge")
	check(b.zones[0].end == 1 + R.FIRE_TIME[1], "longer fire")
	b = arena({4: tower(R.BRAZIER, 3, "wildfire"), 5: tower(R.BALLISTA)})
	b.spawn(20, 5)
	var next := b.spawn(100, 3.2)
	b.step()
	check(next.burn > 0 and next.spread == 0, "spread once")
	for i in R.FIRE_PERIOD:
		b.step()
	check(next.hp < 100, "burn ticks")


func _replay() -> void:
	var run := Run.new(88)
	run.submit(C.PLAY, 1, 5)
	run.submit(C.PLAY, 3, 4)
	check(not run.submit(C.AIM, -1, 4, "marked"), "invalid priority")
	run.submit(C.START)
	run.advance(50)
	check(run.submit(C.AIM, -1, 5, "marked"), "in combat")
	run.advance(73)
	var copy := Run.new(88)
	check(copy.replay(JSON.parse_string(JSON.stringify(run.journal())), 4), "replay")
	check(copy.state.snapshot() == run.state.snapshot(), "same combat state")


func _compare() -> void:
	# Two fixed placements against the same seven units. No test-only stat changes.
	for kind in [R.BALLISTA, R.CANNON]:
		var losses := []
		for cell in [15, 30]:
			var run := Run.new(23)
			run.state.wave = 2
			run.state.cards.towers[cell] = tower(kind, 3, R.BRANCHES[kind][1])
			check(run.submit(C.START), "placement start")
			run.advance(1000)
			check(run.state.phase == Run.Phase.CHOICE, "group finished")
			losses.append(R.HP - run.state.hp)
		print(kind, " leaks on short / straight line: ", losses)
	for layout in [[5, 6, 7, 8], [44, 60, 43, 59], [30, 43, 46, 44], [34, 50, 36, 35]]:
		var run := Run.new(23)
		run.state.wave = 2
		for i in 4:
			check(run.submit(C.PLAY, i + 1, layout[i]), "legal start hand")
		check(run.submit(C.PLAY, 5, layout[0]), "upgrade")
		check(run.submit(C.PLAY, 6, layout[0]), "double")
		run.submit(C.START)
		run.advance(1000)
		check(run.state.phase == Run.Phase.CHOICE, "complete layout")
		print(layout, " leaks ", R.HP - run.state.hp)
