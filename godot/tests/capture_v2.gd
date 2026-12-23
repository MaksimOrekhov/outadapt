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
	for wave in range(1,11):
		if wave==3:
			await _save("ranges")
		screen._act()
		assert(s.phase==Run.Phase.COMBAT)
		if wave in [6,10]:
			for i in 4000:
				screen._physics_process(0.016)
				if s.phase!=Run.Phase.COMBAT:
					break
				if wave==6 and i>=120 and s.combat.enemies.any(func(e): return e.cover>0):
					await _save("battle")
					break
				if wave==10 and s.combat.activations.any(func(a): return a.boss and a.action=="break"):
					await _save("guardian")
					break
		run.advance(5000)
		screen.flashes.clear()
		screen._refresh()
		if wave==10:
			assert(s.phase==Run.Phase.WON)
			await _save("results")
			break
		assert(s.phase==Run.Phase.CHOICE)
		screen._select(s.cards.offers[1 if wave<=5 else 0].id)
		if wave==5:
			screen.pairs.get_child(2).pressed.emit()
			await _save("choice")
			screen._report()
			await _save("breach")
			screen._report()
		screen._act()
		assert(s.phase==Run.Phase.PREPARE)
		if wave>=5:
			for card in s.cards.hand.duplicate():
				for cell in [51,57,59,90,100,106,38,34,35,50,53]+range(160):
					var opts = run.options(card.id,cell)
					if not opts.is_empty():
						assert(run.submit(C.PLAY,card.id,cell,opts[0]))
						break
			screen._refresh()
			if wave==5:
				await _save("forecast")
	quit()
