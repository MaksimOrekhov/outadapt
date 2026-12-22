extends RefCounted

const RULESET := "outadapt.v2"
const STATE_VERSION := 1
const LOG_VERSION := 1
const CONTENT_VERSION := 1
const SAVE_ROOT := "user://outadapt/v2/"
const MAP_ID := "map.forest"
const CLASS_ID := "class.engineer"
const BALLISTA := "tower.ballista"

# Integration fixture only. Replace with the wave schedule in #25.
const WAVES := 2
const TICKS_PER_WAVE := 120
const HP := 15
const LEAK_VARIANTS := 2
const OFFER_VARIANTS := 1000
const STREAMS := {
	"map": 0x4ab127d8,
	"combat": 0xd69539b1,
	"offers": 0x58ab2374,
	"mutations": 0x17ed9032,
	"relics": 0x82bd70f6,
	"visual": 0xc9746e13,
}
