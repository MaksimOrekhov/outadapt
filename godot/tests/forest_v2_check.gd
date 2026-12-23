extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const R = Run.Rules
const C = Run.Cmd
const Phase = Run.Phase
var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_checks.call_deferred()


func _checks() -> void:
	check(R.HP == 15 and R.GROUPS.size() == 10, "forest configuration")
	_campaign(14, false)
	_campaign(25, true)
	_campaign(25, true, false)
	_boundaries()
	_controls()
	print("forest_v2_check failures: ", errors)
	quit(1 if errors else 0)


func _campaign(run_seed: int, passed: bool, short_mode := true) -> void:
	var run := Run.new(run_seed, short_mode)
	var s := run.state
	var layout := [34, 50, 36, 35]
	for i in 4:
		check(run.submit(C.PLAY, i + 1, layout[i]), "starter")
	check(run.submit(C.PLAY, 5, 34) and run.submit(C.PLAY, 6, 34), "upgrade")
	for wave in range(1, 11):
		var expected := []
		for group in R.forecast(wave):
			for i in group.count:
				expected.append({"id": expected.size() + 1, "tick": group.first + i * group.gap,
					"kind": group.kind, "loss": group.loss})
		var preview := run.forecast()
		check(preview.size() == expected.size(), "no extra enemies")
		for row in preview:
			var base: Dictionary = expected[row.id - 1]
			check(base.kind == row.kind and base.loss == row.loss, "original composition")
			if wave <= 5:
				check(row.traits.is_empty() and base.tick == row.tick, "unchanged early waves")
		check(run.submit(C.START), "manual start")
		run.advance(4000)
		var actual := []
		for row in preview:
			if row.id in s.combat.cancelled:
				check(row.retinue and s.combat.boss_dead, "only unspawned retinue")
				continue
			actual.append({"id": row.id, "tick": row.tick, "kind": row.kind, "loss": row.loss,
				"traits": row.traits, "boss": row.boss, "retinue": row.retinue})
		check(s.combat.arrivals == actual, "forecast wave %d" % wave)
		if wave == 5:
			check(expected.back().kind == "elite", "elite squad")
		if wave == 10:
			break
		if s.phase != Phase.CHOICE:
			check(false, "early exit wave %d" % wave)
			return
		var card := s.cards.offers[0]
		var pair_id: String = s.evolution.offers[0].id if wave == 5 else ""
		check(run.submit(C.ACCEPT, card.id, -1, pair_id), "reward")
		for cell in layout + range(160):
			var options := run.options(card.id, cell)
			if not options.is_empty():
				check(run.submit(C.PLAY, card.id, cell, options[0]), "use reward")
				break
	check(s.phase == (Phase.WON if short_mode else Phase.ACT_COMPLETE), "act boundary")
	check(s.combat.guardian_passed == passed and s.hp == (10 if passed else 15), "guardian")
	check(s.evolution.history.size() == 1 and R.STARTING_HAND.size() + s.rewards == 15, "budget")
	check(s.rewards == 9 and s.cards.offers.is_empty(), "no tenth draft")
	check(not run.submit(C.START) and not run.submit(C.ACCEPT) and run.advance(4) == 0, "locked")
	var record: Dictionary = JSON.parse_string(JSON.stringify(run.journal()))
	for speed in [1, 2, 4]:
		var copy := Run.new(run_seed, short_mode)
		check(copy.replay(record, speed) and copy.state.snapshot() == s.snapshot(), "replay")
	print("forest seed=", run_seed, " hp=", s.hp, " passed=", passed, " short=", short_mode)


func _boundaries() -> void:
	var run := Run.new(25)
	var s := run.state
	s.wave = 10
	s.hp = 5
	s.cards.fortified = true
	run.submit(C.PLAY, 1, 5)
	run.submit(C.START)
	var battle := s.combat
	var boss := battle.spawn(9999, s.route.length - 0.01)
	boss.kind = "guardian"
	boss.loss = 5
	check(run.advance(4) == 1 and s.hp == 0 and s.phase == Phase.LOST, "immediate loss")
	check(battle.remaining > 0 and s.cards.fortified and s.cards.offers.is_empty(), "pending queue")
	run = Run.new(25)
	s = run.state
	s.wave = 4
	s.cards.fortified = true
	run.submit(C.PLAY, 1, 5)
	run.submit(C.START)
	run.advance(1)
	s.combat.enemies.clear()
	run.advance(4)
	check(s.phase == Phase.COMBAT and s.combat.remaining > 0, "empty spawn gap")
	s.combat.spawn(9999, s.route.length - 0.01).loss = 2
	run.advance(1)
	check(s.hp == 13 and s.cards.fortified, "heavy bypasses shield")


func _controls() -> void:
	var scene = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	check(scene.forecast.text.contains("×5"), "preview")
	scene.run.submit(C.PLAY, 1, 5)
	scene.action.pressed.emit()
	scene.pause_button.pressed.emit()
	scene._physics_process(0.0)
	check(scene.run.state.tick == 0, "paused")
	check(scene.run.submit(C.AIM, -1, 5, "strong"), "aim while paused")
	scene.pause_button.pressed.emit()
	for i in 3:
		scene.controls.get_child(i + 1).pressed.emit()
		var before: int = scene.run.state.tick
		scene._physics_process(0.0)
		check(scene.run.state.tick == before + (1 << i), "speed")
	scene.free()
