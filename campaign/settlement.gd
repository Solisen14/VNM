extends RefCounted
const Plan = preload("res://campaign/plan.gd")
const Motion = preload("res://worker_motion.gd")
const Ore = preload("res://ore_field.gd")
const MAX_CREW := 50
const STARTER := Vector3i(0,18,18)
const RESERVE := Vector3i(270,360,360)
const ICE := 48

var plan := Plan.projects()
var step := 0
var enabled := false
var elapsed := 0.0
var last_contact := 0.0
var nodes := {}
var workers := []
var sisters := []
var logbook := []
var archive := []
var metal := Vector3i.ZERO
var raw := Vector3i.ZERO
var inputs := Vector3i.ZERO
var outputs := Vector3i.ZERO
var cycles := Vector3.ZERO
var fuel := 0
var ice := ICE
var outer := RESERVE
var ore_cursor := 0
var inventory := [0,0,0,0]
var queue := [0,0,0,0]
var priority := [0,1,2,3]
var machines := []
var spent := Vector3i.ZERO
var task := {}
var project_running := false
var target_site := Vector2.ZERO
var energy := 0.0
var traffic := {}
var clad := 0
var plate := "aboard"
var cores := 0
var sections := 16
var kits := 0
var outpost_bin := Vector3i.ZERO
var outpost_fuel := 0
var cargo_transfers := 0
var times := 0.0
var flight := 0.0
var training := ""
var last_message := ""
var cooldown := 0.0
var ledger := Vector3i.ZERO
var jobs := 0
var ice_delivered := 0
var total_fabricated := 0
var handoffs := 0
var mining_runs := 0
var extra_plates := 0

func current() -> Dictionary:
	return plan[step]

func note(s: String) -> void:
	last_message = s
	logbook.push_front(s)
	cooldown = 8.0

func advance() -> void:
	if step >= plan.size()-1:
		return
	step += 1
	project_running = false
	task = {}

func available(g) -> bool:
	var line = g.industry.production
	return not enabled and line.sensor_investigated and line.platform_state == line.Platform.ONLINE and line.stored_iron() > 0 and g.work_action.is_empty()

func start(g) -> bool:
	if not available(g):
		return false
	enabled = true
	var ind = g.industry
	var chain = ind.production
	nodes = {"Intake":g.STOCKPILE,"Iron":g.refinery_position,"Reactor":ind.reactor_position,"Store":chain.platform_position}
	energy = ind.energy
	# Transfer ownership of the existing buffers. Keep loaded flights physical.
	raw = Vector3i(g.stock_fe,g.stock_cu,g.stock_si)
	# Carry HAL's samples forward as a delivery rather than deleting a hold.
	if g.ore>0 or g.repair_kits>0:
		raw += Vector3i(g.cargo_fe+2*g.repair_kits,g.cargo_cu+g.repair_kits,g.cargo_si)
		g.ore = 0
		g.repair_kits = 0
		g.cargo_fe = 0
		g.cargo_cu = 0
		g.cargo_si = 0
	inputs.x = ind.refinery.raw_input
	outputs.x = ind.refinery.refined_output
	metal.x = chain.stored_iron()
	cycles.x = ind.refinery.cycle_time
	g.stock_fe = 0
	g.stock_cu = 0
	g.stock_si = 0
	g.stock_ore = 0
	chain.inventory.clear()
	ind.refinery.raw_input = 0
	ind.refinery.refined_output = 0
	extra_plates = g.hull_stock + ind.reactor_hull_stock + g.hull_cargo
	g.hull_cargo = 0
	g.hull_stock = 0
	ind.reactor_hull_stock = 0
	new_worker(31, g.miner_position)
	carry(g, workers.back(), Vector3i(g.miner_fe,g.miner_cu,g.miner_si))
	g.miner_cargo = 0
	g.miner_fe = 0
	g.miner_cu = 0
	g.miner_si = 0
	for i in g.salvage_workers.size():
		var w: Dictionary = g.salvage_workers[i]
		if not w.active:
			continue
		new_worker(42+i,w.position)
		carry(g, workers.back(),Vector3i(w.cargo_fe,w.cargo_cu,w.cargo_si))
		if i == ind.crew and chain.in_transit > 0:
			var ore_leg: bool = chain.job == chain.Job.RAW_FE
			route(workers.back(),"input" if ore_leg else "output",w.position,nodes.Iron if ore_leg else nodes.Store,Vector3i(chain.in_transit,0,0),true)
			chain.in_transit = 0
		w.cargo = 0
		w.cargo_fe = 0
		w.cargo_cu = 0
		w.cargo_si = 0
	chain.job = chain.Job.NONE
	chain.reserved = 0
	ind.crew = -1
	g.plot_move(nodes.Intake)
	for i in 4:
		var name: String = ind.founder_name if i == 0 else "ACD-00%d" % (i+2)
		var p: Vector2 = ind.dock_port() if i == 0 else Plan.FINDS[Plan.POSTS[i]]
		sisters.append({"name":name,"p":p,"state":"docked" if i == 0 else "lost","fit":0,"cone":-1,"crew":[]})
	ledger = balance()
	note("%s  /  I have the refinery. Go find the others." % ind.founder_name)
	return true

