extends RefCounted

const Rules = preload("rules.gd")
const Cards = preload("cards.gd")
const Combat = preload("combat.gd")
const Evolution = preload("evolution.gd")
enum Phase { PREPARE, COMBAT, RESOLVE, CHOICE, WON, LOST, ACT_COMPLETE }

var short_run: bool
var phase := Phase.PREPARE
var wave := 1
var tick := 0
var wave_tick := 0
var hp := Rules.HP
var rewards := 0
var leaks: Array[Dictionary] = []
var damage_by_cell := {}
var kills := 0
var last_leak := {}
var route := TDMap.build(0, Rules.MAP_ID, TDMap.CLASSIC_WAYPOINTS)
var cards := Cards.new(route)
var history: Array[Dictionary] = []
var evolution := Evolution.new()
var streams := {}
var combat: Combat
var seed_value: int


func _init(run_seed: int, short_mode := true) -> void:
	short_run = short_mode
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
		"short_run": short_run, "map": Rules.MAP_ID, "class_id": Rules.CLASS_ID, "rng": rng,
		"phase": Phase.keys()[phase], "tick": tick, "wave": wave,
		"wave_tick": wave_tick, "hp": hp, "cards": cards.snapshot(),
		"combat": combat.snapshot() if combat else {},
		"evolution": evolution.snapshot(),
		"history": history.duplicate(true),
		"rewards": rewards, "leaks": leaks.duplicate(true), "kills": kills,
		"damage_by_cell": damage_by_cell.duplicate(), "last_leak": last_leak.duplicate(true),
	}
