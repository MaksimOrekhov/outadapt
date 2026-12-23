extends Node2D
## Forest board for the card scene. The simulation owns all route and cell IDs.
const R = preload("../sim/v2/rules.gd")
const ORIGIN := Vector2(100, 107)
const CELL := Vector2(63, 54)
const NAMES := {R.BALLISTA:"arrow", R.CANNON:"cannon", R.BRAZIER:"ember", R.FROST:"frost", R.GENERATOR:"beacon"}
const BUGS := {"basic":"leafbug", "fast":"firebug", "heavy":"basalt_tortoise", "elite":"scorpion", "guardian":"rune_guardian"}
const GREEN := Color("#97d7b3")
const GOLD := Color("#f2cc86")
var cache := {}
var hud
var floor_layer := Node2D.new()


func _ready() -> void:
	floor_layer.show_behind_parent = true
	floor_layer.draw.connect(_landscape)
	add_child(floor_layer)


func tex(path: String) -> Texture2D:
	if not cache.has(path):
		var file := "res://assets/" + path + ".png"
		cache[path] = load(file) if ResourceLoader.exists(file) else null
	return cache[path]


func sprite(canvas: CanvasItem, path: String, center: Vector2, size: Vector2, shade := Color.WHITE, frame := 0, span := 0) -> void:
	var t := tex(path)
	if not t:
		return
	var rect := Rect2(center - size / 2, size)
	if span > 0:
		canvas.draw_texture_rect_region(t, rect, Rect2(frame * span, 0, span, span), shade)
	else:
		canvas.draw_texture_rect(t, rect, false, shade)


func _landscape() -> void:
	var c := floor_layer
	var rng := RandomNumberGenerator.new()
	rng.seed = 2817
	c.draw_rect(Rect2(-100,-100,1800,1100), Color("#191e22"))
	for x in 7:
		for y in 4:
			var variant := ["", "_2", "_3"][rng.randi_range(0, 2)] as String
			sprite(c, "biomes/ground_forest" + variant, Vector2(x*200+90,y*200+70), Vector2(202,202), Color("#a3b9b1"))
	c.draw_rect(Rect2(0,0,1600,900),Color("194e4b38"))
	var points := PackedVector2Array()
	for point in hud.run.state.route.points:
		points.append(ORIGIN + point * CELL)
	var line := PackedVector2Array([points[0]])
	for i in range(1,points.size()-1):
		var mid := points[i]
		var a := mid + mid.direction_to(points[i-1])*48
		var b := mid + mid.direction_to(points[i+1])*48
		for j in 17:
			line.append(a.bezier_interpolate(mid,mid,b,j/16.0))
	line.append(points[-1])
	for layer in [[71,"30281730"],[62,"332c2290"],[56,"775d3e"],[52,"937453"],[46,"a98963"],[33,"b59268"]]:
		c.draw_polyline(line, Color(layer[1]), layer[0], true)
	for i in 4700:
		var dist: float = rng.randf()*hud.run.state.route.length
		var pos: Vector2 = ORIGIN+hud.run.state.route.pos_at(dist)*CELL
		var facing: Vector2 = hud.run.state.route.pos_at(dist+0.01)-hud.run.state.route.pos_at(dist-0.01)
		var offset := rng.randf_range(-32,32)
		var at := pos + facing.normalized().orthogonal()*offset
		if absf(offset)>23:
			var shade := Color("53482c94") if i%2 else Color("96825496")
			c.draw_circle(at,rng.randf_range(0.7,3.8),shade)
		else:
			c.draw_line(at,at+facing.normalized()*rng.randf_range(1,8),Color("6244283a") if i%2 else Color("f5d39942"),rng.randf_range(1,3))
	for i in 85:
		var dist := i * 0.51
		var at: Vector2 = ORIGIN + hud.run.state.route.pos_at(dist)*CELL
		var dir: Vector2 = hud.run.state.route.pos_at(dist+0.05)-hud.run.state.route.pos_at(dist)
		at += dir.normalized().orthogonal()*rng.randf_range(32,38)*(-1 if i%2 else 1)
		for j in 4:
			c.draw_line(at+Vector2(j*2,0),at+Vector2(j*3-2,-rng.randf_range(3,10)),Color("a7a66399"),1.8,true)
	for d in [3,10,19,25,34,41]:
		var at: Vector2 = ORIGIN + hud.run.state.route.pos_at(d)*CELL
		var dir: Vector2 = hud.run.state.route.pos_at(d+0.1)-hud.run.state.route.pos_at(d)
		c.draw_set_transform(at,dir.angle())
		for j in [-5,3]:
			c.draw_polyline(PackedVector2Array([Vector2(j-4,-6),Vector2(j+2,0),Vector2(j-4,6)]),Color("f9d99caa"),2,true)
		c.draw_set_transform(Vector2.ZERO)
	for i in 850:
		var p := Vector2(rng.randf_range(50,1185),rng.randf_range(95,666))
		var cell := Vector2i(((p-ORIGIN)/CELL).floor())
		if hud.run.state.route.cells.has(cell):
			continue
		c.draw_line(p,p+Vector2(2,-4),Color("dde19755"),1.8)
	for i in 96:
		var pos := Vector2(rng.randf_range(70,1170),rng.randf_range(115,643))
		var cell := Vector2i(((pos-ORIGIN)/CELL).floor())
		if not hud.run.state.route.cells.has(cell) and pos.distance_to(ORIGIN+(Vector2(cell)+Vector2.ONE*0.5)*CELL)<28:
			sprite(c, "biomes/props/forest_" + ["bush_v4","rock1_v4","rock2_v4","bush_v4","mushrooms"][i%5], pos, Vector2.ONE*rng.randf_range(22,56))
	for x in [126,405,630,846,1080]:
		var y := 264 if x == 405 or x == 126 else 432
		var pos := Vector2(x,y)
		for i in 4:
			sprite(c,"biomes/props/forest_"+["bush_v4","oak_v4","rock1_v4","bush_v4"][i],
				pos+Vector2(i*32-43,rng.randf_range(-8,8)),Vector2.ONE*(83 if i==1 else 52),Color("aec9ba"))
	for y in 14:
		for x in 25:
			if x in range(2,23) and y in range(2,13):
				continue
			var pos := Vector2(x*52+rng.randf_range(-18,18),y*53+rng.randf_range(-10,10))
			if pos.distance_to(Vector2(957,188)) < 80:
				continue
			var kind: String = ["pine_v4","oak_v4","bush_v4","rock2_v4"][rng.randi_range(0,3)]
			sprite(c, "biomes/props/forest_"+kind, pos, Vector2.ONE*rng.randf_range(80,140), Color("#abc3b7"))
	sprite(c,"biomes/portal",line[0]+Vector2(-30,-16),Vector2(116,116),Color.WHITE,0,128)
	sprite(c,"biomes/castle_forest",line[-1]+Vector2(62,-20),Vector2(139,139))


