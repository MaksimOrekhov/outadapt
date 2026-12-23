extends SceneTree

var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_checks.call_deferred()


func _key(scene, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	scene._input(event)


func _checks() -> void:
	var scene = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	var s = scene.run.state
	_key(scene, KEY_1)
	_key(scene, KEY_LEFT)
	_key(scene, KEY_ENTER)
	check(s.cards.towers.has(88), "keyboard placement")
	scene._undo()
	var first = scene.row.get_child(0)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	first.gui_input.emit(mouse)
	var move := InputEventMouseMotion.new()
	move.position = scene.ORIGIN + Vector2(2.5,2.5) * scene.CELL
	scene._input(move)
	mouse.position = move.position
	mouse.pressed = false
	scene._input(mouse)
	check(s.cards.towers.has(34) and s.cards.hand.size()==5, "drag placement")
	scene._click(34)
	check(scene.aim.visible and scene.radius(34)>0, "tower inspected")
	_key(scene, KEY_P)
	check(s.cards.towers[34].mode == "strong", "priority")
	scene._select(2)
	scene._click(16)
	check(s.cards.hand.size()==5 and scene.selected==2, "road blocked")
	_key(scene, KEY_ESCAPE)
	check(scene.selected == -1, "escape")
	for kind in [scene.R.FROST, scene.R.RANGE, scene.R.TRACER]:
		s.cards.hand.append(s.cards._instance(kind))
	scene._refresh()
	await process_frame
	_key(scene,KEY_8)
	await process_frame
	await process_frame
	check(scene.action.disabled and scene.drop.visible and scene.scroll.scroll_horizontal>0, "overflow")
	_key(scene,KEY_DELETE)
	check(s.cards.hand.size()==7 and not scene.action.disabled, "release")
	scene._undo()
	check(s.cards.hand.size()==8 and scene.action.disabled, "restore overflow")
	s.phase = scene.Phase.CHOICE
	s.cards.generate(s.streams.offers)
	scene._refresh()
	_key(scene,KEY_1)
	_key(scene,KEY_ESCAPE)
	_key(scene,KEY_SPACE)
	check(scene.folded and s.phase==scene.Phase.CHOICE and scene.action.disabled, "folded blocks start")
	_key(scene,KEY_ESCAPE)
	check(scene.selected==s.cards.offers[0].id and not scene.folded, "preserve draft")
	scene.free()
	print("hud_v2_check failures: ",errors)
	quit(1 if errors else 0)