func carry(g, w: Dictionary, load: Vector3i) -> void:
	if load != Vector3i.ZERO:
		route(w,"mine",w.p,g.STOCKPILE,load,true)

func new_worker(id: int, p: Vector2) -> void:
	workers.append({"id":id,"p":p,"v":Vector2.ZERO,"cargo":Vector3i.ZERO,"kind":"","stage":0,"wait":0.0,"skill":50,"mine":0,"haul":0,"berth":-1,"clock":0.0})

func cap() -> int:
	var count := 10
	for s in sisters:
		if s.state != "lost" and s.state != "returning" and s.state != "gone":
			count += 10
	return count

func local_count() -> int:
	var n := 0
	for w in workers:
		if w.berth < 0:
			n += 1
	return n

func balance() -> Vector3i:
	var result := metal + inputs + outputs + raw + outpost_bin + spent + Plan.bill(inventory)
	if not nodes.has("Works"):
		result += STARTER
	for w in workers:
		result += w.cargo
	for m in machines:
		if m.part >= 0:
			result += Plan.RECIPE[m.part]
	return result

func housing() -> int:
	return 1000 if nodes.has("Depot") else 500

func energy_draw() -> int:
	return 18 + 3*nodes.size() + 6*machines.size()

func generation() -> int:
	# An isolated emergency collector can recover a flat battery.
	return 128 if nodes.has("Solar") else 6

func covered(point: Vector2) -> bool:
	for name in ["Intake","Array","Relay I","Relay II"]:
		if nodes.has(name) and point.distance_to(nodes[name]) <= Plan.RANGE_LIMIT:
			return true
	return false

func placement_error(g, p: Vector2) -> String:
	var key: String = current().key
	if current().kind != "place" or project_running:
		return "No site requested"
	if not g.WORLD.grow(-85).has_point(p) or (sections > 0 and g.HULL_BOUNDS.grow(75).has_point(p)):
		return "Clear the wreck and sector edge"
	for name in nodes:
		var clearance := 200.0 if name == "Yard" or key == "Yard" else (180.0 if name == "Iron" else 140.0)
		if p.distance_to(nodes[name]) < clearance:
			return "Clear the %s" % name
	if p.distance_to(Ore.CENTER) < 180 or p.distance_to(g.industry.RICH_FIELD) < 180:
		return "Clear the mining lanes"
	if key == "Relay I":
		if p.distance_to(nodes.Intake) > 1400 or p.distance_to(Vector2(-145,180)) > 220:
			return "Choose the west corridor by the guide ring"
	elif key == "Relay II":
		if p.distance_to(nodes["Relay I"]) > 1400 or p.distance_to(Plan.OUTER) > 860 or p.distance_to(Plan.OUTER) < 480:
			return "Overlap the first relay and the outer belt"
	elif key == "Outpost":
		if p.distance_to(Plan.OUTER) > 390 or p.distance_to(Plan.OUTER) < 125 or not covered(p):
			return "Place near the belt, inside relay coverage"
	elif p.distance_to(nodes.Intake) > 1350 or p.y > -60 and sections > 0:
		return "Choose space above the wreck near the Collection Point"
	return ""

func hint(g) -> Vector2:
	var key: String = current().key
	if current().kind == "find":
		return Plan.FINDS[key]
	if current().kind == "survey":
		return Plan.OUTER
	var center: Vector2 = {"Relay I":Vector2(-145,180),"Relay II":Vector2(-1100,215),"Outpost":Vector2(-1540,400),"Memorial":Vector2(1320,400)}.get(key, Vector2(1200,-590))
	for i in 600:
		var p := center + Vector2.from_angle(i*2.39996) * sqrt(float(i))*52
		if placement_error(g,p).is_empty():
			return p
	return center

