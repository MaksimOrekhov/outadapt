extends Node2D
## Presentation only. All evidence comes from the current run.
const Board = preload("board.gd")
const R = Board.R
const E = preload("../sim/v2/evolution.gd")
const GOLD := Board.GOLD
const PAPER := Color("f5e7cc")
const ASH := Color("c9bda9")
const INK := Color("151c20")
const RED := Color("ff9878")
const RISK := [Board.GREEN, GOLD, RED]
const MARK := {"shell":"⬟","scatter":"⁙","dash":"»","escort":"◆","molt":"≈","cocoon":"◉"}
const EFFECT := {
	"shell":"Первый прямой удар слабее на %d%%" % roundi(100*(1-R.COVER_FACTOR)),
	"scatter":"Рой разделится на пары",
	"dash":"После замедления — рывок",
	"escort":"Впереди тяжёлого идёт охрана",
	"molt":"В середине пути огонь погаснет",
	"cocoon":"Защита на первой трети пути",
}
var hud
var tips := true
var report := false
var offset := 0


func line(c, x, y, w, value, size := 18, color := PAPER, serif := false):
	var font: Font = hud.heading if serif else ThemeDB.fallback_font
	while size > 13 and font.get_string_size(value,0,-1,size).x > w:
		size -= 1
	c.draw_string(font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER,w,size,color)


func plate(rect: Rect2):
	draw_style_box(hud.box(INK, hud.EDGE, 8),rect)


func badge(c, at: Vector2, key: String, radius: float):
	c.draw_circle(at,radius,INK)
	c.draw_arc(at,radius-1,0,TAU,40,GOLD,1.6,true)
	var r := radius*0.55
	if key=="shell":
		var points := PackedVector2Array()
		for p in [Vector2(-1,-0.75),Vector2(0,-1.1),Vector2(1,-0.75),Vector2(0,1.25)]:
			points.append(at+p*r)
		c.draw_colored_polygon(points,GOLD)
		c.draw_line(at-Vector2(0,r*0.8),at+Vector2(0,r*0.7),INK,1.6,true)
	elif key=="scatter":
		for dx in [-1,1]:
			for dy in [-1,1]:
				c.draw_circle(at+Vector2(dx,dy)*r*0.62,r*0.36,GOLD)
	else:
		line(c,at.x-radius,at.y+radius*0.45,2*radius,MARK[key],roundi(radius*1.5),GOLD)


func offer(b: Button, pair: Dictionary, index: int):
	var color: Color = RISK[pair.risk]
	var key: String = pair.mutation
	var active: bool = hud.pair_id==pair.id
	b.draw_line(Vector2(24,5),Vector2(332,5),color,4)
	line(b,8,42,340,"F%d    /    %s РИСК" % [index+1,E.RISKS[pair.risk].to_upper()],17,color)
	line(b,12,91,332,pair.bonus.label,24,PAPER,true)
	line(b,8,120,340,"для всей обороны",16,ASH)
	b.draw_line(Vector2(24,161),Vector2(332,161),hud.EDGE,1)
	badge(b,Vector2(178,161),key,26)
	line(b,12,220,332,E.TRAITS[key][0],24,GOLD,true)
	line(b,12,250,332,EFFECT[key],18)
	line(b,12,281,332,"Волна 6    /    носителей  %d" % pair.carriers.size(),17,color)
	line(b,12,314,332,pair.reason,16,ASH)
	b.draw_line(Vector2(24,338),Vector2(332,338),hud.EDGE,1)
	line(b,12,370,332,"Страж "+pair.boss,18)
	line(b,10,412,336,"◆   Выбрано" if active else "Выбрать пару",17,GOLD if active else ASH)


func source(cell: int) -> String:
	return "%s %s%d" % [hud.LABELS[hud.run.state.cards.towers[cell].kind],String.chr(65+cell%16),1+floori(cell/16.0)]


func evidence(data: Dictionary) -> String:
	if data.damage<=0:
		return "За пять волн башни не нанесли урона"
	var top = data.cells.find_key(data.cells.values().max())
	var area = ["у входа","в середине","у ворот"][data.sections.find(data.sections.max())]
	return "Лидер  ·  %s  (%d%% урона)      /      Больше всего урона %s  ·  %d%%" % [source(top),roundi(100*data.cells[top]/data.damage),area,roundi(100*data.sections.max()/data.damage)]


func latest() -> Dictionary:
	var s = hud.run.state
	return s.leaks[-1-offset] if not s.leaks.is_empty() else s.last_leak


func point(s, d: float) -> Vector2:
	return Board.ORIGIN + s.route.pos_at(d)*Board.CELL


func breach(s):
	var leak := latest()
	var start: float = leak.last.get("distance",0)
	draw_rect(Rect2(0,80,1205,602),Color("0c151977"))
	for i in ceili(s.route.length*8):
		var d := i/8.0
		draw_line(point(s,d),point(s,minf(d+0.125,s.route.length)),RED if d>=start else GOLD,5,true)
	if not leak.last.is_empty():
		var a: Vector2 = hud.board.center(leak.last.cell)
		var b := point(s,start)
		draw_arc(a,32,0,TAU,48,GOLD,3,true)
		draw_dashed_line(a,b,PAPER,2,6)
		draw_circle(b,10,INK)
		draw_circle(b,6,GOLD)
	plate(Rect2(327,88,555,44))
	line(self,335,117,539,"Прорыв №%d   /   Волна %d   ·   %s   ·   −%d ♥" % [leak.id,leak.wave,R.TYPES[leak.kind].label,leak.loss],19,GOLD)


