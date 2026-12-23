extends SceneTree
## Matched interventions only. No injected cards. HP stress and forced traits are lab arms.
const Run = preload("../../scripts/sim/v2/run.gd")
const C = Run.Cmd
const E = Run.State.Evolution
const Battle = Run.State.Combat
const LOADS := [1,2,3]
const REWARDS := [7,10,14,16,20]
const ARMS := {
	"base": [], "blind": [5,34],
	"shell": [[16,57],[10,56]], "scatter": [[16,57],[10,56]],
	"escort": [[16,57,"strong"],[10,56,"strong"]],
	"dash": [[16,57],[10,56]], "cocoon": [[16,57],[10,56]],
	"molt": [[16,57],[10,56]]
}


func opening() -> Run:
	var r := Run.new(7)
	for i in 4:
		assert(r.submit(C.PLAY,i+1,[34,35,50,51][i]))
	for w in 5:
		assert(r.submit(C.START))
		r.advance(6000)
		if w<4:
			assert(r.submit(C.ACCEPT,REWARDS[w]))
	return r


static func measure(b: Battle, load_factor: int, neutral: bool, carriers: Array) -> Dictionary:
	for group in b.groups:
		group.hp *= load_factor
	if neutral:
		b.queue = Battle.Schedule.build(b.groups,[])
	var m := {"leaks":0,"loss":0,"furthest":0.0,"heavy":0.0,"hits":0,"plates":0,"carrier_hits":0,"triggers":0}
	while b.remaining or not b.enemies.is_empty():
		assert(b.tick<6000)
		b.step()
		m.leaks += b.breaches.size()
		for cost in b.breaches:
			m.loss += cost
		for e in b.escaped:
			m.furthest = 100.0
			if e.kind=="heavy":
				m.heavy = 100.0
		for e in b.enemies:
			var progress: float = 100.0*e.d/b.route.length
			m.furthest = maxf(m.furthest,progress)
			if e.kind=="heavy":
				m.heavy = maxf(m.heavy,progress)
		for hit in b.events:
			if hit.tag!="burn":
				m.hits += 1
				m.carrier_hits += int(hit.target in carriers)
			m.plates += hit.removed
	m.triggers = b.activations.filter(func(a): return a.action in ["break","boost","cleanse"]).size()
	return m


func _initialize() -> void:
	var r := opening()
	var s := r.state
	var offers := s.evolution.offers.duplicate(true)
	assert(r.submit(C.ACCEPT,20,-1,offers[0].id))
	assert(r.submit(C.PLAY,14,36) and r.submit(C.PLAY,20,85))
	for original in offers:
		for key in E.TRAITS:
			var pair: Dictionary = original.duplicate(true)
			pair.mutation = key
			pair.carriers = E.Carriers.plan(Run.Rules.forecast(6),[pair])[0]
			s.evolution.history = [pair]
			for arm in ["base","blind","A","B"]:
				var move: Array = ARMS[arm] if arm in ARMS else ARMS[key][int(arm=="B")]
				if move.size():
					assert(r.submit(C.PLAY,move[0],move[1]))
				if move.size()==3:
					assert(r.submit(C.AIM,-1,move[1],move[2]))
				for factor in LOADS:
					for neutral in [false,true]:
						var b := Battle.new(s.cards,s.route,6,s.evolution)
						var row := measure(b,factor,neutral,pair.carriers)
						row.merge({"seed":7,"original":original.id,"risk":pair.risk,"mutation":key,"arm":arm,
							"factor":factor,"neutral":neutral,"natural":original.mutation==key,"carriers":pair.carriers})
						print(JSON.stringify(row))
				if move.size()==3:
					assert(r.submit(C.UNDO))
				if move.size():
					assert(r.submit(C.UNDO))
	quit()