func demand() -> Array:
	var quantity := MAX_CREW-workers.size() if current().key == "Fleet" else 1
	var amounts := []
	for i in 4:
		amounts.append(current().cost[i]*quantity)
	return amounts

func shortage(including_orders := false) -> Array:
	var counts := demand()
	for i in 4:
		counts[i] = maxi(0, counts[i]-inventory[i] - (queue[i]+building(i) if including_orders else 0))
	return counts

func building(i: int) -> int:
	var n := 0
	for m in machines:
		if m.part == i:
			n += 1
	return n

func enqueue(i: int, n: int) -> void:
	if machines.is_empty() or i < 0 or i >= 4:
		return
	var limit: int = queue[i]+shortage(true)[i]
	if current().kind == "watch":
		limit = 100
	elif project_running and current().kind != "fleet":
		limit = 0
	queue[i] = clampi(queue[i]+n,0,limit)

func enqueue_all() -> void:
	if current().kind=="watch":
		return
	for i in 4:
		enqueue(i,shortage(true)[i])

func ready() -> bool:
	for i in 4:
		if inventory[i] < current().cost[i]:
			return false
	return true

func debit() -> void:
	for i in 4:
		inventory[i] -= current().cost[i]
	spent += Plan.bill(current().cost)

func status() -> String:
	if project_running:
		return "Project already in progress"
	if current().kind == "find" and kits < 1:
		return "No avionics set"
	if current().kind == "fit":
		if cores == 0 or fuel < 12 or not nodes.has("Compute"):
			return "Awaiting 12 fuel and a recovered core"
	if current().kind == "chart" and not mapped():
		return "Choose four distinct bearings"
	if current().kind == "launch" and (not mapped() or handoffs != 4 or local_count()!=10):
		return "Verify all four expeditions"
	if current().kind == "watch":
		return "Local watch active"
	if not ready() and current().kind != "fleet":
		return "Queue the missing components"
	return ""

func authorize(g, p := Vector2.ZERO) -> String:
	var error := status()
	if not error.is_empty():
		return error
	var job := current()
	if job.kind == "place":
		error = placement_error(g,p)
		if not error.is_empty():
			return error
		target_site = p
	if job.kind == "chart":
		advance()
		return ""
	project_running = true
	times = 0
	match job.kind:
		"place":
			debit()
			task = {"src":Plan.SALVAGE.get(job.key,nodes.Store),"dst":p,"assigned":false}
		"find","survey":
			target_site = hint(g)
			g.plot_move(target_site)
		"fit":
			debit()
			cores -= 1
			fuel -= 12
			sisters[handoffs].state = "transit"
			if handoffs == 0:
				g.industry.refinery.controller_id = 1
		"launch":
			flight = 0.0
			note("%s  /  If they come back, tell them where we went." % sisters[0].name)
	return ""

func keep_plate() -> void:
	if current().key == "Memorial" and not project_running:
		plate = "stored"
		advance()

func assign_cone(i: int, cone: int) -> bool:
	if current().kind != "chart" or i < 0 or i >= 4 or cone < 0 or cone >= 5:
		return false
	for s in sisters:
		if s.cone == cone:
			s.cone = sisters[i].cone
			break
	sisters[i].cone = cone
	return true

func mapped() -> bool:
	var used := []
	for s in sisters:
		if s.cone < 0 or s.cone >= 5 or s.cone in used:
			return false
		used.append(s.cone)
	return used.size() == 4

func fuel_balance() -> int:
	var total := fuel + ice + outpost_fuel + 12*handoffs
	if current().kind=="fit" and project_running:
		total += 12
	for w in workers:
		total += int(w.get("fuel",0))
	return total

func tick(g, dt: float) -> void:
	elapsed += dt
	cooldown -= dt
	energy = clampf(energy + (generation()-energy_draw())*dt,0.0,14400.0)
	var live := energy > 0 or nodes.has("Solar")
	g.industry.energy = energy
	g.industry.refinery.powered = live
	for i in 4:
		var s: Dictionary = sisters[i]
		if s.state == "returning":
			var berth: Vector2 = nodes[Plan.POSTS[i]] + Vector2(0,63)
			s.p = s.p.move_toward(berth,dt*195)
			if s.p == berth:
				s.state = "docked"
				note(s.name+"  /  "+["","I found a memory that isn't mine.","I can see the places you have been.","I remember how the hands were made."][i])
				advance()
	tick_project(g,dt)
	# Before solar deployment use the trickle feed for one machine at a time.
	tick_refineries(dt,live)
	tick_lines(dt,live)
	tick_workers(g,dt)
	g.active_drones = local_count()

