extends Node2D
## Standalone rules probe. Full game HUD and drag-and-drop belong to #28.

const Run = preload("sim/v2/run.gd")
const R = Run.Rules
const C = Run.Cmd
const Phase = Run.Phase
const ORIGIN := Vector2(32, 132)
const CELL := 41.0
const LABELS := {
	R.BALLISTA: "Баллиста", R.CANNON: "Пушка", R.BRAZIER: "Жаровня",
	R.GENERATOR: "Генератор", R.FROST: "Лёд", R.UPGRADE: "Модернизация",
	R.DOUBLE: "Двойной механизм", R.RANGE: "Дальнобой", R.TRACER: "Трассер",
	R.SPLIT: "Раскол", R.FORTIFY: "Укрепление",
	"sniper": "Снайпер", "pierce": "Сквозной болт", "siege": "Осадная",
	"grapeshot": "Картечь", "turbine": "Турбина", "coil": "Катушка",
	"forge": "Горн", "wildfire": "Пожар", "brittle": "Хрупкость", "blizzard": "Метель",
}

var run := Run.new(21)
var speed := 1
var info := Label.new()
var hint := Label.new()
var action := Button.new()
var row := HBoxContainer.new()
var controls := HBoxContainer.new()
var selected := -1
var target := -1


func _ready() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(32, 12)
	add_child(panel)
	panel.add_child(info)
	panel.add_child(controls)
	controls.add_child(action)
	action.pressed.connect(_act)
	for rate in [1, 2, 4]:
		var button := Button.new()
		button.text = "×%d" % rate
		button.pressed.connect(func(): speed = rate)
		controls.add_child(button)
	panel.add_child(hint)
	row.position = ORIGIN + Vector2(0, TDConfig.ROWS * CELL + 12)
	add_child(row)
	_refresh()


func _act() -> void:
	match run.state.phase:
		Phase.PREPARE:
			run.submit(C.START)
		Phase.CHOICE:
			run.submit(C.ACCEPT, selected)
		Phase.WON, Phase.LOST:
			run = Run.new(run.state.seed_value)
	_select(-1)


func _select(id: int) -> void:
	selected = id
	target = -1
	_refresh()


func _play(branch: String) -> void:
	if run.submit(C.PLAY, selected, target, branch):
		_select(-1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_select(-1)
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_select(-1)
	if event.button_index != MOUSE_BUTTON_LEFT or selected < 0:
		return
	var pos := Vector2i(((event.position - ORIGIN) / CELL).floor())
	if not Rect2i(0, 0, TDConfig.COLS, TDConfig.ROWS).has_point(pos):
		return
	target = pos.y * TDConfig.COLS + pos.x
	var choices := run.options(selected, target)
	if choices == [""]:
		_play("")
	else:
		_refresh()


func _physics_process(_delta: float) -> void:
	var previous := run.state.phase
	if run.advance(speed) > 0:
		if previous != run.state.phase:
			_refresh()
		else:
			_status()
			queue_redraw()


func _status() -> void:
	var s := run.state
	info.text = "Outadapt 2.0  ·  %s  ·  Волна %d  ·  Прочность %d  ·  Такт %d  ·  Рука %d/%d" % [
		Phase.keys()[s.phase], s.wave, s.hp, s.tick, s.cards.hand.size(), R.HAND_LIMIT]


func _button(title: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	row.add_child(button)


func _refresh() -> void:
	_status()
	var s := run.state
	for button in row.get_children():
		row.remove_child(button)
		button.queue_free()
	action.disabled = false
	hint.text = ""
	match s.phase:
		Phase.PREPARE:
			action.text = "Запустить волну"
			action.disabled = not s.cards.can_start()
			hint.text = "Выберите карту и подсвеченную клетку. Для старта нужна атакующая башня у дороги."
			if s.cards.fortified:
				hint.text = "Укрепление поглотит первый обычный прорыв."
			if s.cards.hand.size() > R.HAND_LIMIT:
				hint.text = "Разыграйте лишнюю карту или выберите её и нажмите «Отпустить»."
			if target >= 0:
				var branches := run.options(selected, target)
				if branches.is_empty():
					hint.text = "Здесь карту применить нельзя. Выберите другую клетку."
				else:
					hint.text = "Специализация III уровня. Esc отменяет выбор."
					for branch in branches:
						_button(LABELS[branch], _play.bind(branch))
					_button("Отмена", _select.bind(-1))
			if row.get_child_count() == 0:
				_cards(s.cards.hand)
				if selected != -1 and s.cards.hand.size() > R.HAND_LIMIT:
					_button("Отпустить", _release)
		Phase.CHOICE:
			hint.text = "Выберите награду и подтвердите выбор."
			action.text = "Подтвердить"
			action.disabled = selected == -1
			_cards(s.cards.offers)
		Phase.WON, Phase.LOST:
			action.text = "Повторить"
		_:
			action.text = "Волна идёт"
			action.disabled = true
	queue_redraw()


func _release() -> void:
	if run.submit(C.RELEASE, selected):
		_select(-1)


func _cards(cards: Array) -> void:
	for card in cards:
		var prefix := "✓ " if selected == card.id else ""
		_button(prefix + LABELS[card.kind], _select.bind(card.id))


func _draw() -> void:
	var s := run.state
	var road := PackedVector2Array()
	for point in s.route.points:
		road.append(ORIGIN + point * CELL)
	draw_rect(Rect2(ORIGIN, Vector2(TDConfig.COLS, TDConfig.ROWS) * CELL), Color("#183c32"))
	draw_polyline(road, Color("#cfad75"), CELL * 0.7)
	for cell in TDConfig.COLS * TDConfig.ROWS:
		var corner := ORIGIN + Vector2(Run.State.Cards.position(cell)) * CELL
		if selected >= 0 and not run.options(selected, cell).is_empty():
			draw_rect(Rect2(corner, Vector2.ONE * CELL).grow(-2), Color("#84e9aa"), false, 2)
		if s.cards.towers.has(cell):
			var t: Dictionary = s.cards.towers[cell]
			draw_circle(corner + Vector2.ONE * CELL / 2, 16, Color("#325fb4"))
			var title := "%s%d" % [LABELS[t.kind].left(1), t.level]
			draw_string(ThemeDB.fallback_font, corner + Vector2(8, 24), title)
			for i in t.mods.size():
				draw_circle(corner + Vector2(12 + i * 8, 34), 3, Color.GOLD)
	if s.phase == Phase.COMBAT:
		var distance := s.route.length * s.wave_tick / R.TICKS_PER_WAVE
		draw_circle(ORIGIN + s.route.pos_at(distance) * CELL, 10, Color("#b83730"))
