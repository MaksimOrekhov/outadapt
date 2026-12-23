extends RefCounted

const R = preload("rules.gd")
const THRESHOLDS := {"shell": 50, "scatter": 35, "dash": 30, "cocoon": 60, "escort": 40, "molt": 25}
const REASONS := {
	"shell": "одиночный урон", "scatter": "взрывы и побочный урон",
	"dash": "время под замедлением", "cocoon": "убийства у входа",
	"escort": "урон одной башни", "molt": "горение",
}

var data := {"damage": 0.0, "shell": 0.0, "scatter": 0.0, "molt": 0.0,
	"ticks": 0, "dash": 0, "kills": 0, "cocoon": 0, "cells": {}, "types": {},
	"deaths": [], "sections": [0.0, 0.0, 0.0]}


static func regular(e: Dictionary) -> bool:
	return e.kind in ["basic", "fast", "heavy", "elite"] and not e.get("summoned", false)


func travel(e: Dictionary, controlled: bool) -> void:
	if regular(e):
		data.ticks += 1
		data.dash += int(controlled)


# The combat event already contains effective damage after mitigation and HP clipping.
func hit(e: Dictionary, event: Dictionary, length: float) -> void:
	if not regular(e):
		return
	var damage: float = event.damage
	data.damage += damage
	data.cells[event.cell] = data.cells.get(event.cell, 0.0) + damage
	data.types[event.kind] = data.types.get(event.kind, 0.0) + damage
	var progress: float = event.distance / length
	data.sections[clampi(int(progress * 3), 0, 2)] += damage
	if event.tag == "burn":
		data.molt += damage
	elif event.kind == R.CANNON or event.tag not in ["main", "repeat"]:
		data.scatter += damage
	else:
		data.shell += damage
	if event.kill:
		data.kills += 1
		data.cocoon += int(progress <= 1.0 / 3.0)
		data.deaths.append({"cell": event.cell, "distance": event.distance})


func ranked() -> Array:
	var result := []
	var strongest := -1
	var peak := 0.0
	for cell in data.cells:
		if data.cells[cell] > peak or (data.cells[cell] == peak and cell < strongest):
			peak = data.cells[cell]
			strongest = cell
	for key in THRESHOLDS:
		var total: float = data.damage
		if key == "dash":
			total = data.ticks
		elif key == "cocoon":
			total = data.kills
		var value: float = peak if key == "escort" else data[key]
		var threshold: float = THRESHOLDS[key]
		if total <= 0 or value * 100 < threshold * total:
			continue
		result.append({"key": key, "value": value, "total": total, "threshold": threshold,
			"score": value * 100 / (threshold * total), "cell": strongest if key == "escort" else -1,
			"reason": "%s · %.1f%%" % [REASONS[key], value * 100 / total]})
	result.sort_custom(func(a, b): return a.key < b.key if a.score == b.score else a.score > b.score)
	return result
