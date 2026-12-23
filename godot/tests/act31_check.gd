extends "act31/batch.gd"
## Short CI gate. The full matrix is intentionally a separate command.


func _initialize() -> void:
	policy = "reserve"
	campaign(7)
	require(completed==3,"three branches")
	var run := Run.new(14)
	for args in [[1,34],[3,50],[2,35]]:
		require(run.submit(C.PLAY,args[0],args[1]),"fixture")
	for wave in range(1,6):
		require(run.submit(C.START),"start")
		run.advance(6000)
		var s := run.state
		var pair: String = s.evolution.offers[1].id if wave==5 else ""
		accept(run,s.cards.offers[1].id,pair)
	var hand := run.state.cards.hand.duplicate(true)
	require(hand.size()==8 and not run.submit(C.START),"overflow")
	require(run.submit(C.RELEASE,hand[0].id) and run.submit(C.UNDO),"release undo")
	require(run.state.cards.hand==hand and not run.submit(C.START),"restore limit")
	if not fault.is_empty() or failed:
		printerr("FAIL act31 ",fault," invalid branches ",failed)
		quit(1)
		return
	print("act31_check OK")
	quit()
