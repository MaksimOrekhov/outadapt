extends Node2D
## Card campaign screen. All actions go through the same command journal as replay.

const Run = preload("sim/v2/run.gd")
const R = Run.Rules
const C = Run.Cmd
const Phase = Run.Phase
const Board = preload("v2/board.gd")
const E = Run.State.Evolution
const LABELS := {
	R.BALLISTA: "Баллиста", R.CANNON: "Пушка", R.BRAZIER: "Жаровня",
	R.GENERATOR: "Генератор", R.FROST: "Лёд", R.UPGRADE: "Модернизация",
	R.DOUBLE: "Двойной механизм", R.RANGE: "Дальнобой", R.TRACER: "Трассер",
	R.SPLIT: "Раскол", R.FORTIFY: "Укрепление",
	"sniper": "Снайпер", "pierce": "Сквозной болт", "siege": "Осадная",
	"grapeshot": "Картечь", "turbine": "Турбина", "coil": "Катушка",
	"forge": "Горн", "wildfire": "Пожар", "brittle": "Хрупкость", "blizzard": "Метель",
}

const Slot = preload("sim/v2/slot.gd")
var slot: Slot
var saved_key := []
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
var controls := Control.new()
const MODES := {"first": "Первый", "strong": "Сильнейший", "fresh": "Без эффекта", "marked": "Метка"}
var flashes := []
var pair_id := ""
var pairs := HBoxContainer.new()
var guide := preload("v2/guidance.gd").new()
var tips := Button.new()
var review := Button.new()
var selected := -1
var target := -1
var preview_cell := -1


const INK := Color("#191e22")
const FACE := Color("#282e31")
const GOLD := Color("#f2cc86")
const IVORY := Color("#f3e5cc")
const MUTED := Color("#c7bba6")
const EDGE := Color("#927455")
const ALERT := Color("#ff9983")
const DESCRIPTIONS := {
	R.BALLISTA:"Одиночный выстрел. Поставьте у дороги или усильте Баллисту.",
	R.CANNON:"Взрыв поражает группу. Поставьте у изгиба дороги.",
	R.GENERATOR:"Ускоряет соседние башни. Сам по себе не атакует.",
	R.BRAZIER:"Поджигает врагов в зоне огня.",
	R.FROST:"Замедляет цели в зоне обстрела.",
	R.UPGRADE:"Повышает уровень башни. На III уровне выберите одну из двух специализаций.",
	R.DOUBLE:"Каждая четвёртая атака повторяется с половиной урона.",
	R.RANGE:"Радиус +1 клетка. Интервал между выстрелами увеличится на 25%.",
	R.SPLIT:"Прямой удар снимает две пластины.",
	R.TRACER:"Основная атака ставит метку для Баллисты.",
	R.FORTIFY:"Автоматически поглотит первый обычный прорыв следующей волны."
}
var board := Board.new()
var ORIGIN := Board.ORIGIN
var CELL := Board.CELL
var cursor := -1
var angles := {}
var scroll := ScrollContainer.new()
var title := Label.new()
var detail := Label.new()
var caption := Label.new()
var hand_title := Label.new()
var life := Label.new()
var aim := Button.new()
var drop := Button.new()
var history := Button.new()
var fold := Button.new()
var ornament := Control.new()
var reading := false
var folded := false
var pressed_id := -1
var start_pos := Vector2.ZERO
var dragging := false
var heading := SystemFont.new()
var key_cursor := false
var previous_card := Button.new()
var next_card := Button.new()


func box(bg: Color, edge: Color, corner := 6, width := 1) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(width)
	b.set_corner_radius_all(corner)
	return b


func put(c: Control, rect: Rect2, parent: Node = self) -> void:
	parent.add_child(c)
	c.position = rect.position
	c.size = rect.size


