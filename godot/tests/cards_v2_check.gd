extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const R = Run.Rules
const C = Run.Cmd
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	_hand()
	_rewards()
	_overflow()
	_exhaustion()
	_scene_check()
	print("cards_v2_check failures: ", failures)
	quit(1 if failures else 0)


func _hand() -> void:
	var run := Run.new(21)
	var cards := run.state.cards
	check(cards.hand.size() == 6, "six cards")
	for i in R.STARTING_HAND.size():
		check(cards.hand[i] == {"id": i + 1, "kind": R.STARTING_HAND[i]}, "initial ID")
	var before := run.state.snapshot()
	for cell in [-1, 16, 160]:
		check(not run.submit(C.PLAY, 1, cell), "invalid cell")
	check(not run.submit(C.PLAY, 5, 5), "upgrade empty")
	check(not run.submit(C.PLAY, 6, 5), "modify empty")
	check(not run.submit(C.RELEASE, 1), "no discard without overflow")
	check(not run.submit(C.PLAY, 99, 5), "unknown instance")
	check(run.state.snapshot() == before and run.journal().entries.is_empty(), "atomic rejection")
	check(run.submit(C.PLAY, 4, 6) and not run.submit(C.START), "generator alone")
	check(not run.submit(C.PLAY, 6, 6), "incompatible modifier")
	check(run.submit(C.PLAY, 1, 5), "build")
	check(not run.submit(C.PLAY, 1, 4), "spent instance")
	check(not run.submit(C.PLAY, 3, 5), "replacement forbidden")
	check(run.submit(C.PLAY, 2, 5), "duplicate level II")
	check(run.options(5, 5) == ["sniper", "pierce"], "available forks")
	check(not run.submit(C.PLAY, 5, 5) and not run.submit(C.PLAY, 5, 5, "coil"), "branch required")
	check(run.submit(C.PLAY, 5, 5, "pierce"), "level III")
	check(run.submit(C.PLAY, 6, 5), "modifier")
	var replay := Run.new(21)
	check(replay.replay(JSON.parse_string(JSON.stringify(run.journal()))), "branch replay")
	check(replay.state.snapshot() == run.state.snapshot(), "same tower and hand")
	# Fixture IDs outside the ordinary starting range.
	for kind in [R.BALLISTA, R.UPGRADE, R.DOUBLE, R.TRACER, R.SPLIT, R.RANGE]:
		cards.hand.append({"id": 100 + cards.hand.size(), "kind": kind})
	check(not run.submit(C.PLAY, 101, 5), "duplicate at cap")
	check(not run.submit(C.PLAY, 102, 5), "upgrade at cap")
	check(run.submit(C.PLAY, 101, 7), "duplicate builds elsewhere")
	check(not run.submit(C.PLAY, 103, 5), "duplicate modifier")
	check(run.submit(C.PLAY, 104, 5) and run.submit(C.PLAY, 105, 5), "three slots")
	check(not run.submit(C.PLAY, 106, 5), "fourth slot")
	check(cards.towers[5].level == 3 and cards.towers[5].mods.size() == 3, "caps")


func _rewards() -> void:
	for run_seed in 100:
		var run := Run.new(run_seed)
		var cards := run.state.cards
		run.submit(C.PLAY, 1, 5)
		var saved := cards.hand.duplicate(true)
		check(run.submit(C.START), "start")
		check(run.options(2, 5).is_empty() and not run.submit(C.PLAY, 2, 5), "combat lock")
		run.advance(1000)
		check(saved == cards.hand, "held cards")
		check(cards.offers.size() == 3, "three choices")
		var kinds := {}
		for card in cards.offers:
			kinds[card.kind] = true
			check(not cards.options(card.kind, 5).is_empty() or not cards.options(card.kind, 7).is_empty(), "legal reward")
		check(kinds.size() == 3, "unique choices")
		check(cards.offers[0].kind == R.BALLISTA or not R.BRANCHES.has(cards.offers[0].kind), "develop")
		check(cards.offers[1].kind in R.BRANCHES and cards.offers[1].kind != R.BALLISTA, "expand")
		var frozen := run.state.snapshot()
		cards.generate(run.state.streams.offers)
		check(not run.submit(C.ACCEPT, 999) and frozen == run.state.snapshot(), "frozen")
		var pick: Dictionary = cards.offers[run_seed % 3]
		check(run.submit(C.ACCEPT, pick.id) and not run.submit(C.ACCEPT, pick.id), "exactly once")
		check(cards.hand.back() == pick and cards.offers.is_empty(), "chosen ID preserved")
		run.submit(C.START)
		run.advance(1000)
		check(run.state.phase == Run.Phase.CHOICE and not cards.offers.is_empty(), "second reward")
		var copy := Run.new(run_seed)
		check(copy.replay(run.journal(), 4) and copy.state.snapshot() == run.state.snapshot(), "repeat")


