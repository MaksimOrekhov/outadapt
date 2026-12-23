extends SceneTree

const Slot = preload("../scripts/sim/v2/slot.gd")
const Run = Slot.Run
const C = Run.Cmd
const Phase = Run.Phase
var failures := 0
var folder := "user://test-v2-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
var slot := Slot.new(folder.path_join("outadapt/v2"))
var samples := []


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _initialize() -> void:
	_checks.call_deferred()


func _write(path: String, data: PackedByteArray) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(data)
	file.close()


func _roundtrip(run: Run, label: String, draft := {}) -> void:
	check(slot.save(run,draft,false),label+" write")
	var file := Slot.read_file(slot.path_for(slot.generation))
	samples.append([label,file])
	for speed in [1,4]:
		var restored := Slot.new(slot.directory).restore(speed)
		check(not restored.is_empty(),label+" read")
		if restored.is_empty():
			continue
		var copy: Run = restored.run
		check(copy.state.snapshot()==run.state.snapshot() and copy.journal()==run.journal(),label+" state")
		check(restored.draft==draft and not restored.tips,label+" selection")
		if copy.can_undo():
			var previous: Dictionary = copy.state.history.back()
			check(copy.submit(C.UNDO) and copy.state.cards.hand==previous.hand and copy.state.cards.towers==previous.towers,"undo IDs")
		if copy.state.phase==Phase.CHOICE:
			check(not copy.submit(C.START) and not copy.submit(C.ACCEPT),"no bypass")


func _finish(copy: Run, log_data: Dictionary, speed: int) -> bool:
	for i in range(copy.command_count(),log_data.entries.size()):
		var entry: Dictionary = log_data.entries[i]
		if not copy._advance_to(entry.tick,speed) or not copy.submit(entry.action,entry.id,entry.cell,entry.branch):
			return false
	return copy._advance_to(log_data.tick,speed)


func _campaign() -> void:
	var run := Run.new(14)
	run.trace_enabled = true
	var s := run.state
	for args in [[1,34],[3,50],[2,35]]:
		check(run.submit(C.PLAY,args[0],args[1]),"play")
	_roundtrip(run,"preparation")
	for wave in range(1,11):
		check(run.submit(C.START),"start")
		if wave==1:
			run.advance(140)
			_roundtrip(run,"combat")
			while s.phase==Phase.COMBAT:
				run.advance(1)
			_roundtrip(run,"resolve")
		if wave==10:
			while s.phase==Phase.COMBAT and not s.combat.activations.any(func(a): return a.boss):
				run.advance(1)
			check(s.phase==Phase.COMBAT and s.combat.enemies.any(func(e): return e.kind=="guardian" and e.cover>0),"boss plate")
			_roundtrip(run,"guardian")
		run.advance(5000)
		if wave==10:
			break
		var card: int = s.cards.offers[1 if wave<=5 else 0].id
		var pair: String = s.evolution.offers[2].id if wave==5 else ""
		if wave==5:
			_roundtrip(run,"before")
			var draft := {"pair":pair,"card":card,"folded":true}
			_roundtrip(run,"pending",draft)
			var hud = load("res://scenes/run_v2.tscn").instantiate()
			root.add_child(hud)
			hud.set_physics_process(false)
			hud._open_slot(Slot.new(slot.directory))
			hud._refresh()
			check(hud.folded and hud.selected==card and hud.pair_id==pair and hud.action.disabled,"resume HUD")
			hud._fold()
			hud._act()
			var resumed := Slot.new(slot.directory).restore()
			check(resumed.run.state.rewards==5 and resumed.run.state.evolution.history.size()==1,"atomic HUD accept")
			hud.free()
			slot.restore()
		check(run.submit(C.ACCEPT,card,-1,pair),"accept")
		if wave==5:
			check(not run.submit(C.ACCEPT,card,-1,pair) and s.cards.hand.size()==8 and not run.submit(C.START),"overflow locked")
			_roundtrip(run,"after and overflow")
		if wave>=5:
			for item in s.cards.hand.duplicate():
				for cell in [51,57,59,90,100,106,38,34,35,50,53]+range(160):
					var opts := run.options(item.id,cell)
					if not opts.is_empty():
						check(run.submit(C.PLAY,item.id,cell,opts[0]),"use reward")
						break
	check(s.phase==Phase.WON and s.hp==5,"fixture outcome")
	_roundtrip(run,"victory")
	for sample in samples:
		for speed in [1,4]:
			var restored := slot.verify(sample[1],speed)
			if restored.is_empty():
				check(false,sample[0]+slot.message)
				continue
			var copy: Run = restored.run
			check(_finish(copy,run.journal(),speed) and copy.state.snapshot()==s.snapshot() and copy.checkpoints==run.checkpoints,sample[0]+" outcome")


func _faults() -> void:
	var good := slot.path_for(slot.generation)
	var other := slot.path_for(slot.generation+1)
	var previous := FileAccess.get_file_as_bytes(good)
	_write(other+".tmp",PackedByteArray([1,2]))
	check(slot.restore().run.state.phase==Phase.WON,"ignore partial temp")
	_write(other,previous.slice(0,128))
	check(slot.restore().run.state.phase==Phase.WON and not slot.message.is_empty(),"fallback")
	var record := Slot.read_file(good)
	var bad := record.duplicate(true)
	bad.checks[0].tick += 1
	check(slot.verify(bad,1).is_empty() and slot.message.contains("такте"),"divergence")
	bad = record.duplicate(true)
	bad.snapshot.hp += 1
	check(slot.verify(bad,4).is_empty(),"changed HP")
	bad = samples[5][1].duplicate(true)
	bad.draft.pair = "invalid"
	check(slot.verify(bad,4).is_empty(),"unknown pair")
	for key in ["journal","snapshot"]:
		bad = record.duplicate(true)
		bad[key].version += 1
		check(slot.verify(bad,4).is_empty() and slot.message==Slot.INCOMPATIBLE,key+" version")
	record.format += 1
	record.generation += 1
	var bytes := var_to_bytes(record)
	_write(other,Slot._digest(bytes)+bytes)
	var incompatible := FileAccess.get_file_as_bytes(other)
	check(slot.restore().is_empty() and slot.locked and slot.message==Slot.INCOMPATIBLE,"newer slot locked")
	check(not slot.save(Run.new(1)) and FileAccess.get_file_as_bytes(other)==incompatible and FileAccess.get_file_as_bytes(good)==previous,"preserve both")
	for path in [other,good,other+".tmp"]:
		DirAccess.remove_absolute(path)


func _checks() -> void:
	DirAccess.make_dir_recursive_absolute(folder+"/saves")
	var legacy := [folder+"/saves/slot.json",folder+"/meta.cfg"]
	var sentinel := PackedByteArray([9,0,254,12])
	for path in legacy:
		_write(path,sentinel)
	check(slot.restore().is_empty() and not slot.locked,"empty")
	_campaign()
	_faults()
	for path in legacy:
		check(FileAccess.get_file_as_bytes(path)==sentinel,"legacy untouched")
		DirAccess.remove_absolute(path)
	for path in [slot.directory,folder+"/outadapt",folder+"/saves",folder]:
		DirAccess.remove_absolute(path)
	print("save_v2_check failures: ",failures)
	quit(1 if failures else 0)
