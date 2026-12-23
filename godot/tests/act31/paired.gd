extends "batch.gd"
## Compare one legal reaction with one policy-default play, before the reserve is spent.
const Lab = preload("control.gd")
const PRIORITY := {
	"shell":[R.CANNON,R.FROST,R.BRAZIER,R.BALLISTA],
	"scatter":[R.BALLISTA,R.UPGRADE,R.DOUBLE,R.FROST],
	"escort":[R.BALLISTA,R.FROST,R.CANNON],
	"cocoon":[R.BALLISTA,R.CANNON,R.BRAZIER,R.FROST,R.RANGE],
	"dash":[R.BALLISTA,R.CANNON,R.DOUBLE],
	"molt":[R.BALLISTA,R.BRAZIER,R.CANNON]
}


func pick(run: Run, key: String) -> Array:
	var hand := run.state.cards.hand.duplicate()
	if not key.is_empty():
		var order: Array = PRIORITY[key]+ORDER
		hand.sort_custom(func(a,b): return order.find(a.kind)<order.find(b.kind))
	for card in hand:
		var action := move(run,card)
		if action.is_empty():
			continue
		if key in ["cocoon","dash","molt"] and card.kind in R.REACH:
			for cell in [87,88,89,86,85,90,91]:
				if not run.state.cards.towers.has(cell) and not run.options(card.id,cell).is_empty():
					action = [cell,""]
					break
		return [card.id,action[0],action[1],card.kind]
	return []


func probe(branch: Run, pair: Dictionary, card: int) -> bool:
	var s := branch.state
	var initial := s.cards.snapshot()
	var out := {"seed":s.seed_value,"risk":pair.risk,"pair":pair.id,"reward":card,"rows":[]}
	for arm in ["base","blind","target"]:
		var chosen := []
		var undo := 0
		if arm!="base":
			chosen = pick(branch,pair.mutation if arm=="target" else "")
			if chosen.is_empty():
				continue
			require(branch.submit(C.PLAY,chosen[0],chosen[1],chosen[2]),"control play")
			undo += 1
			if arm=="target" and pair.mutation=="escort":
				for cell in s.cards.towers:
					if s.cards.towers[cell].kind in [R.BALLISTA,R.FROST]:
						require(branch.submit(C.AIM,-1,cell,"strong"),"control aim")
						undo += 1
		require(s.cards.can_start(),"unplayable")
		for factor in [1,2]:
			for neutral in [false,true]:
				var b := Run.State.Combat.new(s.cards,s.route,6,s.evolution)
				var row := Lab.measure(b,factor,neutral,pair.carriers)
				row.merge({"arm":arm,"move":chosen,"factor":factor,"neutral":neutral})
				out.rows.append(row)
		for i in undo:
			require(branch.submit(C.UNDO),"control undo")
		require(s.cards.snapshot()==initial,"restore control")
	out.error = fault
	if not fault.is_empty():
		failed += 1
	print(JSON.stringify(out))
	return true
