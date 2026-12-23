extends SceneTree
## Deterministic forest experiment. No production code or player files are modified.
const Run = preload("../../scripts/sim/v2/run.gd")
const Slot = preload("../../scripts/sim/v2/slot.gd")
const C = Run.Cmd
const R = Run.Rules
const P = Run.Phase
const CASES := ["mixed","special","reserve",R.BALLISTA,R.CANNON,R.GENERATOR,R.BRAZIER,R.FROST]
const CELLS := [34,35,50,51,54,55,57,58,60,61,83,84,86,87,89,90,92,93]
const ORDER := [R.BALLISTA,R.FROST,R.CANNON,R.BRAZIER,R.GENERATOR,R.UPGRADE,R.DOUBLE,R.TRACER,R.SPLIT,R.RANGE]
var policy: String
var fault := ""
var failed := 0
var completed := 0


func require(ok: bool, label: String) -> void:
	if not ok and fault.is_empty():
		fault = label


func move(run: Run, card: Dictionary) -> Array:
	if card.kind==policy:
		return []
	var towers := run.state.cards.towers
	var cells := towers.keys()
	if card.kind in R.BRANCHES:
		var positions := CELLS.duplicate()
		if card.kind==R.GENERATOR:
			positions.push_front(51)
		elif card.kind==R.CANNON:
			positions.push_front(50)
		if policy=="special":
			cells.append_array(positions)
		else:
			cells = positions.filter(func(x): return not towers.has(x))+cells
	for cell in cells:
		var opts := run.options(card.id,cell)
		if not opts.is_empty():
			return [cell,opts[0]]
	return []


func prepare(run: Run) -> void:
	var s := run.state
	var reserve := 2 if policy=="reserve" and s.wave<6 else 0
	for card in s.cards.hand.duplicate():
		if s.cards.hand.size()<=reserve and s.cards.can_start():
			break
		var m := move(run,card)
		if m.is_empty():
			continue
		if s.wave==1 and s.cards.towers.is_empty():
			var before := s.cards.snapshot()
			require(run.submit(C.PLAY,card.id,m[0],m[1]) and run.submit(C.UNDO) and before==s.cards.snapshot(),"undo")
		require(run.submit(C.PLAY,card.id,m[0],m[1]),"play")
	if s.cards.hand.size()>R.HAND_LIMIT:
		require(not run.submit(C.START) and run.submit(C.RELEASE,s.cards.hand.front().id),"limit")
	require(s.cards.hand.size()<=R.HAND_LIMIT,"hand")
	if not s.cards.hand.is_empty():
		require(not run.submit(C.RELEASE,s.cards.hand.front().id),"illegal release")
	for t in s.cards.towers.values():
		require(t.kind!=policy,"excluded")


func reward(run: Run) -> int:
	var s := run.state
	var best := -100
	var id := -1
	var seen := []
	for card in s.cards.offers:
		require(card.kind not in seen and (card.kind==R.FORTIFY or s.cards._has_target(card.kind)),"offer")
		seen.append(card.kind)
		var score := 15-ORDER.find(card.kind)
		var built := s.cards.towers.values().any(func(t): return t.kind==card.kind)
		if policy=="special":
			if card.kind in [R.BALLISTA,R.UPGRADE,R.DOUBLE]:
				score += 20
		elif card.kind in R.BRANCHES and not built:
			score += 20
		if card.kind==policy:
			score = -50
		if score>best:
			id = card.id
			best = score
	require(id>=0 and seen.size()<=3,"empty")
	return id


func battle(run: Run) -> void:
	prepare(run)
	var s := run.state
	var towers := s.cards.towers.duplicate(true)
	var preview := run.forecast()
	if not run.submit(C.START):
		require(false,"blocked start")
		return
	require(not run.submit(C.UNDO) and s.history.is_empty(),"locked")
	run.advance(6000)
	require(towers==s.cards.towers,"build changed")
	require(s.phase in [P.LOST,P.WON,P.CHOICE],"stuck")
	var actual := []
	for row in preview:
		if row.id in s.combat.cancelled:
			require(row.retinue and s.combat.boss_dead,"cancel")
		elif row.tick<=s.wave_tick:
			actual.append({"id":row.id,"tick":row.tick,"kind":row.kind,"loss":row.loss,
				"traits":row.traits,"boss":row.boss,"retinue":row.retinue})
	require(actual==s.combat.arrivals,"forecast")
	if s.phase==P.CHOICE:
		require(not run.submit(C.START) and not run.submit(C.ACCEPT),"skip")


