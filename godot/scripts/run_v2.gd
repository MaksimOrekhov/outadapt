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
var paused := false
var pause_button := Button.new()
var forecast := Label.new()
var info := Label.new()
var hint := Label.new()
var action := Button.new()
var undo_button := Button.new()
var row := HBoxContainer.new()
var controls := HBoxContainer.new()
const MODES := {"first": "Первый", "strong": "Сильнейший", "fresh": "Без эффекта", "marked": "Метка"}
var flashes := []
var pair_id := ""
var pairs := VBoxContainer.new()
var selected := -1
var target := -1
var preview_cell := -1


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
	controls.add_child(pause_button)
	pause_button.pressed.connect(_pause)
	undo_button.text = "Отменить"
	undo_button.tooltip_text = "Последнее действие подготовки (Ctrl+Z)"
	controls.add_child(undo_button)
	undo_button.pressed.connect(_undo)
	panel.add_child(hint)
	panel.add_child(forecast)
	row.position = ORIGIN + Vector2(0, TDConfig.ROWS * CELL + 12)
	add_child(row)
	pairs.position = Vector2(32, 176)
	add_child(pairs)
	_refresh()


func _act() -> void:
	match run.state.phase:
		Phase.PREPARE:
			run.submit(C.START)
		Phase.CHOICE:
			if not run.submit(C.ACCEPT, selected, -1, pair_id):
				return
			pair_id = ""
		Phase.WON, Phase.LOST:
			run = Run.new(run.state.seed_value)
	_select(-1)


func _select(id: int) -> void:
	preview_cell = -1
	selected = id
	target = -1
	_refresh()


func _play(branch: String) -> void:
	if run.submit(C.PLAY, selected, target, branch):
		_select(-1)


func _undo() -> void:
	if run.submit(C.UNDO):
		_select(-1)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and run.can_undo():
		if event.is_command_or_control_pressed() and not event.shift_pressed and not event.alt_pressed:
			if event.keycode == KEY_Z or event.physical_keycode == KEY_Z:
				get_viewport().set_input_as_handled()
				_undo()
				return
	if event.is_action_pressed("ui_cancel"):
		_select(-1)
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_select(-1)
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos := Vector2i(((event.position - ORIGIN) / CELL).floor())
	if not Rect2i(0, 0, TDConfig.COLS, TDConfig.ROWS).has_point(pos):
		return
	target = pos.y * TDConfig.COLS + pos.x
	if target != preview_cell:
		preview_cell = -1
	if selected < 0:
		var tower: Dictionary = run.state.cards.towers.get(target, {})
		if not tower.is_empty():
			var modes := R.modes(tower.kind)
			if not modes.is_empty():
				var next: String = modes[(modes.find(tower.get("mode", "first")) + 1) % modes.size()]
				if run.submit(C.AIM, -1, target, next):
					undo_button.disabled = not run.can_undo()
					hint.text = LABELS[tower.kind] + " · " + MODES[next]
					queue_redraw()
		return
	var choices := run.options(selected, target)
	if selected >= 0 and run.state.cards.towers.has(target) and not choices.is_empty():
		for card in run.state.cards.hand:
			if card.id == selected and card.kind == R.RANGE:
				var base := run.state.evolution.boosted(run.state.cards.towers[target])
				var upgraded := base.duplicate(true)
				upgraded.mods.append(R.RANGE)
				if preview_cell != target:
					preview_cell = target
					hint.text = "Дальнобой · %d · Радиус %.1f → %.1f, базовый интервал %d → %d тактов. Повторите клик." % [
						target, R.reach(base), R.reach(upgraded), R.period(base), R.period(upgraded)]
					return
	if choices == [""]:
		_play("")
	else:
		_refresh()


func _pause() -> void:
	if run.state.phase == Phase.COMBAT:
		paused = not paused
		_refresh()


func _physics_process(_delta: float) -> void:
	if paused:
		return
	var previous := run.state.phase
	var advanced := false
	for i in speed:
		if run.advance(1) == 0:
			break
		advanced = true
		if run.state.phase in [Phase.COMBAT, Phase.RESOLVE]:
			for hit in run.state.combat.events:
				if hit.tag in ["main", "chain", "repeat", "neighbor"]:
					flashes.append(hit)
	if advanced:
		flashes = flashes.filter(func(hit): return run.state.wave_tick - hit.tick < 9)
		if run.state.phase != Phase.COMBAT:
			flashes.clear()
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