func tick_refineries(dt: float, live: bool) -> void:
	for i in 3:
		if not nodes.has(["Iron","Cu","Si"][i]) or inputs[i] <= 0 or outputs[i] >= 50:
			continue
		cycles[i] += dt * (1.0 if live else 0.18)
		if cycles[i] >= 4.0:
			cycles[i] -= 4.0
			inputs[i] -= 1
			outputs[i] += 1

func tick_lines(dt: float, live: bool) -> void:
	for m in machines:
		if m.part == -1:
			for i in priority:
				if queue[i] <= 0:
					continue
				var remaining: Vector3i = metal - Plan.RECIPE[i]
				if remaining.x < 0 or remaining.y < 0 or remaining.z < 0:
					continue
				metal = remaining
				queue[i] -= 1
				m.part = i
				m.time = 2.0 if m.last == i else 3.5
				break
		else:
			m.time -= dt * (1 if live else 0.25)
			if m.time <= 0:
				inventory[m.part] += 1
				m.last = m.part
				m.part = -1

func tick_project(g, dt: float) -> void:
	if not project_running:
		return
	var job := current()
	var key: String = job.key
	match job.kind:
		"find","survey":
			if job.kind == "find" and sisters[Plan.POSTS.find(key)].state != "lost":
				return
			if g.player.distance_to(target_site) > 85:
				return
			times += dt
			if times < 4:
				return
			if job.kind == "find":
				kits -= 1
				sisters[Plan.POSTS.find(key)].state = "returning"
				note("Wake signal accepted. Docking at "+key+".")
			else:
				note("Ice detected. The outer belt contains 48 units of recoverable fuel.")
				advance()
		"study","archive":
			times += dt
			if times < 8:
				return
			if job.kind == "study":
				note("Insight recorded  /  "+key)
			else:
				archive.append(Plan.ARCHIVE[int(key)])
				note(archive.back())
			advance()
		"strip":
			if sections == 0:
				note("Four drive cores recovered. One nameplate remains.")
				plate = "recovered"
				advance()
		"fleet":
			if not ready() or workers.size() >= cap():
				return
			times += dt
			if times >= 3:
				debit()
				new_worker(100+total_fabricated, nodes.Works)
				total_fabricated += 1
				times = 0.0
				if key == "First" or workers.size() == MAX_CREW:
					note("ACD-005  /  It asked for work. I never taught it to ask." if key == "First" else "Five crews ready. Fifty active transponders.")
					advance()
		"fit":
			var s: Dictionary = sisters[handoffs]
			var dock: Vector2 = nodes.Yard + Vector2((handoffs-1.5)*74,30)
			s.p = s.p.move_toward(dock,dt*170)
			if s.p != dock:
				return
			s.state = "fitting"
			times += dt
			s.fit = mini(6,int(times/3.0))
			if s.fit == 6 and s.crew.size() == 10:
				s.state = "ready"
				note("%s  /  Ten aboard. You have %s, %s." % [s.name,Plan.ROLES[handoffs].to_lower(),g.name_text])
				handoffs += 1
				advance()
		"launch":
			flight += dt
			for i in 4:
				var s: Dictionary = sisters[i]
				var age := flight-i*5.0
				if age < 0 or s.state == "gone":
					continue
				if s.state == "ready":
					note(s.name+"  /  "+["Keep a light on.","I made you a copy of the sky.","I will listen on the old frequency.","See you when we find them."][i])
				s.state = "leaving"
				s.p += Vector2.from_angle(bearing(s.cone))*dt*(25+age*age*10)
				if age >= 12:
					s.state = "gone"
			if flight >= 27.1:
				note("Four departures confirmed. Beacon transmitting. I will be here.")
				advance()

func bearing(i: int) -> float:
	return -PI*0.5 + TAU*i/5.0

