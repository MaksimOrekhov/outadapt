extends RefCounted

const R = preload("rules.gd")
const Carriers = preload("carriers.gd")


# Original IDs survive reordering. The preview and the battle consume the same rows.
static func build(groups: Array, history: Array) -> Array:
	var queue := []
	var units := {}
	var boss := {}
	for index in groups.size():
		var g: Dictionary = groups[index]
		for i in g.count:
			var id := queue.size() + 1
			var row := {"id": id, "group": index, "kind": g.kind, "loss": g.loss,
				"tick": g.first + i * g.gap, "traits": [], "retinue": false, "boss": ""}
			queue.append(row)
			units[id] = row
			if g.kind == "guardian":
				boss = row
	if history.is_empty():
		return queue
	var plan := Carriers.plan(groups, history)
	var formations := []
	for index in history.size():
		var key: String = history[index].mutation
		var ids: Array = plan[index]
		for id in ids:
			units[id].traits.append(key)
		if key in ["escort", "scatter"]:
			for i in range(0, ids.size(), 2):
				formations.append([units[ids[i]], units[ids[i + 1]]])
	# Move each pair together at the earlier of its two original slots.
	for pair in formations:
		var at := mini(queue.find(pair[0]), queue.find(pair[1]))
		pair[0].tick = queue[at].tick
		queue.erase(pair[0])
		queue.erase(pair[1])
		queue.insert(at, pair[1])
		queue.insert(at, pair[0])
	if not boss.is_empty():
		boss.boss = history[0].mutation
		_retinue(queue, boss)
	var previous := {}
	for row in queue:
		if not previous.is_empty():
			var gap := 1
			if "scatter" in row.traits:
				gap = R.PAIR_GAP if row.id == _leader(row, formations) else R.IN_PAIR
			elif "escort" in row.traits and row.kind == "heavy":
				gap = R.IN_PAIR
			elif row.retinue and boss.boss == "scatter":
				gap = row.wait
			elif "scatter" in previous.traits:
				gap = R.PAIR_GAP
			if gap > 1:
				row.tick = previous.tick + gap
			else:
				row.tick = maxi(row.tick, previous.tick + R.IN_PAIR)
		previous = row
	return queue


static func _leader(row: Dictionary, formations: Array) -> int:
	for pair in formations:
		if row in pair:
			return pair[0].id
	return -1


static func _retinue(queue: Array, boss: Dictionary) -> void:
	if boss.boss not in ["scatter", "escort"]:
		return
	var count := 0
	for row in queue:
		if row.kind != "fast" or not row.traits.is_empty():
			continue
		row.retinue = true
		if boss.boss == "escort":
			queue.erase(row)
			row.tick = boss.tick - R.IN_PAIR
			queue.insert(queue.find(boss), row)
			return
		row.wait = R.PAIR_GAP if count % 2 == 0 else R.IN_PAIR
		count += 1
		if count == 4:
			return
