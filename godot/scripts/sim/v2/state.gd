extends RefCounted

const Rules = preload("rules.gd")
enum Phase { PREPARE, COMBAT, RESOLVE, CHOICE, WON, LOST }

var phase := Phase.PREPARE
var wave := 1
var tick := 0
var wave_tick := 0
var hp := Rules.HP
var placed := false
var pending_offer := -1
var rewards := 0
var route := TDMap.build(0, Rules.MAP_ID, TDMap.CLASSIC_WAYPOINTS)
var streams := {}
var seed_value: int


func _init(run_seed: int) -> void:
	seed_value = run_seed & TDRng.M
	for key in Rules.STREAMS:
		streams[key] = TDRng.new(seed_value ^ Rules.STREAMS[key])


func snapshot() -> Dictionary:
	var rng := {}
	for key in streams:
		if key != "visual":
			rng[key] = streams[key].a
	return {
		"rules": Rules.RULESET, "version": Rules.STATE_VERSION,
		"content": Rules.CONTENT_VERSION, "seed": seed_value,
		"map": Rules.MAP_ID, "class_id": Rules.CLASS_ID, "rng": rng,
		"phase": Phase.keys()[phase], "tick": tick, "wave": wave,
		"wave_tick": wave_tick, "hp": hp, "placed": placed,
		"pending_offer": pending_offer, "rewards": rewards,
	}