func finish_site(g) -> void:
	var key: String = current().key
	nodes[key] = target_site
	if key in ["Works","Works II"]:
		machines.append({"part":-1,"last":-1,"time":0.0})
		if key == "Works":
			metal += STARTER
	if key == "Core":
		kits = 3
	if key == "Memorial":
		plate = "mounted"
	if key in ["Array","Relay I","Relay II"]:
		var original: Vector2 = g.player
		g.player = target_site
		g.chart_position()
		g.player = original
	note(key+"  /  Anchored and connected.")
	advance()

func route(w: Dictionary, kind: String, src: Vector2, dst: Vector2, cargo: Vector3i, loaded := false) -> void:
	w.kind = kind
	w.via = []
	if kind in ["fuel","freight"]:
		w.via = [nodes["Relay II"],nodes["Relay I"]]
	w.src = src
	w.dst = dst
	w.cargo = cargo
	w.stage = 1 if loaded else 0
	w.wait = 0.0
	w.clock = 0.0

func tick_workers(g, dt: float) -> void:
	for w in workers:
		if w.berth >= 0:
			continue
		if w.kind.is_empty():
			w.wait -= dt
			if w.wait > 0:
				continue
			dispatch(g,w)
			if w.kind.is_empty():
				w.wait = 0.8
				continue
		var dest: Vector2 = w.src if w.stage == 0 else w.dst
		if w.stage==1 and not w.via.is_empty():
			dest = w.via[0]
			if w.p.distance_to(dest)<=3:
				w.via.pop_front()
				continue
		if w.p.distance_to(dest) > 3:
			w.clock += dt
			var v := Motion.next_velocity(w.p,w.v,dest,dt,w.clock,w.id*1.17,195.0,110.0)
			w.v = v
			w.p = dest if v.length()*dt >= w.p.distance_to(dest) else w.p + v*dt
			continue
		w.p = dest
		w.v = Vector2.ZERO
		w.wait += dt
		if w.wait < (3.5 if w.kind in ["build","strip","mine","outer","ice"] else 0.6):
			continue
		w.wait = 0.0
		if w.stage == 0:
			pickup(g,w)
			w.stage = 1
		else:
			deliver(g,w)
			w.kind = ""
			w.cargo = Vector3i.ZERO

func assigned(kind: String) -> int:
	var n := 0
	for worker in workers:
		if worker.kind == kind:
			n += 1
	return n

func dispatch(g, w: Dictionary) -> void:
	var key: String = current().kind
	if project_running and key == "fit" and sisters[handoffs].state == "fitting" and sisters[handoffs].crew.size()+assigned("board") < 10:
		route(w,"board",w.p,sisters[handoffs].p,Vector3i.ZERO,true)
		return
	if not task.is_empty() and not task.assigned:
		task.assigned = true
		route(w,"build",task.src,task.dst,Vector3i.ZERO)
		return
	if project_running and key == "strip" and assigned("strip") < sections:
		var band := sections-assigned("strip")-1
		route(w,"strip",Vector2(440+band*125,540+150*sin(band)),nodes.Yard,Vector3i.ZERO)
		return
	if nodes.has("Outpost") and covered(Plan.OUTER) and outpost_fuel >= 6:
		w.fuel = 6
		outpost_fuel -= 6
		route(w,"fuel",nodes.Outpost,nodes.Store,Vector3i.ZERO)
		return
	if nodes.has("Outpost") and covered(Plan.OUTER) and ice > 0 and assigned("ice") < ceili(ice/6.0):
		route(w,"ice",Plan.OUTER,nodes.Outpost,Vector3i.ZERO)
		return
	# Each dock can have one inbound and one outbound load per material.
	# Reserve at dispatch. Debit the source only at pickup.
	var lanes := ["Iron","Cu","Si"]
	var both := false
	var available := []
	for i in 3:
		if not nodes.has(lanes[i]):
			continue
		if outputs[i] > 0 and metal[i] < housing() and not in_lane("output",i):
			available.append(["output",i])
		if raw[i] > 0 and inputs[i] <= 12 and not in_lane("input",i):
			available.append(["input",i])
	var remote: bool = nodes.has("Outpost") and (outer != Vector3i.ZERO or outpost_bin!=Vector3i.ZERO) and covered(Plan.OUTER)
	var mine_ok: bool = (remote or ore_cursor < 52) and assigned("mine")+assigned("outer") < maxi(1,local_count()/2)
	both = mine_ok and not available.is_empty()
	w.choice = both
	if not available.is_empty() and (not mine_ok or (jobs*37+w.id*17)%100 >= w.skill or raw.x>20 and local_count()<=4):
		var job: Array = available[0]
		var i: int = job[1]
		w.lane = i
		if job[0] == "input":
			route(w,"input",nodes.Intake,nodes[lanes[i]],Vector3i.ZERO)
		else:
			route(w,"output",nodes[lanes[i]],nodes.Store,Vector3i.ZERO)
		return
	if not mine_ok:
		return
	if remote and (jobs%3 != 0 or ore_cursor >= 52):
		if outpost_bin!=Vector3i.ZERO:
			var cargo := Vector3i.ZERO
			for i in 3:
				cargo[i] = mini(outpost_bin[i],3-cargo.x-cargo.y-cargo.z)
			outpost_bin -= cargo
			route(w,"freight",nodes.Outpost,nodes.Intake,cargo)
		elif assigned("outer")<3:
			route(w,"outer",Plan.OUTER,nodes.Outpost,Vector3i.ZERO)
		return
	while ore_cursor < 52 and g.rock_remaining(ore_cursor) <= 0:
		ore_cursor += 1
	if ore_cursor < 52:
		w.rock = ore_cursor
		route(w,"mine",g.mining_surface(ore_cursor),nodes.Intake,Vector3i.ZERO)

