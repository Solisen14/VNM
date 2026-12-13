extends SceneTree
const State = preload("res://reboot_state.gd")
const Save = preload("res://campaign/checkpoint.gd")
const Plan = preload("res://campaign/plan.gd")
const Slot = "user://last-watch-qa.save"
var g := State.new()

func until(test: Callable, frames:=60000) -> void:
	for i in frames:
		if test.call():
			return
		g.tick(1.0/30,0,0)
	fail("timeout: %s %s %s %s" % [g.phase,g.notice,g.player,g.work_action])

func fail(s: String) -> void:
	printerr("FAILED: ",s)
	quit(1)
	assert(false,s)

func use(id: String) -> void:
	if g.command_for(id)=="":
		fail("unavailable: "+id+" "+g.interaction_hint(id))
	g.issue(id)
	until(func(): return g.pending_contact.is_empty() and g.work_action.is_empty() and not g.has_destination)

func fly(p: Vector2) -> void:
	g.plot_move(p)
	until(func(): return not g.has_destination)

func reload_game() -> void:
	var before := Save.snapshot(g)
	assert(Save.save(g,Slot))
	g = Save.read(Slot)
	assert(g != null and Save.snapshot(g) == before)

func campaign() -> void:
	until(func(): return g.phase == State.Phase.SAFE_MODE)
	assert(g.begin("HAL"))
	g.mark_zoom(1,0.8)
	g.mark_zoom(0.8,1)
	until(func(): return g.phase == State.Phase.FLIGHT)
	g.tick(0.1,1,1)
	g.tick(0.1,0,-1)
	until(func(): return g.phase == State.Phase.WAYFINDING)
	fly(Vector2(170,230))
	until(func(): return g.phase == State.Phase.CONTACTS)
	for contact in State.PRIMARY:
		use(contact)
	for contact in ["ore","parts_a","parts_b","miner"]:
		use(contact)
	fly(Vector2(855,15))
	until(func(): return g.salvage_insight_ready)
	g.unlock_salvage()
	var count := 1 if "--minimal" in OS.get_cmdline_user_args() else 3
	for i in count:
		until(func(): return g.can_collect_repair_supplies())
		use("stockpile")
		use(State.SALVAGE_CONTACTS[i])
	until(func(): return g.refinery_exposed)
	assert(g.begin_refinery_recovery())
	var site := Vector2(1541,-219)
	fly(site)
	assert(g.place_refinery(site))
	until(func(): return g.refinery_phase == State.RefineryPhase.PLACED)
	reload_game()
	var ind := g.industry
	for source in ["ore_sorter","coolant_pump","distribution_trunk","docking_avionics"]:
		for i in 4:
			use(source)
		match source:
			"ore_sorter":
				use("refinery")
				use("refinery")
				for i in 3:
					use("reactor_bay")
				var reactor := Vector2(1815,-221)
				fly(reactor)
				assert(ind.place_reactor(g,reactor).is_empty())
				until(func(): return ind.stage == ind.Stage.REACTOR_RESTORE)
			"coolant_pump":
				use("reactor")
				use("reactor")
			"distribution_trunk":
				use("reactor")
				var bend := Vector2(1678,-274)
				fly(bend)
				assert(ind.install_cable(g,bend).is_empty())
				until(func(): return ind.stage==ind.Stage.SEARCH)
				fly(ind.RICH_FIELD)
				fly(ind.FOUNDER_SITE)
				use("controller_2")
			"docking_avionics":
				use("controller_2")
				use("controller_2")
				assert(ind.send_founder_to_refinery("Ada"))
	fly(site)
	until(func(): return ind.production.first_ingot)
	use("sensor_array")
	fly(site)
	until(func(): return ind.production.storage_insight)
	use("stockpile")
	var platform := Vector2(1345,-510)
	fly(platform)
	assert(ind.production.place_platform(g,platform)=="")
	until(func(): return g.colony.available(g))
	print("First iron checkpoint reached via flight controls at ",g.colony.last_contact)
	if "--sample" in OS.get_cmdline_user_args():
		assert(Save.save(g, Save.SAMPLE))

func _initialize() -> void:
	if "--late" in OS.get_cmdline_user_args():
		g = Save.read(Save.SAMPLE)
	else:
		campaign()
	assert(g.colony.start(g))
	assert(not g.colony.start(g))
	var c := g.colony
	var test_native := "--native" in OS.get_cmdline_user_args()
	if test_native:
		c.energy = 0.0
		c.priority = [3,2,1,0]
	while c.current().kind != "watch":
		var n := c.step
		var job := c.current()
		print("t=",int(c.elapsed)," ",job.title," ",c.metal," workers ",c.workers.size())
		if job.kind=="chart":
			assert(c.authorize(g)!="")
			for i in 4:
				assert(c.assign_cone(i,i+1))
			assert(c.assign_cone(0,2) and c.sisters[1].cone==1)
		if job.key=="Memorial" and "--minimal" in OS.get_cmdline_user_args():
			c.keep_plate()
			continue
		if job.kind=="place":
			assert(c.authorize(g,c.nodes.Iron)!="")
		c.enqueue_all()
		var p := c.hint(g) if job.kind=="place" else Vector2.ZERO
		if test_native and job.kind=="place":
			for offset in [Vector2(-180,90),Vector2(220,-320),Vector2(-90,-160)]:
				if c.placement_error(g,p+offset).is_empty():
					p+=offset
					break
		for f in 240000:
			if n!=c.step:
				break
			if f==210 and job.key in ["Fleet","Array","Core","Hull","Launch"]:
				reload_game()
				c = g.colony
			if not c.project_running and c.status()=="":
				var error := c.authorize(g,p)
				if error!="":
					fail(error)
			g.tick(1.0/60 if test_native else 1.0/15,0,0)
			if f%60==0:
				assert(c.balance()==c.ledger)
				assert(c.fuel_balance()==48)
			if f==239999:
				print("Blocked ",c.status(), c.inventory,c.queue,c.raw,c.inputs,c.outputs,c.metal, c.workers[0],c.fuel,c.ice,c.sections,c.sisters,c.task,c.times)
				fail(job.title)
	assert(c.sections==0 and c.cores==0 and c.fuel==0 and c.mapped() and c.ice_delivered==48)
	assert(c.cap()==10 and c.local_count()==10 and c.workers.size()==50 and c.handoffs==4)
	assert(c.archive.size()==4 and c.mining_runs>0 and c.cargo_transfers>0 and c.clad>0)
	for s in c.sisters:
		assert(s.state=="gone" and s.crew.size()==10 and s.fit==6)
	assert(c.balance()==c.ledger)
	fly(Vector2(0,0))
	reload_game()
	print("PASS: Asterion recall to four departures in ",int(g.colony.last_contact)," s. Remaining Fe/Cu/Si ",g.colony.metal)
	quit()
