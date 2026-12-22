extends RefCounted

const Rules = preload("rules.gd")

var hand: Array[Dictionary] = []
var offers: Array[Dictionary] = []
var towers := {} # row-major cell ID -> tower
var fortified := false
var _next_id := 1
var _route: TDMap


func _init(route: TDMap) -> void:
	_route = route
	for kind in Rules.STARTING_HAND:
		hand.append(_instance(kind))


func _instance(kind: String) -> Dictionary:
	var card := {"id": _next_id, "kind": kind}
	_next_id += 1
	return card


func snapshot() -> Dictionary:
	return {
		"hand": hand.duplicate(true), "offers": offers.duplicate(true),
		"towers": towers.duplicate(true), "next_id": _next_id, "fortified": fortified,
	}


static func position(cell: int) -> Vector2i:
	return Vector2i(cell % TDConfig.COLS, floori(float(cell) / TDConfig.COLS))


func can_start() -> bool:
	if hand.size() > Rules.HAND_LIMIT:
		return false
	for cell in towers:
		var kind: String = towers[cell].kind
		if not Rules.REACH.has(kind):
			continue
		var center := position(cell)
		for point in _route.order:
			if center.distance_to(point) <= Rules.reach(towers[cell]):
				return true
	return false


# Returns legal branch IDs. An empty string represents a move without a fork.
func options(kind: String, cell: int) -> Array:
	if cell < 0 or cell >= TDConfig.COLS * TDConfig.ROWS:
		return []
	var pos := position(cell)
	if _route.is_path(pos.x, pos.y) or _route.is_blocked(pos.x, pos.y):
		return []
	if not towers.has(cell):
		return [""] if Rules.BRANCHES.has(kind) else []
	var target: Dictionary = towers[cell]
	if kind == Rules.UPGRADE or kind == target.kind:
		if target.level >= Rules.MAX_LEVEL:
			return []
		if target.level == Rules.MAX_LEVEL - 1:
			return Rules.BRANCHES[target.kind]
		return [""]
	if target.kind in Rules.COMPATIBLE.get(kind, []):
		if target.mods.size() < Rules.MOD_SLOTS and kind not in target.mods:
			return [""]
	return []


func _has_target(kind: String) -> bool:
	for cell in TDConfig.COLS * TDConfig.ROWS:
		if not options(kind, cell).is_empty():
			return true
	return false


func _apply(kind: String, cell: int, branch: String) -> void:
	if not towers.has(cell):
		towers[cell] = {"kind": kind, "level": 1, "branch": "", "mods": []}
	elif Rules.COMPATIBLE.has(kind):
		towers[cell].mods.append(kind)
	else:
		towers[cell].level += 1
		towers[cell].branch = branch


func play(id: int, cell: int, branch: String) -> bool:
	for card in hand:
		if card.id == id and branch in options(card.kind, cell):
			_apply(card.kind, cell, branch)
			hand.erase(card)
			return true
	return false


func release(id: int) -> bool:
	if hand.size() <= Rules.HAND_LIMIT:
		return false
	for card in hand:
		if card.id == id:
			hand.erase(card)
			return true
	return false


func generate(rng: TDRng, pool: Array = Rules.POOL) -> void:
	if not offers.is_empty():
		return
	var built := {}
	for tower in towers.values():
		built[tower.kind] = true
	var develop := []
	var expand := []
	var valid := []
	for kind in pool:
		if kind not in Rules.POOL or kind in valid or not _has_target(kind):
			continue
		valid.append(kind)
		if Rules.BRANCHES.has(kind) and not built.has(kind):
			expand.append(kind)
		else:
			develop.append(kind)
	if valid.is_empty():
		offers.append(_instance(Rules.FORTIFY))
		return
	# Reserve the second slot before filling a missing role from the common pool.
	for candidates in [develop, expand, valid]:
		if candidates.is_empty():
			continue
		var selected: String = candidates[int(rng.next() * candidates.size())]
		offers.append(_instance(selected))
		valid.erase(selected)
	while offers.size() < 3 and not valid.is_empty():
		offers.append(_instance(valid.pop_at(int(rng.next() * valid.size()))))


func accept(id: int) -> bool:
	for card in offers:
		if card.id == id:
			if card.kind == Rules.FORTIFY:
				fortified = true
			else:
				hand.append(card)
			offers.clear()
			return true
	return false


func absorb_normal_leak() -> bool:
	if not fortified:
		return false
	fortified = false
	return true