func _overflow() -> void:
	var run := Run.new(4)
	run.submit(C.PLAY, 1, 5)
	var cards := run.state.cards
	for i in 2:
		cards.hand.append({"kind": R.BALLISTA, "id": 100 + i})
	check(run.submit(C.START), "carry seven")
	run.advance(1000)
	run.submit(C.ACCEPT, cards.offers[0].id)
	check(cards.hand.size() == 8 and not run.submit(C.START), "overflow blocks start")
	check(run.submit(C.RELEASE, 101) and not run.submit(C.RELEASE, 100), "explicit release")
	check(cards.hand.size() == 7 and run.submit(C.START), "back to seven")


func _exhaustion() -> void:
	var run := Run.new(8)
	var cards := run.state.cards
	var rng: TDRng = run.state.streams.offers
	cards.generate(rng, [R.BALLISTA, R.BALLISTA, R.CANNON])
	check(cards.offers.size() == 2, "short pool")
	cards.offers.clear()
	cards.generate(rng, [])
	check(cards.offers.size() == 1 and cards.offers[0].kind == R.FORTIFY, "empty pool")
	cards.offers.clear()
	for cell in TDConfig.COLS * TDConfig.ROWS:
		if not cards.options(R.BALLISTA, cell).is_empty():
			cards.towers[cell] = {"kind": R.BALLISTA, "level": 3, "branch": "sniper",
				"mods": [R.DOUBLE, R.TRACER, R.SPLIT]}
	cards.towers[5].level = 1
	cards.generate(rng)
	check(cards.offers.size() == 2, "full field still allows upgrades")
	cards.offers.clear()
	cards.towers[5].level = 3
	run.submit(C.START)
	run.advance(1000)
	check(cards.offers.size() == 1 and cards.offers[0].kind == R.FORTIFY, "no targets")
	var size := cards.hand.size()
	run.submit(C.ACCEPT, cards.offers[0].id)
	check(cards.fortified and cards.hand.size() == size, "automatic shield")
	var hp := run.state.hp
	cards.towers.clear()
	cards.towers[5] = {"kind": R.BALLISTA, "level": 1, "branch": "", "mods": []}
	var expected: int = R.forecast(2)[0].count - 1
	run.submit(C.START)
	run.state.combat.groups[0].hp = 10000
	run.advance(1000)
	check(not cards.fortified and run.state.hp == hp - expected, "one leak absorbed")


func _click(scene: Node, cell: int) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = scene.ORIGIN + (Vector2(Run.State.Cards.position(cell)) + Vector2.ONE * 0.5) * scene.CELL
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_LEFT
	scene._unhandled_input(mouse)


func _scene_check() -> void:
	var scene = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	check(scene.row.get_child_count() == 6 and scene.action.disabled, "initial UI")
	for i in 2:
		scene.row.get_child(0).pressed.emit()
		_click(scene, 5)
	scene.row.get_child(2).pressed.emit()
	_click(scene, 5)
	check(scene.row.get_child_count() == 3, "branch buttons")
	scene.row.get_child(2).pressed.emit()
	check(scene.run.state.cards.towers[5].level == 2, "cancel branch")
	scene.row.get_child(2).pressed.emit()
	_click(scene, 5)
	scene.row.get_child(0).pressed.emit()
	check(scene.run.state.cards.towers[5].branch == "sniper", "branch applied")
	scene.action.pressed.emit()
	for i in 1000:
		if scene.run.state.phase == Run.Phase.CHOICE:
			break
		scene._physics_process(0.016)
	check(scene.action.disabled and scene.row.get_child_count() == 3, "select before confirm")
	scene.row.get_child(0).pressed.emit()
	scene.row.get_child(1).pressed.emit()
	check(scene.run.state.cards.hand.size() == 3, "no early award")
	scene.action.pressed.emit()
	check(scene.run.state.cards.hand.size() == 4, "UI confirms once")
	scene.free()
