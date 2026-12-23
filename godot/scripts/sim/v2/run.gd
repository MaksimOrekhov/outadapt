extends RefCounted

const Rules = preload("rules.gd")
const State = preload("state.gd")
const Cmd = preload("commands.gd")
const Phase = State.Phase

# Only interactive campaigns and replay verification need this trace.
var trace_enabled := false
var checkpoints: Array[Dictionary] = []
var state: State
var _entries: Array[Dictionary] = []


func _init(run_seed: int, short_mode := true) -> void:
	state = State.new(run_seed, short_mode)


func command_count() -> int:
	return _entries.size()


func _checkpoint() -> void:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(var_to_bytes(state.snapshot()))
	var mark := {"tick": state.tick, "commands": command_count(), "wave": state.wave,
		"phase": state.phase, "hp": state.hp, "digest": hash_context.finish()}
	if state.phase == Phase.CHOICE:
		mark.cards = state.cards.offers.duplicate(true)
		mark.pairs = state.evolution.offers.duplicate(true)
	if state.combat:
		mark.progress = state.combat.enemies.map(func(e): return [e.id, e.d])
		mark.leaks = state.leaks.duplicate(true)
	checkpoints.append(mark)


func journal() -> Dictionary:
	return {
		"rules": Rules.RULESET, "version": Rules.LOG_VERSION,
		"content": Rules.CONTENT_VERSION, "seed": state.seed_value,
		"short_run": state.short_run, "tick": state.tick, "entries": _entries.duplicate(true),
	}


# Hand and phase checks are shared by the client and headless agents.
func options(id: int, cell: int) -> Array:
	if state.phase == Phase.PREPARE:
		for card in state.cards.hand:
			if card.id == id:
				return state.cards.options(card.kind, cell)
	return []


func can_undo() -> bool:
	return state.phase == Phase.PREPARE and not state.history.is_empty()


func submit(action: String, id: int = -1, cell: int = -1, branch: String = "") -> bool:
	# Only hand and towers can change during preparation. Keep the reward boundary,
	# instance allocator, RNG and command journal outside the reversible state.
	var before := {}
	if state.phase == Phase.PREPARE and action in [Cmd.PLAY, Cmd.RELEASE, Cmd.AIM]:
		before = {"hand": state.cards.hand.duplicate(true), "towers": state.cards.towers.duplicate(true)}
	if not _apply(action, id, cell, branch):
		return false
	if not before.is_empty():
		state.history.append(before)
	_entries.append({"tick": state.tick, "action": action, "id": id, "cell": cell, "branch": branch})
	if trace_enabled and action in [Cmd.START, Cmd.ACCEPT]:
		_checkpoint()
	return true


func _apply(action: String, id: int, cell: int, branch: String) -> bool:
	match action:
		Cmd.UNDO:
			if not can_undo() or id != -1 or cell != -1 or branch != "":
				return false
			var previous: Dictionary = state.history.pop_back()
			state.cards.hand = previous.hand
			state.cards.towers = previous.towers
		Cmd.PLAY:
			if state.phase != Phase.PREPARE or not state.cards.play(id, cell, branch):
				return false
		Cmd.RELEASE:
			if state.phase != Phase.PREPARE or cell != -1 or branch != "":
				return false
			if not state.cards.release(id):
				return false
		Cmd.AIM:
			if state.phase not in [Phase.PREPARE, Phase.COMBAT] or id != -1:
				return false
			var tower: Dictionary = state.cards.towers.get(cell, {})
			if tower.is_empty() or branch not in Rules.modes(tower.kind):
				return false
			if tower.get("mode", "first") == branch:
				return false
			tower.mode = branch
			if state.phase == Phase.COMBAT:
				state.combat.guns[cell].mode = branch
		Cmd.START:
			if state.phase != Phase.PREPARE or id != -1 or cell != -1 or branch != "":
				return false
			if not state.cards.can_start():
				return false
			state.leaks.clear()
			state.history.clear()
			state.combat = State.Combat.new(state.cards, state.route, state.wave, state.evolution)
			state.combat.observations = state.evolution.stats
			state.phase = Phase.COMBAT
		Cmd.ACCEPT:
			if state.phase != Phase.CHOICE or cell != -1:
				return false
			# ACCEPT uses the existing string argument for one complete, frozen pair ID.
			var pair := state.evolution.find_pair(branch)
			if State.Evolution.required(state.wave, state.short_run):
				if pair.is_empty():
					return false
			elif branch != "":
				return false
			if not state.cards.accept(id):
				return false
			if not pair.is_empty():
				state.evolution.commit(pair)
			state.combat = null
			state.rewards += 1
			state.wave += 1
			state.wave_tick = 0
			state.phase = Phase.PREPARE
		_:
			return false
	return true


# Host speed batches fixed ticks. Never advance past a decision boundary.
func advance(budget: int) -> int:
	var taken := 0
	while taken < budget and state.phase in [Phase.COMBAT, Phase.RESOLVE]:
		var previous := state.phase
		state.tick += 1
		taken += 1
		if state.phase == Phase.COMBAT:
			_combat_tick()
		else:
			_resolve()
		if trace_enabled and (state.phase != previous or state.tick % Rules.CHECK_INTERVAL == 0):
			_checkpoint()
	return taken


func _combat_tick() -> void:
	state.wave_tick += 1
	var battle := state.combat
	battle.step()
	for hit in battle.events:
		state.damage_by_cell[hit.cell] = state.damage_by_cell.get(hit.cell, 0.0) + hit.damage
		state.kills += int(hit.kill)
	for i in battle.breaches.size():
		var loss := battle.breaches[i]
		var report := battle.escaped[i]
		report.wave = state.wave
		report.absorbed = loss == 1 and state.cards.absorb_normal_leak()
		report.loss = 0 if report.absorbed else mini(loss, state.hp)
		state.leaks.append(report)
		if report.loss > 0:
			state.last_leak = report
		state.hp -= report.loss
		if state.hp == 0:
			state.phase = Phase.LOST
			return
	if battle.remaining == 0 and battle.enemies.is_empty():
		state.cards.fortified = false
		state.phase = Phase.RESOLVE


func _resolve() -> void:
	if state.wave == (Rules.WAVES if state.short_run else Rules.FULL_WAVES):
		state.phase = Phase.WON
	elif state.wave >= Rules.GROUPS.size():
		state.phase = Phase.ACT_COMPLETE
	else:
		if State.Evolution.required(state.wave, state.short_run):
			if not state.evolution.generate(state.wave, state.cards, state.route,
					Rules.forecast(state.wave + 1), state.streams.mutations):
				push_error("No valid evolution draft for wave %d" % state.wave)
				state.phase = Phase.ACT_COMPLETE
				return
		state.cards.generate(state.streams.offers)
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
	for key in ["rules", "version", "content", "seed", "short_run"]:
		if record.get(key) != header[key]:
			return false
	if not record.get("entries") is Array:
		return false
	for entry in record.entries:
		if not entry is Dictionary or not entry.get("action") is String:
			return false
		for key in ["id", "cell"]:
			var n: Variant = entry.get(key)
			if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or n != int(n):
				return false
		if not entry.get("branch") is String or not _advance_to(entry.get("tick"), speed):
			return false
		if not submit(entry.action, int(entry.id), int(entry.cell), entry.branch):
			return false
	return _advance_to(record.get("tick"), speed)


func forecast() -> Array:
	return State.Combat.Schedule.build(Rules.forecast(state.wave), state.evolution.history)