func accept(run: Run, id: int, pair := "") -> void:
	var s := run.state
	var n := s.rewards
	var hand := s.cards.hand.duplicate(true)
	for offered in s.cards.offers:
		if offered.id==id and offered.kind!=R.FORTIFY:
			hand.append(offered)
	require(run.submit(C.ACCEPT,id,-1,pair) and s.rewards==n+1 and not run.submit(C.ACCEPT,id,-1,pair),"reward")
	require(s.cards.hand==hand,"delivery")
	require(s.cards.offers.is_empty() and s.evolution.offers.is_empty(),"stale")


func emit(run: Run, pair: Dictionary, start_hp: int, card: int) -> void:
	var s := run.state
	var killed: bool = s.wave==10 and s.combat!=null and s.combat.boss_dead
	var ids := {}
	for i in R.STARTING_HAND.size():
		ids[i+1] = true
	var spent := 0
	for entry in run.journal().entries:
		match entry.action:
			C.ACCEPT: ids[entry.id] = true
			C.PLAY,C.RELEASE: spent += 1
			C.UNDO: spent -= 1 # This bot only undoes PLAY in campaigns.
	require(ids.size()==spent+s.cards.hand.size(),"card conservation")
	if s.wave==10 and s.phase in [P.WON,P.LOST]:
		require(s.rewards==9 and ids.size()==15 and s.evolution.history.size()==1,"budget")
		if s.phase==P.WON:
			require(killed!=s.combat.guardian_passed,"guardian")
	if not fault.is_empty():
		failed += 1
	print(JSON.stringify({"seed":s.seed_value,"policy":policy,"risk":pair.get("risk",-1),
		"pair":pair.get("id",""),"reward":card,"cards":ids.size(),"hp5":start_hp,"hp":s.hp,"wave":s.wave,
		"survived":s.phase==P.WON,"killed":killed,"tick":s.tick,"error":fault}))


func campaign(number: int) -> void:
	fault = ""
	var run := Run.new(number)
	run.trace_enabled = true
	var s := run.state
	for w in range(1,6):
		battle(run)
		if not fault.is_empty() or s.phase!=P.CHOICE:
			emit(run,{},s.hp,-1)
			return
		if w<5:
			accept(run,reward(run))
	var card := reward(run)
	var keys := []
	require(s.evolution.offers.size()==3 and not run.submit(C.ACCEPT,card),"mandatory")
	require(not run.submit(C.ACCEPT,-1,-1,s.evolution.offers[0].id),"pair alone")
	var data: Dictionary = bytes_to_var(var_to_bytes(Slot.pack_run(run,{},true)))
	var prefix_error := fault
	for pair in s.evolution.offers:
		fault = prefix_error
		require(pair.mutation not in keys and pair.risk==keys.size() and not pair.carriers.is_empty(),"pairs")
		keys.append(pair.mutation)
		prefix_error = fault
		var saved := Slot.new().verify(data,4)
		if saved.is_empty():
			require(false,"load")
			emit(run,pair,s.hp,card)
			return
		var branch: Run = saved.run
		branch.trace_enabled = false
		accept(branch,card,pair.id)
		if probe(branch,pair,card):
			continue
		var st := branch.state
		for w in range(6,11):
			require(st.evolution.history==[pair],"history")
			battle(branch)
			if not fault.is_empty() or st.phase!=P.CHOICE:
				break
			accept(branch,reward(branch))
		emit(branch,pair,s.hp,card)
		completed += 1


func probe(_branch: Run, _pair: Dictionary, _card: int) -> bool:
	return false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or args[0] not in CASES or not args[1].is_valid_int() or not args[2].is_valid_int() or args[2].to_int()<1:
		printerr("policy first_seed count")
		quit(2)
		return
	policy = args[0]
	for number in range(args[1].to_int(),args[1].to_int()+args[2].to_int()):
		campaign(number)
	quit(1 if failed>0 else 0)
