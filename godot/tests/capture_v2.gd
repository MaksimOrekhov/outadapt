extends SceneTree
## Real viewport captures from a reproducible campaign. No injected cards or HP.
const Run = preload("../scripts/sim/v2/run.gd")
const C = Run.Cmd
var screen
var directory: String


func _initialize() -> void:
	_capture.call_deferred()


func _save(label: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var file := "%s/%s-%dx%d.png" % [directory, label, frame.get_width(), frame.get_height()]
	var err := frame.save_png(file)
	print(file, " seed=14 tick=", screen.run.state.tick, " hand=", screen.run.state.cards.hand.size())
	if err != OK:
		quit(1)


func _capture() -> void:
	directory = OS.get_environment("CAPTURE_DIR")
	if directory.is_empty():
		directory = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(directory)
	screen = load("res://scenes/run_v2.tscn").instantiate()
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.run = Run.new(14)
	screen._refresh()
	await _save("start")
	var run = screen.run
	var s = run.state
	for args in [[1,34],[3,50],[2,35]]:
		assert(run.submit(C.PLAY,args[0],args[1]))
	for wave in range(1,6):
		assert(run.submit(C.START))
		run.advance(4000)
		assert(s.phase == Run.Phase.CHOICE)
		screen._refresh()
		if wave == 5:
			await _save("choice")
		var pair: String = s.evolution.offers[1].id if wave == 5 else ""
		assert(run.submit(C.ACCEPT,s.cards.offers[1].id,-1,pair))
		screen._refresh()
		if wave == 4:
			assert(s.cards.hand.size()==7)
			await _save("seven")
			screen._select(4)
			screen.cursor = 51
			screen._inspect()
			await _save("placement")
			screen._select(-1)
	assert(s.cards.hand.size()==8)
	screen._select(s.cards.hand.back().id)
	await process_frame
	await process_frame
	assert(screen.scroll.scroll_horizontal > 0)
	await _save("overflow")
	for card in s.cards.hand.duplicate():
		if s.cards.hand.size() <= 3:
			break
		for cell in [51,57,59,90,100,106,38,34,35,50,53]:
			var options = run.options(card.id,cell)
			if not options.is_empty():
				assert(run.submit(C.PLAY,card.id,cell,options[0]))
				break
	screen._select(-1)
	screen._act()
	assert(s.phase == Run.Phase.COMBAT)
	screen._click(34)
	for i in 350:
		screen._physics_process(0.016)
		if i >= 200 and not screen.flashes.is_empty():
			break
	await _save("battle")
	quit()
