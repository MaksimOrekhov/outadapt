extends Node2D
## Standalone integration probe. The game menu still launches the classic run.

const Run = preload("sim/v2/run.gd")
const Phase = Run.Phase
const ORIGIN := Vector2(32, 96)
const CELL := 44.0

var run := Run.new(21)
var speed := 1
var info := Label.new()
var action := Button.new()


func _ready() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(32, 16)
	add_child(panel)
	panel.add_child(info)
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.add_child(action)
	action.pressed.connect(_act)
	for rate in [1, 2, 4]:
		var button := Button.new()
		button.text = "×%d" % rate
		button.pressed.connect(func(): speed = rate)
		row.add_child(button)
	_refresh()


func _act() -> void:
	match run.state.phase:
		Phase.PREPARE:
			run.submit(Run.Cmd.START if run.state.placed else Run.Cmd.PLACE)
		Phase.CHOICE:
			run.submit(Run.Cmd.ACCEPT)
		Phase.WON, Phase.LOST:
			run = Run.new(run.state.seed_value)
	_refresh()


func _physics_process(_delta: float) -> void:
	if run.advance(speed) > 0:
		_refresh()


func _refresh() -> void:
	var s := run.state.snapshot()
	info.text = "Outadapt 2.0  ·  Тест цикла  ·  %s  ·  Волна %d  ·  Прочность %d  ·  Такт %d" % [
		s.phase, s.wave, s.hp, s.tick]
	action.disabled = run.state.phase in [Phase.COMBAT, Phase.RESOLVE]
	match run.state.phase:
		Phase.PREPARE:
			action.text = "Запустить волну" if s.placed else "Установить тестовую баллисту"
		Phase.CHOICE:
			action.text = "Принять тестовую награду %d" % s.pending_offer
		Phase.WON, Phase.LOST:
			action.text = "Повторить"
		_:
			action.text = "Волна идёт"
	queue_redraw()


func _draw() -> void:
	var s := run.state
	var road := PackedVector2Array()
	for point in s.route.points:
		road.append(ORIGIN + point * CELL)
	draw_rect(Rect2(ORIGIN, Vector2(16, 10) * CELL), Color("#183c32"))
	draw_polyline(road, Color("#cfad75"), CELL * 0.7)
	if s.placed:
		draw_circle(ORIGIN + Vector2(5.5, 2.5) * CELL, 16, Color("#6bb9ff"))
	if s.phase == Phase.COMBAT:
		var distance := s.route.length * s.wave_tick / Run.Rules.TICKS_PER_WAVE
		draw_circle(ORIGIN + s.route.pos_at(distance) * CELL, 10, Color("#b83730"))