func tower(c: CanvasItem, kind: String, at: Vector2, level: int, branch: String, side: float, angle: float, tint := Color.WHITE) -> void:
	var path: String = "custom_towers/" + NAMES[kind]
	var suffix := str(level)
	if level == 3:
		suffix += "b" if branch == R.BRANCHES[kind][1] else "a"
	c.draw_set_transform(at + Vector2(0, side*0.36),0,Vector2(1,0.28))
	c.draw_circle(Vector2.ZERO,side*0.53,Color("13162085"))
	c.draw_set_transform(Vector2.ZERO)
	sprite(c,path+"_base_"+str(level),at-Vector2(0,side*0.1),Vector2(side,side*1.25),tint)
	c.draw_set_transform(at,angle)
	sprite(c,path+"_weapon_"+suffix,Vector2.ZERO,Vector2.ONE*side*1.5,tint,0,96)
	c.draw_set_transform(Vector2.ZERO)


func icon(c: CanvasItem, kind: String, at: Vector2) -> void:
	for ring in range(10,0,-1):
		c.draw_circle(at,ring*4.5,Color("ddb06609"))
	if kind in NAMES:
		tower(c, kind, at, 1, "", 64, 0.69 if kind in [R.BALLISTA,R.CANNON] else 0.0)
	elif kind == R.SPLIT:
		for i in [-1,1]:
			c.draw_set_transform(at,0.28*i)
			c.draw_line(Vector2(0,31),Vector2(0,-25),GOLD,5,true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(0,-37),Vector2(-9,-16),Vector2(9,-16)]),Color("f3e5cc"))
		c.draw_set_transform(Vector2.ZERO)
	elif kind == R.TRACER:
		for i in 4:
			c.draw_set_transform(at,i*PI/2)
			c.draw_colored_polygon(PackedVector2Array([Vector2(-10,-10),Vector2(0,-36),Vector2(10,-10),Vector2(0,-4)]),GOLD)
		c.draw_set_transform(Vector2.ZERO)
	elif kind == R.FORTIFY:
		sprite(c,"biomes/castle_forest",at,Vector2(80,80))
	elif kind == R.UPGRADE:
		c.draw_set_transform(at,0.59)
		c.draw_rect(Rect2(-5,-15,11,53),Color("a96d40"))
		c.draw_rect(Rect2(-25,-26,50,21),Color("d8c6a9"))
		c.draw_rect(Rect2(-17,-23,34,16),Color("777f80"))
		c.draw_rect(Rect2(-7,-27,14,24),GOLD)
		c.draw_set_transform(Vector2.ZERO)
	elif kind == R.DOUBLE:
		for offset in [Vector2(-12,-7),Vector2(14,11)]:
			var radius := 20 if offset.x<0 else 15
			for i in 10:
				c.draw_set_transform(at+offset, i*TAU/10)
				c.draw_rect(Rect2(-4,-radius-4,8,9),Color("cf9858"))
			c.draw_set_transform(Vector2.ZERO)
			for k in [[1.0,"e4b56e"],[0.83,"765431"],[0.63,"342f27"],[0.36,"ffd689"],[0.18,"342f27"]]:
				c.draw_circle(at+offset,radius*k[0],Color(k[1]))
	else:
		for rad in [28,17,5]:
			c.draw_arc(at,rad,0,TAU,36,GOLD,3,true)
		c.draw_line(at-Vector2(33,0),at+Vector2(33,0),GOLD,2)
		c.draw_line(at-Vector2(0,33),at+Vector2(0,33),GOLD,2)


