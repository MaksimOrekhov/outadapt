extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const C = Run.Cmd
const R = Run.Rules
const E = Run.State.Evolution
const Phase = Run.Phase
var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		if errors < 12:
			printerr("FAIL ", label)


func _initialize() -> void:
	_checks.call_deferred()


func _checks() -> void:
	_observe()
	_commands()
	_signals()
	_drafts()
	_ui()
	print("evolution_v2_check failures: ", errors)
	quit(1 if errors else 0)


func _observe() -> void:
	var obs := E.Observations.new()
	check(obs.ranked().is_empty(), "zero denominators")
	var run := Run.new(0)
	run.submit(C.PLAY, 1, 5)
	run.submit(C.START)
	var battle := run.state.combat
	for kind in ["guardian", "summoned", "basic"]:
		var enemy := battle.spawn(3)
		enemy.kind = "guardian" if kind == "guardian" else "basic"
		enemy.summoned = kind == "summoned"
		battle._hit(battle.guns[5], enemy, 100, "main")
		run.state.evolution.stats.travel(enemy, true)
	var d: Dictionary = run.state.evolution.stats.data
	check(d.damage == 3 and d.shell == 3 and d.kills == 1 and d.ticks == 1, "clipped damage")
	check(d.cells[5] == 3 and d.cocoon == 1 and d.deaths.size() == 1, "source and death")
	for key in E.Observations.THRESHOLDS:
		obs = E.Observations.new()
		var value: int = E.Observations.THRESHOLDS[key]
		obs.data.damage = 100
		obs.data.ticks = 100
		obs.data.kills = 100
		for delta in [-1, 0, 1]:
			if key == "escort":
				obs.data.cells[5] = value + delta
			else:
				obs.data[key] = value + delta
			check(obs.ranked().size() == int(delta >= 0), key + " threshold")
	obs.data.merge({"shell": 50, "scatter": 35, "molt": 0, "cells": {}}, true)
	check(obs.ranked()[0].key == "scatter", "stable tie")


func _fixture(seed_value: int) -> Run:
	var run := Run.new(seed_value)
	run.submit(C.PLAY, 1, 34)
	run.state.wave = 5
	run.state.phase = Phase.RESOLVE
	return run


func _commands() -> void:
	var run := _fixture(26)
	var s := run.state
	var e := s.evolution
	s.cards.generate(s.streams.offers, [])
	run.advance(1)
	var id: int = s.cards.offers[0].id
	var frozen := s.snapshot()
	var pairs := e.offers
	check(pairs.size() == 3 and not s.cards.fortified, "shield awaits pair")
	var mixed: String = pairs[0].id.replace(pairs[0].mutation, pairs[1].mutation)
	for key in ["", "unknown", mixed, pairs[0].mutation, pairs[0].bonus.id]:
		check(not run.submit(C.ACCEPT, id, -1, key), "reject partial")
	check(not run.submit(C.START) and not run.submit(C.ACCEPT, -1, -1, pairs[0].id), "locked")
	check(not run.submit(C.ACCEPT, id, 1, pairs[0].id), "no cell")
	check(run.advance(4) == 0 and s.snapshot() == frozen, "atomic failure")
	var chosen: String = pairs[1].id
	check(run.submit(C.ACCEPT, id, -1, chosen), "accept pair")
	check(not run.submit(C.ACCEPT, id, -1, chosen) and s.cards.fortified, "only once")
	check(e.history.size() == 1 and e.history[0].id == chosen and e.offers.is_empty(), "one pair")
	run = _fixture(42)
	s = run.state
	for i in 2:
		s.cards.hand.append(s.cards._instance(R.BALLISTA))
	run.advance(1)
	id = s.cards.offers[0].id
	check(run.submit(C.ACCEPT, id, -1, s.evolution.offers[0].id), "overflow reward")
	var boundary := s.snapshot()
	check(s.cards.hand.size() == 8 and not run.submit(C.START), "eight cards")
	check(run.submit(C.RELEASE, id) and run.submit(C.UNDO) and boundary == s.snapshot(), "undo")
	check(s.evolution.history.size() == 1, "confirmed pair survives undo")
	for wave in range(1, 31):
		check(E.required(wave, true) == (wave == 5), "short")
		check(E.required(wave, false) == (wave in [5, 10, 15, 20, 25]), "full")
	run = Run.new(10, false)
	run.state.phase = Phase.RESOLVE
	run.state.wave = 30
	run.advance(1)
	check(run.state.phase == Phase.WON and run.state.cards.offers.is_empty(), "no final reward")


