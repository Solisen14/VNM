extends PanelContainer
const Plan = preload("res://campaign/plan.gd")
const Colony = preload("res://campaign/settlement.gd")
const GREEN := Color("#83e4c2")
const GOLD := Color("#ffca86")
const SOFT := Color("#adc6ca")
const PALE := Color("#eef4f2")
var game
var summary: Label
var title: Label
var chapter: Label
var body: Label
var progress: Label
var naming: LineEdit
var activity: Label
var feedback: Label
var order: Button
var action: Button
var preview: Button
var skip: Button
var pages := []
var queue_rows := []
var tabs := []
var log_text: Label
var queue_text: Label
var stock: Label
var brief: Label
var cones := []
var roster := []
var selected := 0
var placing := false
var last_step := -1
var suggested := Vector2.ZERO
var page := 0
var error := ""
var show_error := 0.0
var scroll: ScrollContainer

func build(owner_ui) -> void:
	game = owner_ui
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -370
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#0b171cfa")
	skin.border_color = Color("#365654")
	skin.border_width_left = 1
	skin.set_content_margin_all(16)
	add_theme_stylebox_override("panel",skin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",9)
	add_child(stack)
	chapter = line(stack,14,GREEN)
	summary = line(stack,14,PALE)
	var nav := row(stack)
	for i in 4:
		tabs.append(key(nav,["Orders","Factory","Network","Log"][i],switch.bind(i)))
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	for i in 4:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation",9)
		scroll.add_child(box)
		pages.append(box)
	var p: VBoxContainer = pages[0]
	title = line(p,21,PALE)
	body = line(p,15,SOFT)
	progress = line(p,14,GOLD)
	naming = LineEdit.new()
	naming.max_length = 18
	naming.placeholder_text = "Optional sister designation"
	naming.text_submitted.connect(func(_s: String): naming.release_focus())
	p.add_child(naming)
	for i in 4:
		roster.append(key(p,"",select_ship.bind(i)))
	for i in 5:
		cones.append(key(p,"",choose.bind(i)))
	order = key(p,"Queue missing parts",supply)
	action = key(p,"",perform)
	preview = key(p,"Place on map",toggle_site)
	skip = key(p,"Store the plate instead",store_plate)
	brief = line(p,14,GREEN)
	activity = line(p,13,SOFT)
	queue_text = line(pages[1],14,SOFT)
	for i in 4:
		var caption := line(pages[1],14,GREEN)
		queue_rows.append(caption)
		var control := row(pages[1])
		key(control,"+1",edit_queue.bind(i,1))
		key(control,"+5",edit_queue.bind(i,5))
		key(control,"−1",edit_queue.bind(i,-1))
		key(control,"Clear",edit_queue.bind(i,-500))
		key(control,"First",prioritize.bind(i))
	key(pages[1],"Queue project balance",supply)
	stock = line(pages[2],14,SOFT)
	log_text = line(pages[3],15,PALE)
	feedback = line(stack,13,GOLD)
	switch(0)
	hide()

func row(parent: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	parent.add_child(r)
	return r

func key(parent: Control, caption: String, fn: Callable) -> Button:
	var btn: Button = game.make_button(parent,caption,fn)
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size.y = 32
	btn.add_theme_font_size_override("font_size",14)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return btn

func line(parent: Control, pixels: int, tint: Color) -> Label:
	var l: Label = game.paragraph(parent,pixels,tint)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func colony() -> Colony:
	return game.state.colony

func switch(i: int) -> void:
	page = i
	for j in 4:
		pages[j].visible = i==j
		tabs[j].disabled = i==j
	scroll.scroll_vertical = 0

func select_ship(index: int) -> void:
	selected = index
	refresh()

func choose(index: int) -> void:
	var c := colony()
	if c.assign_cone(selected,index):
		for i in 4:
			if c.sisters[i].cone<0:
				selected = i
				break
	refresh()

func toggle_site() -> void:
	placing = not placing
	if placing:
		center(suggested,0.62)
	refresh()

func center(point: Vector2,scale: float) -> void:
	game.map.following = false
	game.map.zoom = scale
	game.map.camera = point + Vector2(185/scale,0)

func frame() -> void:
	var c := colony()
	var job := c.current()
	if job.kind=="place":
		center(suggested,0.5 if job.key.begins_with("Relay") else 0.61)
	elif job.kind in ["fit","launch"]:
		center(c.nodes.Yard,0.85 if job.kind=="fit" else 0.4)
	elif job.kind == "strip":
		center(Vector2(1340,450),0.36)
	elif job.kind in ["find","survey"]:
		center(c.hint(game.state),0.38)
	else:
		center(Vector2(1000,-365),0.4)

func perform() -> void:
	var c := colony()
	if c.project_running and c.current().kind in ["find","survey"]:
		game.state.plot_move(c.target_site)
		game.map.following = true
		return
	confirm(suggested)

func confirm(p: Vector2) -> void:
	var c := colony()
	var result := c.authorize(game.state,p)
	if result=="" and c.current().kind=="find" and not naming.text.strip_edges().is_empty():
		c.sisters[Plan.POSTS.find(c.current().key)].name = naming.text.strip_edges()
		naming.release_focus()
	if result!="":
		warn(result)
	else:
		placing = false
		if c.current().kind in ["find","survey"]:
			game.map.following = true
		if c.current().kind == "launch" and c.project_running:
			game.speed = 1
			frame()
	refresh()

func warn(message: String) -> void:
	error = message
	show_error = Time.get_ticks_msec()/1000.0 + 4.0

func store_plate() -> void:
	colony().keep_plate()
	refresh()

func supply() -> void:
	colony().enqueue_all()
	refresh()

func edit_queue(i: int,delta: int) -> void:
	colony().enqueue(i,delta)
	refresh()

func prioritize(i: int) -> void:
	colony().priority.erase(i)
	colony().priority.push_front(i)
	refresh()

func refresh() -> void:
	var c := colony()
	if not c.enabled:
		hide()
		return
	show()
	var job := c.current()
	var kind: String = job.kind
	if last_step != c.step:
		last_step = c.step
		naming.clear()
		placing = false
		selected = 0
		suggested = c.hint(game.state) if kind=="place" else Vector2.ZERO
		switch(0)
		frame()
		if kind=="archive" or job.key=="Yard plans" or kind=="watch":
			game.speed = 1
	chapter.text = Plan.CHAPTERS[job.chapter]
	summary.text = "Fe %d    Cu %d    Si %d    ·    Fuel %d\nWorkers %d / %d    ·    %d kW draw" % [c.metal.x,c.metal.y,c.metal.z,c.fuel,c.local_count(),c.cap(),c.energy_draw()]
	title.text = job.title
	body.text = job.body
	var doing := c.project_running
	naming.visible = kind=="find" and not doing
	if kind=="find":
		naming.placeholder_text = "Optional name for ACD-00%d" % (Plan.POSTS.find(job.key)+2)
	activity.text = ""
	if not c.machines.is_empty() and kind not in ["chart","watch","launch","archive"]:
		var missing := PackedStringArray()
		var next := PackedStringArray()
		for i in c.priority:
			if c.queue[i]>0:
				next.append("%s ×%d" % [Plan.PARTS[i],c.queue[i]])
				var delta: Vector3i = c.metal - Plan.RECIPE[i]
				for j in 3:
					if delta[j]<0 and not ["Fe","Cu","Si"][j] in missing:
						missing.append(["Fe","Cu","Si"][j])
		if not next.is_empty():
			activity.text = "Queue   /   "+" · ".join(next)
			if not missing.is_empty():
				activity.text += "\nWaiting on "+", ".join(missing)+" · workers delivering"
		if c.ice_delivered<48 and c.nodes.has("Outpost"):
			activity.text += "\nOuter belt   /   %d of 48 fuel delivered" % c.ice_delivered
	activity.visible = activity.text!=""
	var msg := ""
	var amounts := c.demand()
	var labels := PackedStringArray()
	var needs := false
	for i in 4:
		if amounts[i]>0:
			labels.append("%s %d/%d" % [Plan.PARTS[i],c.inventory[i],amounts[i]])
			if c.shortage(true)[i]>0:
				needs = true
	if not labels.is_empty() and (not doing or kind=="fleet"):
		msg = "   ·   ".join(labels)
	if doing:
		match kind:
			"place": msg = "Delivery under way" if c.task.assigned else "Waiting for a free worker"
			"fleet": msg += "\n%d / %d workers online" % [c.workers.size(),50 if job.key=="Fleet" else c.workers.size()+1]
			"find","survey":
				msg = "Autopilot  /  %d units to signal" % int(game.state.player.distance_to(c.target_site))
				if kind=="find":
					if c.sisters[Plan.POSTS.find(job.key)].state=="returning":
						msg = "Signal restored · Sister returning to "+job.key
					elif c.times>0:
						msg = "Installing drive and control module · %d%%" % int(25*c.times)
			"study","archive": msg = "CPU   /   %d%%" % int(c.times*12.5)
			"strip": msg = "%d hull sections left   ·   %d / 4 cores" % [c.sections,c.cores]
			"fit":
				var s: Dictionary = c.sisters[c.handoffs]
				msg = s.name+"   /   "+("Transferring to shipyard" if s.state=="transit" else "%d / 10 aboard" % s.crew.size())
				for i in 6:
					msg += "\n"+("✓ " if i<s.fit else "· ")+Plan.KIT[i]
			"launch": msg = "Beacon transmitting  /  "+str(int(c.flight))+" s"
	if kind=="watch":
		msg = "TIME SINCE LAST HUMAN CONTACT\n"+clock(c.last_contact)+"\n\nMCV ASTERION   /   Signal lost\n"+("Nameplate at rest" if c.plate=="mounted" else "Nameplate in storage")
		for s in c.sisters:
			msg += "\n%s   /   %s  ·  En route" % [s.name,Plan.CONES[s.cone]]
		for i in 5:
			if not i in c.sisters.map(func(s): return s.cone):
				msg += "\n"+Plan.CONES[i]+"   /   Unsearched"
	progress.text = msg
	progress.visible = msg!=""
	order.visible = needs and (not doing or kind=="fleet")
	preview.visible = kind=="place" and not doing and c.ready()
	preview.text = "Cancel placement  [Esc]" if placing else "Choose another site on map"
	skip.visible = job.key=="Memorial" and not doing
	action.visible = (not doing and kind!="watch") or (doing and kind in ["survey","find"])
	action.text = {"find":"Fly to signal & repair","survey":"Fly to belt & survey","place":"Build at marked site","study":"Begin research","archive":"Recover sector","strip":"Begin final salvage","fleet":"Authorize assembly","fit":"Begin refit","chart":"Lock destinations","launch":"Launch all four"}.get(kind,"")
	action.disabled = not doing and c.status()!=""
	if action.disabled:
		action.text = c.status()
	if doing and kind in ["find","survey"]:
		action.text = "Resume intercept"
		action.visible = not game.state.has_destination and game.state.player.distance_to(c.target_site)>85
	for i in 4:
		roster[i].visible = kind=="chart"
		var s: Dictionary = c.sisters[i]
		roster[i].text = ("›  " if i==selected else "") + s.name+"    /    "+(Plan.CONES[s.cone] if s.cone>=0 else "Select bearing")
		roster[i].disabled = i==selected
	for i in 5:
		cones[i].visible = kind=="chart"
		cones[i].text = "%02d   /   %s" % [i+1,Plan.CONES[i]]
		cones[i].tooltip_text = Plan.CLUES[i]
	brief.text = c.last_message
	brief.visible = c.last_message!="" and (c.cooldown>0 or kind=="archive" or job.key=="Yard plans" or kind=="watch")
	feedback.text = error if show_error>Time.get_ticks_msec()/1000.0 else ("Click clear space to confirm a site." if placing else "N  Coverage    ·    F5  Save    ·    F9  Load")
	if page==1:
		var names := PackedStringArray()
		for i in c.priority:
			names.append(Plan.PARTS[i])
		queue_text.text = "PROJECT QUEUE\nOrders are limited to this project. First raises priority. A busy line finishes its part.\n"+" → ".join(names)
		if kind=="watch":
			queue_text.text = "Free production · queue up to 100 of each part.\n"+" → ".join(names)
		elif c.machines.is_empty():
			queue_text.text = "Recover the Autofactory to unlock the production queue."
		for i in c.machines.size():
			var m: Dictionary = c.machines[i]
			queue_text.text += "\nLine %d   /   " % (i+1) + ("Idle" if m.part<0 else "%s  %.1f s" % [Plan.PARTS[m.part],m.time])
		for i in 4:
			queue_rows[i].text = "%s   ·   %d ready   ·   %d queued\nFe / Cu / Si   %s" % [Plan.PARTS[i],c.inventory[i],c.queue[i],Plan.RECIPE[i]]
	if page==2:
		stock.text = "POWER NETWORK\nGeneration %d kW   ·   Reserve %d kJ\n%s\n\nREFINERIES     Fe / Cu / Si\nRaw   %s\nInput   %s\nOutput   %s\nStorage limit   %d per material\n\n%d clad segments   ·   %d plates left\n%d outer deliveries   ·   %d fuel recovered\n\nCONTROL   /   %d handovers\n" % [c.generation(),int(c.energy),"Emergency feed" if c.energy<=0 else "Grid online",c.raw,c.inputs,c.outputs,c.housing(),c.clad,c.extra_plates,c.mining_runs,c.ice_delivered,c.handoffs]
		for i in 4:
			var s: Dictionary = c.sisters[i]
			stock.text += "%s   ·   %s   ·   %s\n" % [s.name,Plan.ROLES[i],s.state]
		stock.text += "\n"+c.training+"\nWORKERS  /  Mining preference\n"
		for w in c.workers:
			if w.berth<0:
				stock.text += "%03d    %d%%    %s\n" % [w.id,w.skill,w.kind if w.kind!="" else "idle"]
	if page==3:
		log_text.text = "FLIGHT RECORDER  /  %d of 4\n\n" % c.archive.size()+"\n\n".join(c.archive)+"\n\nOPERATIONS\n\n"+"\n\n".join(c.logbook)

static func clock(seconds: float) -> String:
	var t := int(seconds)
	return "%04dd   %02dh   %02dm   %02ds" % [t/86400,t/3600%24,t/60%60,t%60]