func summary(s):
	plate(Rect2(217,141,774,470))
	var outcome := "Крепость пала"
	if s.phase==hud.Phase.WON:
		outcome = "Крепость устояла. " + ("Страж прошёл." if s.combat.guardian_passed else "Страж уничтожен.")
	line(self,240,198,728,outcome,28,GOLD,true)
	line(self,240,248,728,"Волна %d    /    Убито %d    /    Крепость %d ♥" % [s.wave,s.kills,s.hp],21)
	draw_line(Vector2(270,279),Vector2(938,279),hud.EDGE,1)
	line(self,240,316,728,"ЛУЧШИЕ БАШНИ   /   УРОН",16,ASH)
	var ranking: Array = s.damage_by_cell.keys()
	ranking.sort_custom(func(a,b): return s.damage_by_cell[a]>s.damage_by_cell[b])
	for i in mini(3,ranking.size()):
		var cell = ranking[i]
		line(self,240,355+37*i,728,"%s    ·    %d" % [source(cell),roundi(s.damage_by_cell[cell])],21)
	if not s.evolution.history.is_empty():
		var p = s.evolution.history.back()
		line(self,240,506,728,p.bonus.label+"    /    "+E.TRAITS[p.mutation][0],23,GOLD,true)
	line(self,240,564,728,"Без потерь" if s.last_leak.is_empty() else "Последняя потеря здоровья   ·   волна %d   /   R для разбора" % s.last_leak.wave,17,ASH)


func combat(s):
	for event in s.combat.activations:
		var age: int = s.wave_tick-event.tick
		if age>=42:
			continue
		var at: Vector2 = Board.ORIGIN+event.position*Board.CELL
		draw_arc(at,23+age*0.7,0,TAU,48,Color(GOLD,1-age/42.0),3,true)
		badge(self,at-Vector2(0,32+age),event.mutation,14)
		if event.action=="break":
			for i in 6:
				var dir := Vector2.from_angle(i*TAU/6.0)
				var shard := at+dir*(18+age*0.9)
				draw_line(shard,shard+dir*6,Color(GOLD,1-age/42.0),3,true)
			draw_line(at-Vector2(11,21+age),at-Vector2(-11,43+age),RED,3,true)
	for e in s.combat.enemies:
		if e.d>s.route.length*0.85:
			var gate := point(s,s.route.length)-Vector2(0,55)
			draw_circle(gate,18,RED)
			line(self,gate.x-16,gate.y+9,32,"!",26,INK,true)
		if tips and s.wave==6 and not s.combat.activations.is_empty() and e.id==s.combat.activations[0].id and s.wave_tick-e.born<90:
			draw_arc(Board.ORIGIN+e.at*Board.CELL,37,0,TAU,48,GOLD,2,true)
		if e.kind!="guardian":
			continue
		plate(Rect2(324,86,560,56))
		var skill: String = "Страж"
		if e.boss!="":
			badge(self,Vector2(353,113),e.boss,19)
			skill += "   /   "+E.TRAITS[e.boss][0]
		line(self,378,115,480,"%s    ·    %d / %d" % [skill,ceili(e.hp),ceili(e.max_hp)],18,GOLD,true)
		draw_rect(Rect2(380,126,477*e.hp/e.max_hp,5),RED)


func _draw():
	var s = hud.run.state
	if report:
		breach(s)
	elif s.phase in [hud.Phase.WON,hud.Phase.LOST]:
		summary(s)
	elif s.phase==hud.Phase.CHOICE and not hud.folded and not s.evolution.offers.is_empty():
		draw_rect(Rect2(0,80,1205,602),Color("101719be"))
		line(self,50,132,1100,"Гонка эволюций",34,GOLD,true)
		line(self,50,170,1100,evidence(s.evolution.stats.data),20)
		line(self,50,203,1100,"ИТОГИ ВОЛН 1–5    ·    БОНУС И МУТАЦИЯ ДЕЙСТВУЮТ ДО КОНЦА ЗАБЕГА",16,ASH)
	elif s.phase==hud.Phase.COMBAT:
		combat(s)
	elif tips and s.phase==hud.Phase.PREPARE:
		if s.wave==1 and s.cards.towers.is_empty() and hud.selected in [-1,1]:
			for cell in range(160):
				if cell>=32 and not hud.run.options(1,cell).is_empty():
					draw_arc(hud.board.center(cell),19,0,TAU,48,GOLD,3,true)
					break
		elif s.wave==3 and hud.selected<0 and hud.target<0:
			for cell in s.cards.towers:
				var gun: Dictionary = s.evolution.boosted(s.cards.towers[cell])
				if gun.kind in R.REACH and gun.kind!=R.GENERATOR:
					draw_set_transform(hud.board.center(cell),0,Vector2(1,Board.CELL.y/Board.CELL.x))
					var radius: float = R.reach(gun)*Board.CELL.x
					draw_circle(Vector2.ZERO,radius,Color(Board.GREEN,0.09))
					draw_arc(Vector2.ZERO,radius,0,TAU,80,Board.GREEN,1.5,true)
					draw_set_transform(Vector2.ZERO)
