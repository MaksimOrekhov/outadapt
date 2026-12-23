extends RefCounted

const RULESET := "outadapt.v2"
const STATE_VERSION := 8
const LOG_VERSION := 4
const CONTENT_VERSION := 6
const SAVE_ROOT := "user://outadapt/v2/"
const SLOT_VERSION := 1
const CHECK_INTERVAL := 300
const MAP_ID := "map.forest"
const CLASS_ID := "class.engineer"
const BALLISTA := "tower.ballista"

const WAVES := 10
const FULL_WAVES := 30
const HP := 15
const STREAMS := {
	"map": 0x4ab127d8,
	"combat": 0xd69539b1,
	"offers": 0x58ab2374,
	"mutations": 0x17ed9032,
	"relics": 0x82bd70f6, # Reserved legacy stream, never used for evolution.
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
const COMPATIBLE := {
	DOUBLE: [BALLISTA, CANNON, FROST],
	TRACER: [BALLISTA, CANNON, BRAZIER, FROST],
	SPLIT: [BALLISTA, FROST],
	RANGE: [BALLISTA, CANNON, BRAZIER, FROST],
}
const REACH := {BALLISTA: 4.0, CANNON: 3.0, BRAZIER: 2.5, FROST: 3.0}

# Forest act. Timings in ticks at 60 Hz. Each row is [kind, count, hp, gap].
const TYPES := {
	"basic": {"speed": 1.0, "loss": 1, "label": "Жуки"},
	"fast": {"speed": 1.55, "loss": 1, "label": "Бегуны"},
	"heavy": {"speed": 0.78, "loss": 2, "label": "Тяжёлые"},
	"elite": {"speed": 0.88, "loss": 2, "label": "Элита"},
	"guardian": {"speed": 0.65, "loss": 5, "label": "Страж"},
}
const GROUP_PAUSE := 48
const GROUPS := [
	[["basic", 5, 54, 16]],
	[["basic", 7, 72, 16]],
	[["fast", 6, 48, 18], ["fast", 4, 48, 14]],
	[["basic", 6, 76, 15], ["heavy", 2, 170, 45]],
	[["basic", 6, 80, 14], ["elite", 3, 175, 38]],
	[["heavy", 3, 155, 36], ["basic", 6, 78, 16]],
	[["basic", 9, 80, 11], ["basic", 5, 85, 12], ["heavy", 1, 155, 1]],
	[["fast", 8, 65, 18], ["fast", 6, 68, 14], ["heavy", 1, 170, 1]],
	[["heavy", 3, 190, 32], ["fast", 7, 70, 16], ["basic", 5, 90, 12]],
	[["basic", 5, 85, 16], ["heavy", 1, 190, 1], ["guardian", 1, 725, 1], ["fast", 6, 78, 18]],
]
const STEP := 0.083
const DAMAGE := {BALLISTA: 24.0, CANNON: 16.0, FROST: 8.0, BRAZIER: 6.0}
const PERIOD := {BALLISTA: 42, CANNON: 60, FROST: 33, BRAZIER: 66}
const FAST_BOLT := 30
const LONG_GAIN := 1.0
const LONG_COST := 1.25
const AURA_RADIUS := [1.5, 2.5]
const AURA_SPEED := 1.25
const TURBINE_SPEED := 1.6
const CHARGE := 4
const CHAIN := 3
const JUMP := 2.5
const SHOCK := 12.0
const EXTRA_EVERY := 4
const MARK_TIME := 120
const MARK_BONUS := 1.5
const SNIPER_HP := 0.75
const SNIPER_BONUS := 1.75
const PIERCE_WIDTH := 0.45
const PIERCE_EXTRA := 2
const BLAST := [1.1, 1.7]
const SECOND_OFFSET := 1.6
const SECOND_DAMAGE := 0.65
const PAIR_GAP := 48
const IN_PAIR := 8
const COCOON_FACTOR := 0.65
const BOSS_COCOON := 180
const DASH_DELAY := 60
const DASH_TIME := 120
const DASH_SPEED := 1.6
const NEIGHBOR_RADIUS := 2.5
const COVER_FACTOR := 0.3
const SLOW := 0.35
const SLOW_CAP := 0.60
const SLOW_TIME := [42, 75]
const BLIZZARD_RADIUS := 1.6
const BRITTLE_BONUS := 1.5
const FIRE_TIME := [72, 108]
const FIRE_PERIOD := 18
const FIRE_RADIUS := 1.35
const BURN_TIME := 40
const BURN_DAMAGE := 4.0
const FORGE_BONUS := 1.4
const SPREAD_RADIUS := 2.0


static func reach(tower: Dictionary) -> float:
	if tower.kind == GENERATOR:
		return AURA_RADIUS[mini(tower.level, 2) - 1]
	return (REACH[tower.kind] + (LONG_GAIN if RANGE in tower.mods else 0.0)) * (1.0 + tower.get("reach_bonus", 0.0))


static func period(tower: Dictionary, speed: float = 1.0) -> int:
	if tower.kind == GENERATOR:
		return 0
	var ticks: int = PERIOD[tower.kind]
	if tower.kind == BALLISTA and tower.level >= 2:
		ticks = FAST_BOLT
	return ceili(ticks * (LONG_COST if RANGE in tower.mods else 1.0) / (speed * (1.0 + tower.get("rate_bonus", 0.0))))


static func modes(kind: String) -> Array:
	if kind == GENERATOR:
		return []
	var result := ["first", "strong"]
	if kind in [FROST, BRAZIER]:
		result.append("fresh")
	if kind == BALLISTA:
		result.append("marked")
	return result


# Always build fresh groups so later mutations cannot change the base schedule.
static func forecast(wave: int) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var first := 1
	for row in GROUPS[wave - 1]:
		var stats: Dictionary = TYPES[row[0]]
		groups.append({"kind": row[0], "count": row[1], "hp": row[2], "gap": row[3],
			"first": first, "speed": stats.speed, "loss": stats.loss})
		first += (row[1] - 1) * row[3] + GROUP_PAUSE
	return groups
