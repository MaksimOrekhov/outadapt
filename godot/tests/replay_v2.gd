extends SceneTree
## godot --headless --script tests/replay_v2.gd [-- /path/to/campaign-1.bin]
const Slot = preload("../scripts/sim/v2/slot.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var store := Slot.new()
	var path: String
	if args.is_empty():
		if store.restore().is_empty():
			printerr(store.message if store.locked else "Нет сохранённого забега.")
			quit(1)
			return
		path = store.path_for(store.generation)
	else:
		path = args[0]
	var data := Slot.read_file(path)
	if data.is_empty():
		printerr(Slot.CORRUPT)
		quit(1)
		return
	print(path)
	for speed in [1,4]:
		var restored := store.verify(data,speed)
		if restored.is_empty():
			printerr("x",speed," ",store.message)
			quit(1)
			return
		var run: Slot.Run = restored.run
		print("x%d seed=%d tick=%d wave=%d hp=%d phase=%s commands=%d checks=%d OK" % [
			speed,run.state.seed_value,run.state.tick,run.state.wave,run.state.hp,
			Slot.Run.Phase.keys()[run.state.phase],run.command_count(),run.checkpoints.size()])
	for mark in data.checks:
		print("tick=",mark.tick," commands=",mark.commands," hp=",mark.hp," ",mark.digest.hex_encode())
	quit()
