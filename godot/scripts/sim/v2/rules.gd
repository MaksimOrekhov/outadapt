extends RefCounted

const RULESET := "outadapt.v2"
const STATE_VERSION := 2
const LOG_VERSION := 2
const CONTENT_VERSION := 2
const SAVE_ROOT := "user://outadapt/v2/"
const MAP_ID := "map.forest"
const CLASS_ID := "class.engineer"
const BALLISTA := "tower.ballista"

# Integration fixture only. Replace with the wave schedule in #25.
const WAVES := 2
const TICKS_PER_WAVE := 120
const HP := 15
const LEAK_VARIANTS := 2
const STREAMS := {
	"map": 0x4ab127d8,
	"combat": 0xd69539b1,
	"offers": 0x58ab2374,
	"mutations": 0x17ed9032,
	"relics": 0x82bd70f6,
	"visual": 0xc9746e13,
}

const HAND_LIMIT := 7
const MOD_SLOTS := 3
const MAX_LEVEL := 3
const CANNON := "tower.cannon"
const GENERATOR := "tower.generator"
const BRAZIER := "tower.brazier"
const FROST := "tower.frost"
const UPGRADE := "upgrade.level"
const DOUBLE := "mod.double"
const TRACER := "mod.tracer"
const SPLIT := "mod.split"
const RANGE := "mod.range"
const FORTIFY := "emergency.fortify"
const STARTING_HAND := [BALLISTA, BALLISTA, CANNON, GENERATOR, UPGRADE, DOUBLE]
const POOL := [BALLISTA, CANNON, GENERATOR, BRAZIER, FROST, UPGRADE, DOUBLE, TRACER, SPLIT, RANGE]
const BRANCHES := {
	BALLISTA: ["sniper", "pierce"],
	CANNON: ["siege", "grapeshot"],
	GENERATOR: ["turbine", "coil"],
	BRAZIER: ["forge", "wildfire"],
	FROST: ["brittle", "blizzard"],
}
# Initial compatibility until #23 implements individual hit effects.
const COMPATIBLE := {
	DOUBLE: [BALLISTA, CANNON, FROST],
	TRACER: [BALLISTA, CANNON, BRAZIER, FROST],
	SPLIT: [BALLISTA, FROST],
	RANGE: [BALLISTA, CANNON, BRAZIER, FROST],
}
const REACH := {BALLISTA: 4.0, CANNON: 3.0, BRAZIER: 2.5, FROST: 3.0}
