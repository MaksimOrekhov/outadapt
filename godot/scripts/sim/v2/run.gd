extends RefCounted

const Rules = preload("rules.gd")
const State = preload("state.gd")
const Cmd = preload("commands.gd")
const Phase = State.Phase

var state: State
var _entries: Array[Dictionary] = []


func _init(run_seed: int) -> void:
	state = State.new(run_seed)


func journal() -> Dictionary:
	return {
		"rules": Rules.RULESET, "version": Rules.LOG_VERSION,
		"content": Rules.CONTENT_VERSION, "seed": state.seed_value,
		"tick": state.tick, "entries": _entries.duplicate(true),
	}


func submit(action: String) -> bool:
	match action:
		Cmd.PLACE:
			if state.phase != Phase.PREPARE or state.placed:
				return false
			state.placed = true
		Cmd.START:
			if state.phase != Phase.PREPARE or not state.placed:
				return false
			state.phase = Phase.COMBAT
		Cmd.ACCEPT:
			if state.phase != Phase.CHOICE or state.pending_offer < 0:
				return false
			state.pending_offer = -1
			state.rewards += 1
			state.wave += 1
			state.wave_tick = 0
			state.phase = Phase.PREPARE
		_:
			return false
	_entries.append({"tick": state.tick, "action": action})
	return true


# Host speed batches fixed ticks. Never advance past a decision boundary.
func advance(budget: int) -> int:
	var taken := 0
	while taken < budget and state.phase in [Phase.COMBAT, Phase.RESOLVE]:
		state.tick += 1
		taken += 1
		if state.phase == Phase.COMBAT:
			_combat_tick()
		else:
			_resolve()
	return taken


func _combat_tick() -> void:
	state.wave_tick += 1
	if state.wave_tick < Rules.TICKS_PER_WAVE:
		return
	# Temporary one-group pressure probe, independent of the legacy combat model.
	var leaks := 1 + int(state.streams.combat.next() * Rules.LEAK_VARIANTS)
	state.hp = maxi(0, state.hp - leaks)
	state.phase = Phase.LOST if state.hp == 0 else Phase.RESOLVE


func _resolve() -> void:
	if state.wave == Rules.WAVES:
		state.phase = Phase.WON
	else:
		state.pending_offer = int(state.streams.offers.next() * Rules.OFFER_VARIANTS)
		state.phase = Phase.CHOICE


# Replay into a fresh instance. JSON numbers may arrive as floats.
func _advance_to(target: Variant, speed: int) -> bool:
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT] or target != int(target) or target < state.tick:
		return false
	while state.tick < target:
		if advance(mini(speed, int(target) - state.tick)) == 0:
			return false
	return true


func replay(record: Dictionary, speed: int = 1) -> bool:
	if speed not in [1, 2, 4] or state.tick != 0 or not _entries.is_empty():
		return false
	var header := journal()
	for key in ["rules", "version", "content", "seed"]:
		if record.get(key) != header[key]:
			return false
	if not record.get("entries") is Array:
		return false
	for entry in record.entries:
		if not entry is Dictionary or not entry.get("action") is String:
			return false
		if not _advance_to(entry.get("tick"), speed) or not submit(entry.action):
			return false
	return _advance_to(record.get("tick"), speed)