func label(c: Label, rect: Rect2, font_size: int, color: Color, serif := false) -> void:
	put(c, rect)
	c.add_theme_font_size_override("font_size",font_size)
	c.add_theme_color_override("font_color",color)
	if serif:
		c.add_theme_font_override("font",heading)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func style(b: Button, active := false, small := false) -> void:
	b.add_theme_stylebox_override("normal",box(GOLD if active else FACE,GOLD if active else EDGE))
	b.add_theme_stylebox_override("hover",box(GOLD.lightened(0.1) if active else Color("424441"),GOLD,6,2))
	b.add_theme_stylebox_override("pressed",box(Color("d4ae6c"),GOLD))
	b.add_theme_stylebox_override("disabled",box(Color("22282a"),Color("454943")))
	b.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,Board.GREEN,6,2))
	for key in ["font_color","font_hover_color","font_focus_color"]:
		b.add_theme_color_override(key,INK if active else IVORY)
	b.add_theme_color_override("font_pressed_color",INK)
	b.add_theme_color_override("font_disabled_color",Color("979589"))
	b.add_theme_font_size_override("font_size",16 if small else 19)


func _ready() -> void:
	heading.font_names = PackedStringArray(["Literata","Georgia","DejaVu Serif","Times New Roman"])
	heading.font_weight = 650
	board.hud = self
	add_child(board)
	guide.hud = self
	add_child(guide)
	for rect in [Rect2(0,0,1600,79),Rect2(1210,94,370,571),Rect2(0,683,1600,217)]:
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel",box(INK,EDGE))
		put(panel,rect)
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	put(ornament,Rect2(0,0,1600,900))
	ornament.draw.connect(_trim)
	label(life,Rect2(32,14,168,48),24,IVORY,true)
	label(info,Rect2(213,14,373,48),21,IVORY,true)
	put(controls,Rect2(0,0,1600,900))
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	put(action,Rect2(1233,778,323,70),controls)
	action.pressed.connect(_act)
	for i in 3:
		var button := Button.new()
		var rate := 1 << i
		button.text = "×%d" % rate
		button.pressed.connect(_speed.bind(rate))
		put(button,Rect2(774+i*78,17,70,44),controls)
	put(pause_button,Rect2(590,17,175,44),controls)
	pause_button.pressed.connect(_pause)
	undo_button.text = "Отменить   Ctrl+Z"
	put(undo_button,Rect2(1233,711,323,48),controls)
	undo_button.pressed.connect(_undo)
	put(tips,Rect2(1011,17,95,44))
	tips.pressed.connect(_tips)
	put(review,Rect2(1233,711,323,48))
	style(review)
	review.pressed.connect(_report)
	put(history,Rect2(1115,16,348,46))
	history.pressed.connect(_history)
	var menu := Button.new()
	menu.text = "Меню"
	menu.tooltip_text = "Забег сохраняется автоматически. F5 — сохранить сейчас."
	style(menu,false,true)
	put(menu,Rect2(1480,16,100,46))
	menu.pressed.connect(_menu)
	label(caption,Rect2(1234,112,320,30),16,GOLD)
	label(title,Rect2(1234,150,322,62),24,IVORY,true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(detail,Rect2(1234,226,320,344),18,MUTED)
	detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(forecast,Rect2(1234,222,320,361),18,IVORY)
	forecast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	forecast.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	put(aim,Rect2(1234,596,320,46))
	aim.pressed.connect(_priority)
	style(aim)
	put(drop,Rect2(1234,596,320,46))
	drop.text = "Отпустить карту"
	drop.pressed.connect(_release)
	style(drop)
	put(fold,Rect2(1234,596,320,46))
	fold.pressed.connect(_fold)
	style(fold)
	label(hand_title,Rect2(32,695,253,34),20,GOLD,true)
	label(hint,Rect2(283,694,915,35),17,MUTED)
	put(scroll,Rect2(168,740,888,151))
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.add_child(row)
	for b in [previous_card,next_card]:
		var left: bool = b == previous_card
		b.text = "◀" if left else "▶"
		style(b)
		put(b,Rect2(55 if left else 1105,781,58,50))
		b.pressed.connect(_scroll_by.bind(-128 if left else 128))
	row.add_theme_constant_override("separation",8)
	put(pairs,Rect2(51,224,1100,0))
	pairs.add_theme_constant_override("separation",16)
	get_viewport().size_changed.connect(_layout)
	_layout()
	# Embedded previews and test scenes must never open the player's files.
	if get_tree().current_scene == self:
		_open_slot(Slot.new())
	_refresh()


func _scroll_by(delta: int) -> void:
	scroll.scroll_horizontal += delta


func _trim() -> void:
	var c := ornament
	c.draw_line(Vector2(190,21),Vector2(190,58),EDGE,1)
	c.draw_line(Vector2(1234,211),Vector2(1555,211),EDGE,1)
	c.draw_line(Vector2(32,732),Vector2(1195,732),Color("584c3d"),1)
	for x in [1234,1555]:
		c.draw_set_transform(Vector2(x,211),PI/4)
		c.draw_rect(Rect2(-3,-3,6,6),GOLD)
	c.draw_set_transform(Vector2.ZERO)
	if forecast.visible and run.state.phase in [Phase.PREPARE,Phase.COMBAT]:
		if not run.state.evolution.history.is_empty():
			var mutation: String = run.state.evolution.history.back().mutation
			guide.badge(c,Vector2(1251,528),mutation,16)
			guide.line(c,1275,535,278,E.TRAITS[mutation][0]+"   /   "+str(run.forecast().filter(func(e): return mutation in e.traits or e.boss==mutation).size()),17,GOLD)
		var groups := R.forecast(run.state.wave)
		var x := 1246.0
		for group in groups:
			board.sprite(c,"custom_enemies/ground/"+Board.BUGS[group.kind],Vector2(x+28,588),Vector2(66,66),Color.WHITE,0,64)
			c.draw_string(heading,Vector2(x,643),"×%d" % group.count,HORIZONTAL_ALIGNMENT_CENTER,56,17,GOLD)
			x += 78
	if not scroll.visible or previous_card.visible or row.get_child_count()==0:
		return
	for x in [84,1134]:
		for i in 3:
			c.draw_set_transform(Vector2(x+(i-1)*15,805),PI/4)
			c.draw_rect(Rect2(-3,-3,6,6),EDGE if i!=1 else GOLD)
	c.draw_set_transform(Vector2.ZERO)


func _layout() -> void:
	var viewport := get_viewport_rect().size
	scale = Vector2.ONE * minf(viewport.x/1600,viewport.y/900)
	position = (viewport - Vector2(1600,900)*scale)*0.5
	ORIGIN = position + Board.ORIGIN * scale
	CELL = Board.CELL * scale


func _draft() -> Dictionary:
	if run.state.phase != Phase.CHOICE:
		return {}
	return {"card": selected, "pair": pair_id, "folded": folded}


func _save_key() -> Array:
	return [run.get_instance_id(),run.state.tick,run.command_count(),_draft(),guide.tips]


func _notice(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Карточный забег"
	dialog.dialog_text = message
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func _open_slot(store: Slot) -> void:
	slot = store
	var restored := slot.restore()
	if not restored.is_empty():
		run = restored.run
		guide.tips = restored.tips
		selected = restored.draft.get("card",-1)
		pair_id = restored.draft.get("pair","")
		folded = restored.draft.get("folded",false)
		paused = run.state.phase==Phase.COMBAT
		saved_key = _save_key()
	else:
		run.trace_enabled = true
	if not slot.message.is_empty():
		_notice(slot.message + ("\nЭтот забег будет без сохранения." if slot.locked else ""))


func _persist() -> bool:
	if not slot or slot.locked:
		return false
	var key := _save_key()
	if key == saved_key:
		return true
	if not slot.save(run,_draft(),guide.tips):
		return false
	saved_key = key
	return true


func _autosave() -> void:
	if slot and not slot.locked and not _persist():
		paused = run.state.phase==Phase.COMBAT
		_notice(slot.message+"\nПовторите сохранение клавишей F5.")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_PAUSED]:
		_persist()


func _menu() -> void:
	if not paused and run.state.phase == Phase.COMBAT:
		_pause()
	var confirm := ConfirmationDialog.new()
	confirm.title = "Вернуться в меню?"
	if _persist():
		confirm.dialog_text = "Забег сохранён. При следующем входе вы продолжите с этого места."
	else:
		confirm.dialog_text = "Забег не сохранён. Выйти без сохранения?"
	add_child(confirm)
	confirm.confirmed.connect(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()


func _speed(rate: int) -> void:
	speed = rate
	for i in 3:
		style(controls.get_child(i+1),speed == 1 << i)


func _history() -> void:
	reading = not reading
	_inspect()


func _tips() -> void:
	guide.tips = not guide.tips
	_refresh()


func _report() -> void:
	if not review.visible:
		return
	guide.offset = 0
	guide.report = not guide.report
	_refresh()


func _fold() -> void:
	if guide.report:
		guide.offset = (guide.offset+1)%maxi(1,run.state.leaks.size())
		_refresh()
		return
	folded = not folded
	_refresh()


func _act() -> void:
	if guide.report:
		return
	match run.state.phase:
		Phase.PREPARE:
			if preview_cell >= 0 or run.options(selected,target).size() > 1:
				return
			if not run.submit(C.START):
				return
		Phase.CHOICE:
			if folded or not run.submit(C.ACCEPT, selected, -1, pair_id):
				return
			pair_id = ""
		Phase.WON, Phase.LOST:
			run = Run.new(run.state.seed_value)
			run.trace_enabled = slot != null
			angles.clear()
	_select(-1)


func _select(id: int) -> void:
	preview_cell = -1
	selected = id
	key_cursor = false
	target = -1
	reading = false
	cursor = -1
	_refresh()
	if id >= 0:
		for i in row.get_child_count():
			if row.get_child(i).get_meta("id",-1)==id:
				_reveal(id,i)


func _reveal(id: int, index: int) -> void:
	# Hand layout is recalculated by the containers at the end of this frame.
	await get_tree().process_frame
	if selected == id and is_inside_tree():
		scroll.scroll_horizontal = maxi(0,(index-6)*128)


func _play(branch: String) -> void:
	if run.submit(C.PLAY, selected, target, branch):
		_select(-1)


func _undo() -> void:
	if run.submit(C.UNDO):
		_select(-1)


func _cell(at: Vector2) -> int:
	var pos := Vector2i(((at - ORIGIN)/CELL).floor())
	return pos.y*16+pos.x if Rect2i(0,0,16,10).has_point(pos) else -1


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if pressed_id >= 0 and event.position.distance_to(start_pos) > 8:
			if not dragging:
				dragging = true
				selected = pressed_id
				reading = false
				preview_cell = -1
				target = -1
		if selected >= 0 and run.state.phase == Phase.PREPARE:
			var id := _cell(event.position)
			if id != cursor:
				cursor = id
				key_cursor = false
				_inspect()
	elif event is InputEventMouseButton:
		if event.pressed and scroll.get_global_rect().has_point(event.position) and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			scroll.scroll_horizontal += 128 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -128
			get_viewport().set_input_as_handled()
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			pressed_id = -1
			if dragging:
				dragging = false
				get_viewport().set_input_as_handled()
				var id := _cell(event.position)
				if id >= 0:
					_click(id)
				else:
					_select(-1)
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel()
	elif event is InputEventKey and event.pressed:
		if _key(event):
			get_viewport().set_input_as_handled()


func _cancel() -> void:
	if guide.report:
		_report()
		return
	dragging = false
	pressed_id = -1
	if run.state.phase == Phase.CHOICE:
		_fold()
	else:
		_select(-1)


func _key(event: InputEventKey) -> bool:
	var key := event.keycode
	if key==KEY_F5 and slot:
		if not event.echo:
			if run.state.phase==Phase.COMBAT:
				paused = true
				_status()
				pause_button.text = "Продолжить"
			_notice("Забег сохранён." if _persist() else slot.message)
		return true
	if key in [KEY_ENTER,KEY_KP_ENTER] and run.state.phase==Phase.CHOICE:
		return true
	if key==KEY_R or (guide.report and key==KEY_ESCAPE):
		if not event.echo:
			_report()
		return true
	if guide.report:
		if key==KEY_RIGHT and not event.echo:
			_fold()
		return true
	if event.is_command_or_control_pressed() and (key == KEY_Z or event.physical_keycode == KEY_Z):
		if not event.echo:
			_undo()
		return true
	if key in [KEY_LEFT,KEY_UP,KEY_RIGHT,KEY_DOWN]:
		if cursor < 0:
			cursor = 88
		else:
			var step: int = {KEY_LEFT:-1,KEY_UP:-16,KEY_RIGHT:1,KEY_DOWN:16}[key]
			if not (step == -1 and cursor%16==0 or step == 1 and cursor%16==15):
				if cursor + step >= 0 and cursor + step < 160:
					cursor += step
		key_cursor = true
		_inspect()
		return true
	if event.echo:
		return false
	if key >= KEY_1 and key <= KEY_8 and key-KEY_1 < row.get_child_count():
		var b: Button = row.get_child(key-KEY_1)
		if not b.disabled and not folded:
			b.pressed.emit()

		return true
	match key:
		KEY_ESCAPE: _cancel()
		KEY_SPACE:
			if run.state.phase == Phase.COMBAT:
				_pause()
			else:
				_act()
		KEY_ENTER, KEY_KP_ENTER:
			if not key_cursor or cursor < 0:
				return false
			_click(cursor)
		KEY_P: _priority()
		KEY_DELETE:
			if drop.visible:
				_release()
		KEY_H: _history()
		KEY_T: _tips()
		KEY_F1, KEY_F2, KEY_F3:
			var idx := key-KEY_F1
			if idx < pairs.get_child_count() and not folded:
				pairs.get_child(idx).pressed.emit()
			else:
				_speed(1 << idx)
		_: return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		_key(event)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(_cell(event.position))


func _priority() -> void:
	var tower: Dictionary = run.state.cards.towers.get(target,{})
	if tower.is_empty():
		return
	var modes := R.modes(tower.kind)
	if not modes.is_empty():
		var next: String = modes[(modes.find(tower.get("mode","first"))+1)%modes.size()]
		if run.submit(C.AIM,-1,target,next):
			_refresh()


func _click(id: int) -> void:
	if guide.report or id < 0 or run.state.phase in [Phase.RESOLVE,Phase.WON,Phase.LOST]:
		return
	if run.state.phase == Phase.CHOICE and not folded:
		return
	reading = false
	cursor = id
	var same := target == id
	target = id
	if id != preview_cell:
		preview_cell = -1
	if selected < 0 or run.state.phase != Phase.PREPARE:
		if same and run.state.phase != Phase.CHOICE:
			_priority()
		_inspect()
		return
	var choices := run.options(selected,id)
	if choices == [""]:
		if card_kind() == R.RANGE and preview_cell != id:
			preview_cell = id
			action.disabled = true
			hint.text = "Проверьте радиус и темп. Повторите клик для установки."
			_inspect()
			return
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
					angles[hit.cell] = (Board.ORIGIN + hit.position * Board.CELL - board.center(hit.cell)).angle() + PI/2
	if advanced:
		flashes = flashes.filter(func(hit): return run.state.wave_tick - hit.tick < 9)
		if run.state.phase != Phase.COMBAT:
			flashes.clear()
		if previous != run.state.phase:
			_refresh()
		else:
			if slot and run.state.wave_tick % R.CHECK_INTERVAL < speed:
				_autosave()
			_status()
			board.queue_redraw()


func _status() -> void:
	guide.queue_redraw()
	var s := run.state
	life.text = "♥  %d / 15" % s.hp
	info.text = "Волна %d / 10   ·   %s" % [s.wave, "Пауза" if paused else ["Подготовка","Бой","Итоги","Награда","Победа","Поражение"][s.phase]]


func card_kind() -> String:
	for c in run.state.cards.hand + run.state.cards.offers:
		if c.id == selected:
			return c.kind
	return ""


func _preview_tower(cell: int) -> Dictionary:
	var s := run.state
	var tower: Dictionary = s.cards.towers.get(cell,{}).duplicate(true)
	if not run.options(selected,cell).is_empty():
		var kind := card_kind()
		if tower.is_empty():
			tower = {"kind":kind,"level":1,"mods":[],"branch":""}
		elif kind in R.COMPATIBLE:
			tower.mods.append(kind)
		else:
			tower.level += 1
	return s.evolution.boosted(tower) if not tower.is_empty() else {}


func radius(cell: int) -> float:
	var t := _preview_tower(cell)
	return R.reach(t) if not t.is_empty() else 0.0


func _stats(t: Dictionary, cell: int) -> String:
	if t.kind == R.GENERATOR:
		return "Радиус ауры   %.1f" % R.reach(t)
	var rate := 1.0
	var s := run.state
	if s.phase == Phase.COMBAT and cell in s.combat.guns:
		rate = s.combat.guns[cell].speed
	elif cell >= 0:
		var copy := Run.State.Cards.new(s.route)
		copy.towers = s.cards.towers.duplicate(true)
		copy.towers[cell] = t
		rate = Run.State.Combat.new(copy,s.route,s.wave,s.evolution).guns[cell].speed
	var damage: float = R.DAMAGE[t.kind]
	for pair in s.evolution.history:
		if pair.bonus.id == "direct" and t.kind in [R.FROST,R.BALLISTA]:
			damage *= 1.0 + pair.bonus.amount
	return "Урон  %.1f    Радиус  %.1f\nВыстрел каждые %.2f с" % [damage,R.reach(t),R.period(t,rate)/60.0]


func _inspect() -> void:
	ornament.queue_redraw()
	board.queue_redraw()
	var s := run.state
	detail.add_theme_font_size_override("font_size",16 if s.cards.hand.size()>7 or s.evolution.history.size()>0 else 18)
	forecast.hide()
	detail.show()
	drop.visible = not reading and s.phase==Phase.PREPARE and selected>=0 and s.cards.hand.size()>R.HAND_LIMIT
	aim.hide()
	fold.visible = s.phase==Phase.CHOICE
	fold.text = "К награде" if folded else "Осмотреть поле"
	var id := cursor if cursor>=0 else target
	var kind := card_kind()
	if guide.report:
		var leak := guide.latest()
		fold.visible = s.leaks.size()>1
		fold.text = "Другой прорыв   →"
		hand_title.text = "Разбор"
		caption.text = "РАЗБОР   /   ВОЛНА %d" % leak.wave
		title.text = R.TYPES[leak.kind].label
		detail.text = "Укрепление поглотило удар." if leak.absorbed else "Крепость потеряла %d здоровья." % leak.loss
		if leak.last.is_empty():
			detail.text += "\n\nДо ворот без прямых попаданий."
		else:
			detail.text += "\n\nПоследнее попадание\n%s\n\nКрасным показан путь после последнего попадания. Горение не учитывается." % guide.source(leak.last.cell)
		detail.text += "\n\nEsc   /   Вернуться"
	elif s.phase in [Phase.WON,Phase.LOST] and not reading:
		caption.text = "ИТОГИ   /   ДРЕВНИЙ ЛЕС"
		title.text = "Победа" if s.phase==Phase.WON else "Поражение"
		detail.text = "Установлено башен   %d\nПолучено наград   %d" % [s.cards.towers.size(),s.rewards]
		if not s.evolution.history.is_empty():
			var pair: Dictionary = s.evolution.history.back()
			detail.text += "\n\n"+E.TRAITS[pair.mutation][0]+"\n"+pair.answer
	elif reading:
		caption.text = "ИСТОРИЯ   /   ДО КОНЦА ЗАБЕГА"
		title.text = "Эволюция роя"
		detail.text = "Первый выбор после пятой волны." if s.evolution.history.is_empty() else ""
		for pair in s.evolution.history:
			detail.text += "Волна %d\n%s\n%s · %s\nСтраж %s\n\n" % [pair.wave,pair.bonus.label,E.TRAITS[pair.mutation][0],pair.reason,pair.boss]
	elif kind != "" and not folded:
		caption.text = "КАРТА   /   " + ("БАШНЯ" if kind in R.BRANCHES else "УЛУЧШЕНИЕ")
		title.text = LABELS[kind]
		detail.text = DESCRIPTIONS[kind]
		if id>=0 and s.phase==Phase.PREPARE:
			if run.options(selected,id).is_empty():
				detail.text += "\n\n×  Неподходящая клетка"
			else:
				var t := _preview_tower(id)
				if s.cards.towers.has(id):
					detail.text += "\n\nСейчас\n" + _stats(s.evolution.boosted(s.cards.towers[id]),id)
				detail.text += "\n\nПосле применения\n" + _stats(t,id)
		elif kind in R.BRANCHES:
			detail.text += "\n\n" + _stats(s.evolution.boosted({"kind":kind,"level":1,"branch":"","mods":[]}),-1)
		if s.phase==Phase.CHOICE and not s.evolution.offers.is_empty():
			detail.text += "\n\nВолна 6"
			for group in R.forecast(s.wave+1):
				detail.text += "\n%s   ×%d" % [R.TYPES[group.kind].label,group.count]
	elif id in s.cards.towers:
		var t := s.evolution.boosted(s.cards.towers[id])
		caption.text = "БАШНЯ   /   УРОВЕНЬ %d" % t.level
		title.text = LABELS.get(t.branch,LABELS[t.kind])
		var mods := PackedStringArray()
		for mod in t.mods:
			mods.append(LABELS[mod])
		detail.text = _stats(t,id) + "\n\n" + DESCRIPTIONS[t.kind] + "\n\nМодификаторы  %d / 3\n" % t.mods.size() + " · ".join(mods)
		if not s.evolution.history.is_empty():
			detail.text += "\n\n" + s.evolution.history[0].bonus.label
		aim.visible = id==target and not R.modes(t.kind).is_empty() and s.phase in [Phase.PREPARE,Phase.COMBAT]
		aim.text = "Цель   ·   " + MODES[t.get("mode","first")] + "    ↻"
	else:
		caption.text = "АКТ I    /    ПЕРИМЕТР"
		title.text = "Древний лес"
		detail.hide()
		forecast.show()


func _button(text: String, callback: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(225,85)
	style(b)
	b.pressed.connect(callback)
	row.add_child(b)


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
	return "\n".join(groups)


func _refresh() -> void:
	_autosave()
	_status()
	var s := run.state
	for list in [pairs,row]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	_speed(speed)
	style(action,true)
	style(undo_button)
	style(pause_button,paused)
	pause_button.disabled = s.phase != Phase.COMBAT
	pause_button.text = "Продолжить" if paused else "Ⅱ    Пауза"
	undo_button.disabled = not run.can_undo()
	var over: bool = s.cards.hand.size() > R.HAND_LIMIT
	hand_title.text = "Рука   %d / 7" % s.cards.hand.size()
	hand_title.add_theme_color_override("font_color",ALERT if over else GOLD)
	action.disabled = false
	hint.text = ""
	history.text = "Эволюция   ·   %d" % s.evolution.history.size()
	style(history)
	forecast.text = "Состав волны   ·   вход слева\n\n" + _preview()
	if s.phase==Phase.CHOICE:
		forecast.text = "Следующая волна   ·   %d\n" % (s.wave+1)
		for group in R.forecast(s.wave+1):
			forecast.text += "\n%s   ×%d" % [R.TYPES[group.kind].label,group.count]
	forecast.add_theme_font_size_override("font_size",16 if forecast.text.count("\n")>6 else 18)
	if not s.evolution.history.is_empty():
		var last: Dictionary = s.evolution.history.back()
		history.text = E.TRAITS[last.mutation][0]+"   ·   История"
		forecast.text += "\n\n" + last.bonus.label
	if s.cards.fortified:
		forecast.text += "\n\nУкрепление активно"
	match s.phase:
		Phase.PREPARE:
			action.text = "Запустить волну   ▶"
			action.disabled = not s.cards.can_start()
			hint.text = "Выберите карту и клетку   ·   1–8 карты     Стрелки и Enter     Esc отмена"
			if over:
				hint.text = "Рука переполнена. Разыграйте карту или выберите её и нажмите «Отпустить»."
			if selected >= 0 and target >= 0:
				var branches := run.options(selected,target)
				if branches.size() > 1:
					action.disabled = true
					hint.text = "Выберите специализацию III уровня"
					for branch in branches:
						_button(LABELS[branch],_play.bind(branch))
					_button("Отмена",_select.bind(-1))
			if row.get_child_count()==0:
				_cards(s.cards.hand)
		Phase.CHOICE:
			hand_title.text = "Награда"
			action.text = "Выбор приостановлен" if folded else "Подтвердить"
			action.disabled = selected < 0 or folded
			hint.text = "Выберите одну карту. Подтвердите выбор пробелом или кнопкой справа."
			if not s.evolution.offers.is_empty():
				hint.text = "Выберите карту и одну пару до конца забега   ·   F1–F3 выбор риска"
				action.disabled = action.disabled or pair_id.is_empty()
				for pair in s.evolution.offers:
					_pair_button(pair)
			_cards(s.cards.offers)
		Phase.WON, Phase.LOST:
			hand_title.text = "Итоги"
			action.text = "Повторить"

		_:
			action.text = "Волна идёт"
			hint.text = "Выберите башню для осмотра   ·   P смена цели     Пробел пауза     F1–F3 скорость"
			action.disabled = true
			_cards(s.cards.hand)
	style(tips,guide.tips,true)
	tips.text = "Советы"
	tips.tooltip_text = "T   /   Включить или отключить подсказки"
	review.visible = s.phase in [Phase.CHOICE,Phase.WON,Phase.LOST] and not guide.latest().is_empty()
	review.text = "Вернуться   R" if guide.report else "Разбор прорыва   R"
	undo_button.visible = not review.visible
	if guide.report:
		action.disabled = true
		hint.text = "Красный след   /   путь без новых попаданий"
	elif folded:
		hint.text = "Esc   /   Вернуться к выбору. Карта и пара сохранены."
	elif guide.tips and not over and target<0:
		if s.phase==Phase.PREPARE and s.wave==1 and s.cards.towers.is_empty() and selected in [-1,1]:
			hint.text = "Нажмите 1 для выбора баллисты. Поставьте её на зелёную точку у дороги."
		elif s.phase==Phase.PREPARE and s.wave==1 and s.cards.hand.any(func(card): return card.kind==R.BALLISTA) and s.cards.towers.values().any(func(t): return t.kind==R.BALLISTA):
			hint.text = "Вторая такая же карта на башне повысит её уровень. На пустой клетке появится новая башня."
		elif s.phase==Phase.PREPARE and s.wave==3:
			hint.text = "Зоны обстрела пересекаются? Обе башни смогут атаковать врага на общем участке дороги."
		elif s.phase==Phase.CHOICE and not s.evolution.offers.is_empty():
			hint.text = "Выберите карту и пару (F1–F3). На шестой волне ищите знак мутации над врагами."
		elif s.phase==Phase.COMBAT and s.wave==6:
			hint.text = "Золотой знак отмечает носителя мутации. Вспышка кольца показывает срабатывание."
	if not guide.report and s.phase in [Phase.WON,Phase.LOST]:
		hint.text = "Повторить забег на той же карте   /   Пробел"
	pairs.visible = not folded and not guide.report
	scroll.visible = not folded and not guide.report
	previous_card.visible = not folded and row.get_child_count() > R.HAND_LIMIT
	next_card.visible = previous_card.visible
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.modulate = Color("ffffff99") if s.phase == Phase.COMBAT else Color.WHITE
	_inspect()


func _pair_button(pair: Dictionary) -> void:
	var b := Button.new()
	style(b)
	if pair_id==pair.id:
		b.add_theme_stylebox_override("normal",box(Color("343933"),GOLD,8,3))
	b.add_theme_stylebox_override("pressed",box(INK,GOLD,8,3))
	b.custom_minimum_size = Vector2(356,432)
	b.draw.connect(guide.offer.bind(b,pair,pairs.get_child_count()))
	b.tooltip_text = pair.answer
	b.pressed.connect(func():
		pair_id = pair.id
		_refresh())
	pairs.add_child(b)


func _release() -> void:
	if run.submit(C.RELEASE, selected):
		_select(-1)


func _cards(cards: Array) -> void:
	for card in cards:
		var b := Button.new()
		var kind: String = card.kind
		b.set_meta("id",card.id)
		b.custom_minimum_size = Vector2(120,128)
		b.disabled = run.state.phase not in [Phase.PREPARE,Phase.CHOICE]
		style(b)
		var chosen: bool = selected == card.id
		var lesson: bool = guide.tips and run.state.phase==Phase.PREPARE and selected<0 and run.state.wave==1 and kind==R.BALLISTA and row.get_child_count()==0
		b.add_theme_stylebox_override("normal",box(Color("4a4030") if chosen else FACE,GOLD if chosen or lesson else EDGE,8,3 if chosen or lesson else 1))
		if chosen:
			b.add_theme_stylebox_override("hover",box(Color("4a4030"),GOLD,8,3))
		b.tooltip_text = LABELS[kind]+"\n"+DESCRIPTIONS[kind]
		var number := row.get_child_count()+1
		b.draw.connect(func():
			b.draw_string(ThemeDB.fallback_font,Vector2(8,20),str(number),0,-1,14,MUTED)
			if chosen:
				b.draw_string(ThemeDB.fallback_font,Vector2(94,21),"✓",0,-1,18,GOLD)
			board.icon(b,kind,Vector2(60,47))
			b.draw_line(Vector2(10,89),Vector2(110,89),EDGE)
			var name_text: String = {R.UPGRADE:"Улучшение",R.DOUBLE:"Механизм"}.get(kind,LABELS[kind])
			b.draw_string(heading,Vector2(2,114),name_text,HORIZONTAL_ALIGNMENT_CENTER,116,16,GOLD if chosen else IVORY))
		b.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and run.state.phase == Phase.PREPARE:
				pressed_id = card.id
				start_pos = get_viewport().get_mouse_position())
		b.pressed.connect(_select.bind(card.id))
		row.add_child(b)