func _preview() -> String:
	var groups := PackedStringArray()
	var last := ""
	var count := 0
	var loss := 0
	for entry in run.forecast():
		var label: String = R.TYPES[entry.kind].label
		for trait_id in entry.traits:
			label += " · " + Run.State.Evolution.TRAITS[trait_id][0]
		if entry.retinue:
			label += " · свита"
		if entry.boss != "":
			label += " · " + Run.State.Evolution.TRAITS[entry.boss][0]
		if label != last:
			if count > 0:
				groups.append("%s ×%d (−%d)" % [last, count, loss])
			last = label
			loss = entry.loss
			count = 0
		count += 1
	if count > 0:
		groups.append("%s ×%d (−%d)" % [last, count, loss])
	return " → ".join(groups)


func _refresh() -> void:
	_status()
	var s := run.state
	for button in pairs.get_children():
		pairs.remove_child(button)
		button.queue_free()
	for button in row.get_children():
		row.remove_child(button)
		button.queue_free()
	pause_button.disabled = s.phase != Phase.COMBAT
	pause_button.text = "Продолжить" if paused else "Пауза"
	forecast.text = ""
	undo_button.disabled = not run.can_undo()
	action.disabled = false
	hint.text = ""
	match s.phase:
		Phase.PREPARE:
			forecast.text = _preview()
			if not s.evolution.history.is_empty():
				forecast.text = s.evolution.history[0].bonus.label + "   |   " + forecast.text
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
			if not s.evolution.offers.is_empty():
				hint.text = "Выберите карту внизу и одну пару до конца забега. Страж унаследует выбранную мутацию."
				action.disabled = action.disabled or pair_id.is_empty()
				for pair in s.evolution.offers:
					_pair_button(pair)
			_cards(s.cards.offers)
		Phase.WON, Phase.LOST:
			action.text = "Повторить"
			hint.text = "Крепость пала."
			if s.phase == Phase.WON:
				hint.text = "Крепость устояла. " + ("Страж прошёл (−5)." if s.combat.guardian_passed else "Страж уничтожен.")
		_:
			action.text = "Волна идёт"
			hint.text = "Нажмите на башню для смены приоритета."
			action.disabled = true
	queue_redraw()


func _pair_button(pair: Dictionary) -> void:
	var evo = Run.State.Evolution
	var button := Button.new()
	button.text = "%s%s риск · %s · %s (%d)\n%s · Страж %s" % [
		"✓ " if pair_id == pair.id else "", evo.RISKS[pair.risk], pair.bonus.label,
		evo.TRAITS[pair.mutation][0], pair.carriers.size(), pair.reason, pair.boss]
	button.tooltip_text = pair.answer
	button.pressed.connect(func():
		pair_id = pair.id
		_refresh())
	pairs.add_child(button)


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
		for zone in s.combat.zones:
			draw_circle(ORIGIN + zone.at * CELL, R.FIRE_RADIUS * CELL, Color("#fb802851"))
		for e in s.combat.enemies:
			var point: Vector2 = ORIGIN + e.at * CELL
			var color := Color.ORANGE if e.burn > s.wave_tick else Color.INDIAN_RED
			var radius: int = {"fast": 8, "heavy": 13, "elite": 14, "guardian": 18}.get(e.kind, 11)
			draw_circle(point, radius, color)
			if e.cover > 0 or e.cocoon:
				draw_arc(point, radius + 4, 0, TAU, 28, Color.GOLD if e.cover else Color.VIOLET, 3)
			if e.dash >= 0 and s.wave_tick < e.dash + R.DASH_TIME:
				draw_circle(point, 6, Color.YELLOW if s.wave_tick < e.dash else Color.WHITE)
			if not e.traits.is_empty() or e.boss != "":
				var key: String = e.boss if e.boss != "" else e.traits[0]
				draw_string(ThemeDB.fallback_font, point + Vector2(-5, 6), Run.State.Evolution.TRAITS[key][0].left(1))
			if radius > 11:
				draw_circle(point, radius, Color.BISQUE, false, 3)
			if s.combat.slow(e) > 0:
				draw_circle(point, 12, Color.SKY_BLUE, false, 2)
			if e.mark > s.wave_tick:
				draw_circle(point, 15, Color.GOLD, false, 2)
			draw_line(point + Vector2(-12, -16), point + Vector2(12, -16), Color.BLACK, 4)
			draw_line(point + Vector2(-12, -16), point + Vector2(24 * e.hp / e.max_hp - 12, -16), Color.GREEN, 3)
		for hit in flashes:
			var start: Vector2 = s.combat.guns[hit.cell].at
			var color := Color.SKY_BLUE if hit.tag == "chain" else Color.GOLD
			draw_line(ORIGIN + start * CELL, ORIGIN + hit.position * CELL, color, 2)