func _signals() -> void:
	for kind in [R.CANNON, R.BRAZIER, R.FROST, R.BALLISTA]:
		var s := _fixture(60).state
		s.cards.hand.clear()
		s.cards.towers[34].kind = kind
		var e := s.evolution
		e.stats.data.merge({"damage": 100, "molt": 90, "ticks": 100, "dash": 95}, true)
		if kind == R.BRAZIER:
			s.cards.towers[50] = {"kind": R.BALLISTA, "level": 1, "mods": [], "branch": ""}
		check(e.generate(5, s.cards, s.route, R.forecast(6), s.streams.mutations), "single type")
		var keys := e.offers.map(func(p): return p.mutation)
		check(("dash" in keys) == (kind == R.FROST), "dash requires frost")
		check(("molt" in keys) == (kind == R.BRAZIER), "molt requires fire")
		if kind == R.CANNON:
			check("shell" not in keys, "no direct hits")
		for pair in e.offers:
			if pair.fact.is_empty():
				check(pair.reason == "Новая тактика улья", "honest fallback")
			for id in pair.carriers:
				check(id >= 1 and id <= 9, "actual queue ID")
			if pair.mutation == "escort":
				for i in range(0, pair.carriers.size(), 2):
					check(pair.carriers[i] > 3 and pair.carriers[i + 1] <= 3, "guard then heavy")


func _drafts() -> void:
	var groups := [{"kind": "basic", "count": 24}, {"kind": "heavy", "count": 12}]
	for n in 100:
		var s := _fixture(n).state
		var e := s.evolution
		s.cards.hand.clear()
		if n == 0:
			for cell in TDConfig.COLS * TDConfig.ROWS:
				if not s.cards.options(R.BALLISTA, cell).is_empty():
					s.cards.towers[cell] = {"kind": R.BALLISTA, "level": 3, "branch": "pierce",
						"mods": [R.DOUBLE, R.TRACER, R.SPLIT]}
		for wave in [5, 10, 15, 20, 25]:
			e.stats.data.merge({"damage": 100, "shell": 65, "scatter": 35, "cells": {34: 60},
				"kills": 10, "cocoon": 9}, true)
			if not e.generate(wave, s.cards, s.route, groups, s.streams.mutations):
				check(false, "draft %d/%d" % [n, wave])
				break
			var frozen := s.snapshot()
			e.generate(wave, s.cards, s.route, groups, s.streams.mutations)
			check(frozen == s.snapshot(), "frozen")
			var seen := {}
			var bonuses := {}
			var reactions := 0
			for i in 3:
				var p: Dictionary = e.offers[i]
				seen[p.mutation] = true
				bonuses[p.bonus.id] = true
				reactions += int(not p.fact.is_empty())
				check(p.risk == i and p.mutation in E.RESERVE and not p.carriers.is_empty(), "legal")
				var slots := {}
				for j in p.plan.size():
					var key: String = (e.history + [p])[j].mutation
					for carrier in p.plan[j]:
						if not slots.has(carrier):
							slots[carrier] = []
						check(key not in slots[carrier] and slots[carrier].size() < 2, "carrier cap")
						slots[carrier].append(key)
			check(seen.size() == 3 and bonuses.size() == 3 and reactions <= 2, "three distinct")
			e.commit(e.offers[(n + wave) % 3])
			check(e.stats.ranked().is_empty(), "new window")
	print("100 seeds × 5 milestones")


func _ui() -> void:
	var scene = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.run = _fixture(30)
	scene.run.advance(1)
	scene._refresh()
	scene.row.get_child(0).pressed.emit()
	check(scene.action.disabled and scene.pairs.get_child_count() == 3, "pair required")
	scene.pairs.get_child(1).pressed.emit()
	check(not scene.action.disabled, "both selected")
	scene.action.pressed.emit()
	check(scene.run.state.wave == 6 and scene.pairs.get_child_count() == 0, "next preparation")
	scene.free()