func center(id: int) -> Vector2:
	return ORIGIN + (Vector2(id % 16, floori(id / 16.0)) + Vector2.ONE*0.5)*CELL


func _draw() -> void:
	var s = hud.run.state
	var focus: int = hud.cursor
	if hud.selected >= 0 and s.phase == hud.Phase.PREPARE:
		for i in 160:
			if not hud.run.options(hud.selected,i).is_empty():
				draw_circle(center(i),4,GREEN)
				draw_arc(center(i),9,0,TAU,24,Color("97d7b380"),1.5,true)
	if focus >= 0:
		var pos := center(focus)
		var r: float = hud.radius(focus)
		if r > 0:
			draw_set_transform(pos,0,Vector2(1,CELL.y/CELL.x))
			draw_circle(Vector2.ZERO,r*CELL.x,Color("97d7b328"))
			draw_arc(Vector2.ZERO,r*CELL.x,0,TAU,100,GREEN,2,true)
			draw_set_transform(Vector2.ZERO)
		var valid: bool = hud.selected < 0 or not hud.run.options(hud.selected,focus).is_empty()
		draw_rect(Rect2(pos-CELL/2+Vector2.ONE*2,CELL-Vector2.ONE*4),GREEN if valid else Color("ff9983"),false,3)
		var kind: String = hud.card_kind()
		if valid and kind in NAMES and not s.cards.towers.has(focus):
			tower(self,kind,pos,1,"",55,0.6,Color(1,1,1,0.65))
	for cell in s.cards.towers:
		var t: Dictionary = s.cards.towers[cell]
		var at := center(cell)
		tower(self,t.kind,at,t.level,t.branch,54,hud.angles.get(cell,0.5 if t.kind in [R.CANNON,R.BALLISTA] else 0.0))
		for j in t.level:
			draw_circle(at+Vector2(8*j-4*(t.level-1),23),3.7,Color("211d19"))
			draw_circle(at+Vector2(8*j-4*(t.level-1),23),2.6,GOLD)
	if s.phase != hud.Phase.COMBAT:
		return
	for zone in s.combat.zones:
		draw_circle(ORIGIN+zone.at*CELL, R.FIRE_RADIUS*CELL.y,Color("fb802854"))
	for e in s.combat.enemies:
		var pos: Vector2 = ORIGIN + e.at*CELL
		var side: float = {"guardian":88,"heavy":62,"elite":61,"fast":42}.get(e.kind,49)
		var dir: Vector2 = s.route.pos_at(e.d+0.1)-e.at
		draw_set_transform(pos,dir.angle()-PI/2)
		sprite(self,"custom_enemies/ground/"+BUGS[e.kind],Vector2.ZERO,Vector2.ONE*side,Color.WHITE,0,64)
		draw_set_transform(Vector2.ZERO)
		if e.cocoon or e.cover > 0 or s.combat.slow(e)>0 or e.burn>s.wave_tick:
			var color := GOLD if e.cover>0 else (Color.PLUM if e.cocoon else (Color.ORANGE if e.burn>s.wave_tick else Color.SKY_BLUE))
			draw_arc(pos,side*0.43,0,TAU,32,color,2.5,true)
		if e.dash >= 0 and s.wave_tick < e.dash + R.DASH_TIME:
			draw_circle(pos,5,Color.YELLOW)
		if e.mark > s.wave_tick:
			draw_circle(pos,5,GOLD)
		var bar := pos-Vector2(16,side*0.46)
		draw_rect(Rect2(bar-Vector2.ONE,Vector2(34,6)),Color("141918"))
		draw_rect(Rect2(bar,Vector2(32*e.hp/e.max_hp,4)),Color("56d5c7"))
		var key: String = e.boss if e.boss!="" else (e.traits[0] if not e.traits.is_empty() else "")
		if key != "":
			draw_circle(bar-Vector2(5,-2),10,Color("191e22"))
			draw_string(ThemeDB.fallback_font,bar+Vector2(-10,7),hud.E.TRAITS[key][0].left(1),0,-1,14,GOLD)
	for hit in hud.flashes:
		var a := center(hit.cell)
		var b: Vector2 = ORIGIN+hit.position*CELL
		var col := Color("99cfff") if hit.tag=="chain" else Color("ffb448")
		draw_line(a,b,Color(col,0.3),7,true)
		draw_line(a,b,col,2,true)
		draw_circle(b,6,Color.WHITE)
