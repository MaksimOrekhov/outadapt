extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const C = Run.Cmd
var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_checks.call_deferred()


func _checks() -> void:
	_history()
	_overflow()
	_boundaries()
	_ui()
	print("undo_v2_check failures: ", errors)
	quit(1 if errors else 0)


func _replay(run: Run) -> void:
	for speed in [1, 2, 4]:
		var copy := Run.new(run.state.seed_value)
		check(copy.replay(JSON.parse_string(JSON.stringify(run.journal())), speed), "valid replay")
		check(copy.state.snapshot() == run.state.snapshot(), "same state x%d" % speed)
		check(copy.journal() == run.journal(), "same command order")


func _history() -> void:
	var run := Run.new(24)
	var start := run.state.snapshot()
	check(not run.submit(C.UNDO), "empty stack")
	check(run.submit(C.PLAY, 4, 6), "generator")
	check(not run.submit(C.START) and run.can_undo(), "failed start")
	check(run.submit(C.UNDO) and run.state.snapshot() == start, "generator returned")
	var states := []
	for args in [[C.PLAY, 1, 5], [C.PLAY, 2, 5], [C.PLAY, 5, 5, "sniper"],
			[C.PLAY, 6, 5], [C.AIM, -1, 5, "strong"]]:
		states.append(run.state.snapshot())
		check(run.submit.callv(args), "accepted move")
	var prior := run.journal()
	check(not run.submit(C.AIM, -1, 5, "strong"), "same mode")
	check(not run.submit(C.PLAY, 3, 5), "cannot replace")
	check(not run.submit(C.UNDO, 4), "invalid payload")
	check(prior == run.journal(), "failed moves excluded")
	while not states.is_empty():
		check(run.submit(C.UNDO), "pop step")
		check(run.state.snapshot() == states.pop_back(), "exact restoration")
		_replay(run)
	check(not run.can_undo(), "all undone")


func _overflow() -> void:
	var run := Run.new(25)
	var cards := run.state.cards
	for i in 2:
		cards.hand.append({"id": 100 + i, "kind": Run.Rules.CANNON})
	var before := cards.snapshot()
	check(run.submit(C.RELEASE, 3), "discard")
	check(run.submit(C.UNDO) and cards.snapshot() == before, "restore overflow and order")
	check(run.submit(C.PLAY, 1, 5) and run.submit(C.UNDO), "undo play at eight")
	check(cards.snapshot() == before, "all eight restored")


func _boundaries() -> void:
	var run := Run.new(26)
	for id in [1, 2]:
		run.submit(C.PLAY, id, 5)
	run.submit(C.PLAY, 5, 5, "sniper")
	check(run.submit(C.UNDO) and run.submit(C.PLAY, 5, 5, "pierce"), "reconsider III")
	check(run.submit(C.START) and run.state.history.is_empty(), "commit")
	check(run.submit(C.AIM, -1, 5, "marked") and not run.submit(C.UNDO), "combat mode")
	run.advance(1000)
	check(run.state.phase == Run.Phase.CHOICE and not run.submit(C.UNDO), "choice locked")
	var reward: int = run.state.cards.offers[0].id
	check(run.submit(C.ACCEPT, reward) and not run.can_undo(), "reward locked")
	var boundary := run.state.snapshot()
	check(not run.submit(C.PLAY, 3, 5), "fixed type")
	check(run.submit(C.PLAY, 3, 7) and run.submit(C.UNDO), "next wave undo")
	check(run.state.snapshot() == boundary and not run.submit(C.UNDO), "fixed III, aim, reward")
	_replay(run)
	run.submit(C.START)
	run.advance(1000)
	check(run.state.phase == Run.Phase.CHOICE and not run.submit(C.UNDO), "second choice locked")
	_replay(run)


func _ui() -> void:
	var scene = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	check(scene.undo_button.disabled, "initial button")
	scene.row.get_child(0).pressed.emit()
	var click := InputEventMouseButton.new()
	click.position = scene.ORIGIN + Vector2(5.5, 0.5) * scene.CELL
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	scene._unhandled_input(click)
	check(not scene.undo_button.disabled, "enabled after building")
	scene._unhandled_input(click)
	check(scene.aim.visible and scene.run.state.history.size() == 1, "inspect without changing priority")
	scene._unhandled_input(click)
	scene.undo_button.pressed.emit()
	check(scene.run.state.cards.towers.size() == 1, "button undoes priority only")
	scene.row.get_child(0).pressed.emit()
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	scene._unhandled_input(key)
	check(scene.selected == -1 and scene.run.can_undo(), "escape cancels preview")
	key.keycode = KEY_Z
	key.ctrl_pressed = true
	key.echo = true
	scene._unhandled_input(key)
	check(scene.run.can_undo(), "ignore repeat")
	key.echo = false
	scene._unhandled_input(key)
	check(scene.undo_button.disabled and scene.row.get_child_count() == 6, "Ctrl+Z")
	scene.free()
