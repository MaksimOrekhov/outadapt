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
	var run = scene.Run.new(14)
	scene.run = run
	var s = run.state
	for args in [[1,34],[3,50],[2,35]]:
		check(run.submit(scene.C.PLAY,args[0],args[1]),"place")
	for wave in range(1,6):
		check(run.submit(scene.C.START),"start")
		run.advance(5000)
		if wave<5:
			check(run.submit(scene.C.ACCEPT,s.cards.offers[1].id),"reward")
	scene._refresh()
	check(s.hp==5 and s.leaks.size()>0 and not s.last_leak.last.is_empty(),"last hit")
	check(scene.guide.evidence(s.evolution.stats.data).contains("%"),"evidence")
	_key(scene,KEY_T)
	_key(scene,KEY_2)
	_key(scene,KEY_F3)
	var pair = scene.pair_id
	var card = scene.selected
	_key(scene,KEY_ENTER)
	_key(scene,KEY_ESCAPE)
	_key(scene,KEY_R)
	check(scene.guide.report and not scene.pairs.visible,"review")
	_key(scene,KEY_ESCAPE)
	check(scene.folded and not scene.guide.report,"back to field")
	_key(scene,KEY_ESCAPE)
	check(scene.selected==card and scene.pair_id==pair and s.wave==5,"draft preserved")
	_key(scene,KEY_SPACE)
	check(not scene.guide.tips and s.wave==6 and s.phase==scene.Phase.PREPARE,"optional help")
	check(s.evolution.history.back().id==pair and s.cards.hand.back().id==card,"both accepted")
	scene.free()
	print("guidance_v2_check failures: ",errors)
	quit(1 if errors else 0)
