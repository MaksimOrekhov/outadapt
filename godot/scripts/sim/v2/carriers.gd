extends RefCounted

# IDs are positions in the original spawn queue, independent of formation timing.
# Reserve formations first, then use free carriers before adding a second trait.
static func plan(groups: Array, choices: Array) -> Array:
	var units := []
	var serial := 0
	for group in groups:
		for i in group.count:
			serial += 1
			if group.kind in ["basic", "fast", "heavy", "elite"]:
				units.append({"id": serial, "kind": group.kind, "traits": []})
	var result := []
	for choice in choices:
		result.append([])
	for kind in ["escort", "scatter"]:
		for index in choices.size():
			var choice: Dictionary = choices[index]
			if choice.mutation != kind:
				continue
			var light := []
			var heavy := []
			for unit in units:
				if unit.traits.is_empty():
					if unit.kind == "heavy":
						heavy.append(unit)
					else:
						light.append(unit)
			var pairs := maxi(1, roundi(units.size() * choice.share / 2.0))
			for i in pairs:
				if light.is_empty() or (heavy.is_empty() if kind == "escort" else light.size() < 2):
					break
				var guard: Dictionary = light.pop_front()
				var partner: Dictionary = heavy.pop_front() if kind == "escort" else light.pop_front()
				for member in [guard, partner]:
					member.traits.append(kind)
					result[index].append(member.id)
	for index in choices.size():
		var choice: Dictionary = choices[index]
		if choice.mutation in ["scatter", "escort"]:
			continue
		var count := maxi(1, roundi(units.size() * choice.share))
		for depth in 2:
			for unit in units:
				if result[index].size() >= count:
					break
				if unit.traits.size() == depth and choice.mutation not in unit.traits:
					unit.traits.append(choice.mutation)
					result[index].append(unit.id)
	return result
