extends SceneTree

const Run = preload("../scripts/sim/v2/run.gd")
const Phase = Run.Phase
const Cmd = Run.Cmd
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func _initialize() -> void:
	for run_seed in [0, 21, 4294967295]:
		_cycle(run_seed)
	_loss()
	_isolation()
	print("run_v2_check failures: ", failures)
	quit(1 if failures else 0)


func _cycle(run_seed: int) -> void:
	var run := Run.new(run_seed)
	var s := run.state
	check(not run.submit(Cmd.START), "empty start")
	for invalid in ["buy", "sell", "vaccine", "lure", "finish_wave", Cmd.ACCEPT]:
		check(not run.submit(invalid), invalid)
	check(run.journal().entries.is_empty(), "invalid commands not recorded")
	check(run.submit(Cmd.PLAY, 1, 5) and run.submit(Cmd.START), "prepare")
	check(not run.submit(Cmd.START) and not run.submit(Cmd.ACCEPT), "combat guards")
	check(not run.submit(Cmd.PLAY, 1, 5), "placement in combat")
	run.advance(17)
	_verify_replay(run)
	while s.phase == Phase.COMBAT and s.wave_tick < 1000:
		run.advance(1)
	check(s.phase == Phase.RESOLVE and s.cards.offers.is_empty(), "resolve")
	_verify_replay(run)
	check(run.advance(4) == 1 and s.phase == Phase.CHOICE, "stop at choice")
	var pending := s.snapshot()
	check(run.advance(4) == 0 and s.snapshot() == pending, "no second resolve")
	var chosen: int = s.cards.offers[0].id
	check(run.submit(Cmd.ACCEPT, chosen) and not run.submit(Cmd.ACCEPT, chosen), "one reward")
	check(run.submit(Cmd.START), "second wave")
	run.advance(1000)
	check(s.phase == Phase.CHOICE and s.rewards == 1 and not s.cards.offers.is_empty(), "wave two")
	check(not run.submit(Cmd.ACCEPT) and run.advance(1) == 0, "waiting for reward")
	_verify_replay(run)
	var bad := run.journal()
	bad.entries[0].action = "sell"
	check(not Run.new(run_seed).replay(bad), "bad input")
	bad = run.journal()
	bad.version += 1
	check(not Run.new(run_seed).replay(bad), "unknown version")
	bad = run.journal()
	bad.tick += 1
	check(not Run.new(run_seed).replay(bad), "unreachable tick")
	_verify_replay(run)


func _verify_replay(run: Run) -> void:
	var record: Dictionary = JSON.parse_string(JSON.stringify(run.journal()))
	for speed in [1, 2, 4]:
		var copy := Run.new(run.state.seed_value)
		check(copy.replay(record, speed), "replay")
		check(copy.state.snapshot() == run.state.snapshot(), "same state x%d" % speed)
		check(copy.journal() == run.journal(), "same journal")


func _loss() -> void:
	var run := Run.new(42)
	run.state.hp = 1
	run.submit(Cmd.PLAY, 1, 5)
	run.submit(Cmd.START)
	run.advance(1000)
	check(run.state.phase == Phase.LOST and run.state.hp == 0, "lethal")
	check(not run.submit(Cmd.ACCEPT) and not run.submit(Cmd.START), "loss terminal")
	check(run.advance(4) == 0 and run.state.cards.offers.is_empty(), "no offer after loss")


func _isolation() -> void:
	var run := Run.new(7)
	var before := run.state.snapshot()
	for i in 30:
		run.state.streams.visual.next()
		run.state.snapshot()
		run.journal()
	check(run.state.snapshot() == before, "UI isolation")
	for key in ["map", "offers", "mutations", "relics"]:
		run.state.streams[key].next()
	check(run.state.streams.combat.a == before.rng.combat, "independent combat RNG")
	check(run.state.route.order == TDMap.classic().order, "single fixed route")