func in_lane(kind: String, i: int) -> bool:
	for w in workers:
		if w.kind == kind and w.get("lane",0) == i:
			return true
	return false

func pickup(g,w: Dictionary) -> void:
	match w.kind:
		"input":
			var i: int = w.lane
			var n := mini(3,raw[i])
			raw[i] -= n
			w.cargo[i] = n
		"output":
			var i: int = w.lane
			var n := mini(3,mini(outputs[i],housing()-metal[i]))
			outputs[i] -= n
			w.cargo[i] = n
		"mine":
			var minerals: Dictionary = g.extract_rock(w.rock,3)
			w.cargo = Vector3i(minerals.Fe,minerals.Cu,minerals.Si)
			ledger += w.cargo
		"outer":
			var i := 0
			if outer.y > 0 and raw.y + metal.y + outpost_bin.y < raw.x+metal.x + outpost_bin.x:
				i = 1
			if outer.z > 0 and raw.z + metal.z + outpost_bin.z < raw[i]+metal[i]+outpost_bin[i]:
				i = 2
			while outer[i] == 0 and outer != Vector3i.ZERO:
				i = (i+1)%3
			w.cargo[i] = mini(3,outer[i])
			outer -= w.cargo
			ledger += w.cargo
		"ice":
			w.fuel = mini(6,ice)
			ice -= w.fuel

func deliver(g,w: Dictionary) -> void:
	jobs += 1
	match w.kind:
		"mine","outer","input","output","freight":
			var mining: bool = w.kind in ["mine","outer"]
			if w.kind == "outer":
				outpost_bin += w.cargo
				mining_runs += 1
			elif w.kind == "mine" or w.kind == "freight":
				raw += w.cargo
				if w.kind == "freight":
					cargo_transfers += 1
			elif w.kind == "input":
				inputs += w.cargo
			else:
				metal += w.cargo
			if w.cargo != Vector3i.ZERO:
				w["mine" if mining else "haul"] += 1
				if w.get("choice",false):
					w.skill = clampi(w.skill + (1 if mining else -1),10,90)
				if training.is_empty() and absi(w.skill-50)>=25:
					training = "Worker %03d prefers %s." % [w.id,"mining" if w.skill>50 else "hauling"]
					note(training)
				register_lane(w)
		"ice":
			outpost_fuel += w.fuel
			w.fuel = 0
		"fuel":
			fuel += w.fuel
			ice_delivered += w.fuel
			w.fuel = 0
		"build":
			finish_site(g)
		"strip":
			sections -= 1
			extra_plates += 5
			if sections%4 == 0:
				cores += 1
		"board":
			w.berth = handoffs
			sisters[handoffs].crew.append(w.id)

func register_lane(w: Dictionary) -> void:
	var k := "%d/%d/%d/%d" % [w.src.x/100,w.src.y/100,w.dst.x/100,w.dst.y/100]
	if not traffic.has(k):
		traffic[k] = {"src":w.src,"dst":w.dst,"uses":0,"level":0}
	var r: Dictionary = traffic[k]
	r.uses += 1
	if r.uses in [3,8,16,32] and extra_plates > 0 and r.src.distance_to(r.dst)<1800:
		r.level += 1
		extra_plates -= 1
		clad += 1
