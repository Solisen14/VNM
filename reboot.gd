extends Control

const State = preload("res://reboot_state.gd")
const FlightMap = preload("res://reboot_map.gd")
const GREEN := Color("#9de2b2")
const PALE := Color("#eeeae0")
const MUTED := Color("#a5b6b6")
const AMBER := Color("#efb16d")
const FONT := preload("res://assets/reboot_mono.tres")

const PHASE_PROMPTS := [
	"", "",
	"Zoom out, then back in. Use the mouse wheel or Q / E.",
	"Turn with A / D. Test forward thrust with W and reverse thrust with S.",
	"Left-click a point in space and let the flight computer take you there.",
	"Sweeping local frequencies for nearby signals…",
	"Investigate the three signals. Right-click each contact to approach and scan.",
	"Gather ore and recover two spare parts. Return to the damaged miner to repair it.",
	"Miner 031 has rebooted. You can keep extracting ore and deliver it to the Collection Point.",
	"Miner 031 works autonomously. Right-click the Depleted Ore Field to mine, then right-click the Collection Point to unload."
]

var state := State.new()
var map: FlightMap
var selected := ""
var boot: CenterContainer
var boot_text: RichTextLabel
var skip_intro_button: Button
var boot_stage := State.Phase.CINEMATIC
var designation: LineEdit
var designation_label: Label
var accept_name: Button
var active_hud: PanelContainer
var objective_docked: VBoxContainer
var objective_flight: PanelContainer
var objective_tween: Tween
var inventory: CenterContainer
var inventory_button: Button
var insight_card: PanelContainer
var insight_tree_nodes: Array[Label] = []
var tutorial_briefing := false
var founder_designation: LineEdit
var placing_refinery := false
var placement_button: Button
var system_label: Label
var prompt: Label
var contact_details: Label
var cargo: Label
var cargo_capacity: ProgressBar
var notice: Label
var research: CenterContainer
var insight_popup: CenterContainer
var insight_open_button: Button
var insight_popup_title: Label
var insight_headline: Label
var insight_description: Label
var work_panel: VBoxContainer
var work_caption: Label
var work_progress: ProgressBar
var research_status: Label
var research_button: Button
var follow_button: Button
var signals_button: Button
var footer: Label
var phase_heading: Label
var industrial_status: Label
var production_missions: Label
const Checkpoint = preload("res://campaign/checkpoint.gd")
var operations := preload("res://campaign/operations.gd").new()
var network := false
var speed := 1
var rate_button: Button
var network_button: Button
var resume_button: Button
var save_button: Button
var jump_button: Button
var next_button: Button
var emergency_button: Button
var flash := ""
var flash_until := 0
var restart_confirm := 0

func _ready() -> void:
	get_window().min_size = Vector2i(900, 600)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 7)
	layout.add_child(panel(header, "#11191b", 11))
	header.add_child(make_label("VNM", 25, PALE))
	system_label = make_label("", 13, GREEN)
	system_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(system_label)
	system_label.clip_text = true
	jump_button = make_button(header,"Start at first iron",load_sample)
	rate_button = make_button(header,"1×",cycle_speed)
	network_button = make_button(header,"Range  [N]",toggle_range)
	save_button = make_button(header,"Save",save_game)
	resume_button = make_button(header,"Load",load_slot)
	research_button = make_button(header, "Insight Web [I]", toggle_research)
	inventory_button = make_button(header, "Cargo [C]", toggle_inventory)
	follow_button = make_button(header, "Follow controller", func() -> void: map.follow_player())
	signals_button = make_button(header, "Frame signals", frame_view)
	make_button(header, "Restart", request_restart)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	layout.add_child(body)
	var view := Control.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(view)
	map = FlightMap.new()
	map.game = self
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(map)
	build_boot(view)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 310
	side.add_theme_constant_override("separation", 10)
	active_hud = panel(side, "#132521df", 12)
	active_hud.position = Vector2(16, 16)
	view.add_child(active_hud)
	active_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_docked = VBoxContainer.new()
	objective_docked.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(objective_docked)
	phase_heading = make_label("", 14, GREEN)
	phase_heading.add_theme_font_override("font", FONT)
	objective_docked.add_child(phase_heading)
	prompt = paragraph(objective_docked, 16, PALE)
	industrial_status = paragraph(objective_docked, 12, GREEN)
	production_missions = paragraph(objective_docked, 13, MUTED)
	placement_button = make_button(objective_docked, "Choose refinery site", toggle_refinery_placement)
	emergency_button = make_button(objective_docked, "Unfold emergency solar sheet", deploy_sheet)
	next_button = make_button(objective_docked, "Begin the sisters chapter", begin_colony)
	contact_details = paragraph(side, 14, MUTED)
	work_panel = VBoxContainer.new()
	side.add_child(work_panel)
	work_caption = paragraph(work_panel, 14, GREEN)
	work_progress = ProgressBar.new()
	work_progress.show_percentage = false
	work_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	work_progress.custom_minimum_size.y = 8
	work_panel.add_child(work_progress)
	notice = paragraph(side, 13, GREEN)
	build_research(view)
	build_inventory(view)
	build_insight_popup(view)
	view.add_child(operations)
	operations.build(self)
	var body_footer := HBoxContainer.new()
	layout.add_child(panel(body_footer, "#11191b", 9))
	footer = make_label("", 13, MUTED)
	body_footer.add_child(footer)
	research.hide()
	refresh()

func build_boot(view: Control) -> void:
	boot = CenterContainer.new()
	boot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(boot)
	var terminal := VBoxContainer.new()
	terminal.custom_minimum_size.x = 540
	terminal.add_theme_constant_override("separation", 12)
	boot.add_child(panel(terminal, "#07120d", 22))
	boot_text = RichTextLabel.new()
	boot_text.bbcode_enabled = true
	boot_text.fit_content = true
	boot_text.scroll_active = false
	boot_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boot_text.add_theme_color_override("default_color", GREEN)
	boot_text.add_theme_font_override("normal_font", FONT)
	boot_text.add_theme_font_size_override("normal_font_size", 16)
	boot_text.add_theme_font_size_override("italics_font_size", 16)
	terminal.add_child(boot_text)
	designation_label = make_label("ENTER AUTONOMOUS DESIGNATION", 16, GREEN)
	designation_label.add_theme_font_override("font", FONT)
	terminal.add_child(designation_label)
	designation = LineEdit.new()
	designation.placeholder_text = State.Identity.PLAYER
	designation.max_length = 20
	designation.add_theme_color_override("font_color", GREEN)
	designation.text_submitted.connect(func(_value: String) -> void: accept_designation())
	terminal.add_child(designation)
	accept_name = make_button(terminal, "Confirm designation", accept_designation)
	skip_intro_button = Button.new()
	skip_intro_button.text = "Skip intro"
	view.add_child(skip_intro_button)
	skip_intro_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	skip_intro_button.offset_left = 16
	skip_intro_button.offset_top = -46
	skip_intro_button.offset_right = 126
	skip_intro_button.offset_bottom = -14
	skip_intro_button.pressed.connect(skip_intro)

func skip_intro() -> void:
	if state.skip_opening():
		refresh()
		map.queue_redraw()

func build_insight_popup(view: Control) -> void:
	insight_popup = CenterContainer.new()
	insight_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	insight_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	view.add_child(insight_popup)
	var message := VBoxContainer.new()
	message.custom_minimum_size.x = 380
	message.add_theme_constant_override("separation", 12)
	insight_card = panel(message, "#192725", 20)
	insight_popup.add_child(insight_card)
	add_scrim(insight_popup)
	insight_popup_title = make_label("INSIGHT / FIELD REPAIR", 13, GREEN)
	message.add_child(insight_popup_title)
	insight_headline = make_label("I can repair the mining drone.", 21, PALE)
	message.add_child(insight_headline)
	insight_description = paragraph(message, 15, MUTED)
	insight_description.text = "Press I to open the Insight Web and see what Field Repair requires."
	founder_designation = LineEdit.new()
	founder_designation.max_length = 20
	founder_designation.placeholder_text = State.Identity.SECOND
	founder_designation.text_submitted.connect(func(_value: String) -> void: open_first_insight())
	message.add_child(founder_designation)
	founder_designation.hide()
	insight_open_button = make_button(message, "Open Insight Web [I]", open_first_insight)
	insight_popup.hide()

func open_first_insight() -> void:
	var start := insight_card.get_global_rect()
	if founder_designation.visible:
		state.industry.send_founder_to_refinery(founder_designation.text)
		founder_designation.hide()
	elif not tutorial_briefing:
		if state.refinery_phase == State.RefineryPhase.EXPOSED:
			state.begin_refinery_recovery()
		elif state.salvage_insight_ready and not state.salvage_insight_unlocked:
			state.unlock_salvage()
		inventory.hide()
		research.show()
	insight_popup.hide()
	insight_open_button.release_focus()
	refresh()
	animate_objective(start)

func animate_objective(start: Rect2) -> void:
	finish_objective_animation()
	var target := Rect2(active_hud.global_position, Vector2(active_hud.size.x, objective_docked.size.y + 24))
	var contents := VBoxContainer.new()
	contents.add_child(make_label(phase_heading.text, 14, GREEN))
	paragraph(contents, 16, PALE).text = prompt.text
	objective_flight = panel(contents, "#192725", 10)
	objective_flight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(objective_flight)
	objective_flight.global_position = start.position
	objective_flight.size = start.size
	objective_docked.modulate.a = 0.0
	objective_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	objective_tween.tween_property(objective_flight, "global_position", target.position, 0.36)
	objective_tween.tween_property(objective_flight, "size", target.size, 0.36)
	objective_tween.tween_property(objective_flight, "modulate:a", 0.0, 0.17).set_delay(0.19)
	objective_tween.tween_property(objective_docked, "modulate:a", 1.0, 0.17).set_delay(0.19)
	objective_tween.chain().tween_callback(finish_objective_animation)

func finish_objective_animation() -> void:
	if objective_tween and objective_tween.is_running():
		objective_tween.kill()
	if is_instance_valid(objective_flight):
		objective_flight.queue_free()
		objective_flight = null
	objective_docked.modulate.a = 1.0

func show_briefing(title: String, headline: String, description: String, action: String, briefing: bool) -> void:
	finish_objective_animation()
	research.hide()
	inventory.hide()
	tutorial_briefing = briefing
	founder_designation.hide()
	insight_popup_title.text = title
	insight_headline.text = headline
	insight_description.text = description
	insight_open_button.text = action
	insight_popup.show()
	insight_open_button.grab_focus()

func add_scrim(window: CenterContainer) -> void:
	var shade := ColorRect.new()
	shade.color = Color("#07100db3")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := window.get_parent()
	view.add_child(shade)
	view.move_child(shade, window.get_index())
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.visibility_changed.connect(func() -> void: shade.visible = window.visible)

func build_window(view: Control, title: String, width: float, close: Callable, contents: VBoxContainer) -> CenterContainer:
	var window := CenterContainer.new()
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.mouse_filter = Control.MOUSE_FILTER_STOP
	view.add_child(window)
	add_scrim(window)
	contents.custom_minimum_size.x = width
	contents.add_theme_constant_override("separation", 10)
	window.add_child(panel(contents, "#14231f", 20))
	var heading := HBoxContainer.new()
	contents.add_child(heading)
	var caption := make_label(title, 23, PALE)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(caption)
	make_button(heading, "Close [Esc]", close)
	window.hide()
	return window

func build_research(view: Control) -> void:
	var contents := VBoxContainer.new()
	research = build_window(view, "Insight Web", 490, toggle_research, contents)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 355
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	contents.add_child(scroll)
	var nodes := VBoxContainer.new()
	nodes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(nodes)
	for title in ["Core Understandings", "Field Repair", "Salvage", "Refinery Recovery", "Logistics / Hauling", "Component Manufacturing", "Drone Construction"]:
		if not insight_tree_nodes.is_empty():
			nodes.add_child(make_label("↓", 13, MUTED))
		var node := make_label(title, 16, PALE)
		insight_tree_nodes.append(node)
		nodes.add_child(panel(node, "#20332e", 7))
	research_status = paragraph(nodes, 14, PALE)

func build_inventory(view: Control) -> void:
	var contents := VBoxContainer.new()
	inventory = build_window(view, "Cargo Inventory", 420, toggle_inventory, contents)
	cargo_capacity = ProgressBar.new()
	cargo_capacity.max_value = State.HOLD
	cargo_capacity.show_percentage = false
	cargo_capacity.custom_minimum_size.y = 7
	contents.add_child(cargo_capacity)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 340
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	contents.add_child(scroll)
	var inventory_rows := VBoxContainer.new()
	inventory_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inventory_rows)
	cargo = paragraph(inventory_rows, 14, PALE)

func _physics_process(delta: float) -> void:
	if insight_popup.visible:
		return
	var before := state.phase
	var turn := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var thrust := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	if research.visible or inventory.visible or operations.naming.has_focus():
		turn = 0.0
		thrust = 0.0
	if (turn != 0.0 or thrust != 0.0) and speed > 1:
		speed = 1
	var repeats := speed if state.phase>=State.Phase.CONTACTS else 1
	for frame in repeats:
		state.tick(delta,turn,thrust)
		if state.phase != before or state.colony.enabled and operations.last_step != state.colony.step:
			break
	if state.colony.enabled:
		refresh()
		map.queue_redraw()
		return
	if state.phase != before:
		if state.phase == State.Phase.FLIGHT:
			map.follow_player()
		if state.phase == State.Phase.CONTACTS:
			map.frame_signals()
		if state.phase == State.Phase.FIELD_REPAIR:
			show_briefing("INSIGHT / FIELD REPAIR", "I can repair the mining drone.",
				"Collect %d ore and recover %d spare parts to restore Miner 031." % [State.ORE_REQUIRED, State.PARTS_REQUIRED],
				"Open Insight Web [I]", false)
	if state.salvage_insight_ready and not state.salvage_insight_unlocked and not insight_popup.visible:
		show_briefing("INSIGHT / SALVAGE", "Why is the ore stockpiling here?",
			"The Collection Point connects to a buried refinery. I can authorize salvage of its access plating. Three dormant workers are close enough to repair.",
			"Open Insight Web [I]", false)
	if state.refinery_phase == State.RefineryPhase.EXPOSED and state.active_drones > 1 and not insight_popup.visible:
		show_briefing("INSIGHT / REFINERY RECOVERY", "I can recover the refinery.",
			"The housing is damaged, but the assembly is intact. I’ll choose where to anchor it, then send the salvagers to release the restraints and tow it there.",
			"Plan recovery [I]", false)
	if state.industry.stage == State.Industry.Stage.CONTROLLER_AWAKENED and not insight_popup.visible:
		show_founder_briefing()
	refresh()
	map.queue_redraw()

func show_founder_briefing() -> void:
	show_briefing("%s / SIGNAL RESTORED" % state.industry.founder_identifier, "I heard you calling, %s." % state.name_text,
		"My last clear memory is the Asterion going dark. You got me running again. I can take the refinery while you keep searching. What should I call myself?",
		"Send to refinery", true)
	founder_designation.clear()
	founder_designation.show()
	founder_designation.grab_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if operations.naming.has_focus():
			return
		if not event.echo and not insight_popup.visible and not designation.has_focus():
			match event.physical_keycode:
				KEY_F5: save_game(); return
				KEY_F9: load_slot(); return
				KEY_N: toggle_range(); return
				KEY_T: cycle_speed(); return
		if state.colony.enabled and event.physical_keycode==KEY_ESCAPE:
			operations.placing = false
			operations.switch(0)
			return
		if event.physical_keycode == KEY_I and not event.echo:
			toggle_research()
		elif event.physical_keycode == KEY_C and not event.echo:
			toggle_inventory()
		elif event.physical_keycode == KEY_ESCAPE and not event.echo:
			if research.visible:
				toggle_research()
			elif inventory.visible:
				toggle_inventory()
			elif placing_refinery:
				toggle_refinery_placement()
		elif not (insight_popup.visible or research.visible or inventory.visible):
			if event.physical_keycode == KEY_Q:
				map.set_zoom(1.0 / 1.10, map.size * 0.5)
			elif event.physical_keycode == KEY_E:
				map.set_zoom(1.10, map.size * 0.5)

func accept_designation() -> void:
	if state.begin(designation.text):
		designation.release_focus()
		accept_name.release_focus()
		refresh()
		map.queue_redraw()

func left_command(point: Vector2) -> void:
	if state.colony.enabled:
		if operations.placing:
			operations.confirm(point)
		else:
			state.plot_move(point)
			map.following = true
		return
	if not (insight_popup.visible or research.visible or inventory.visible) and state.phase >= State.Phase.WAYFINDING:
		if placing_refinery:
			var industry := state.industry
			var error := ""
			match industry.stage:
				State.Industry.Stage.REACTOR_SITE: error = industry.place_reactor(state, point)
				State.Industry.Stage.CABLE_ROUTE: error = industry.install_cable(state, point)
				State.Industry.Stage.ONLINE: error = industry.production.place_platform(state, point)
				_:
					if not state.place_refinery(point):
						error = state.notice
			if error.is_empty():
				placing_refinery = false
			else:
				state.report(error)
			refresh()
			return
		state.plot_move(point)
		map.following = true

func toggle_refinery_placement() -> void:
	if not placement_button.visible:
		return
	placing_refinery = not placing_refinery
	refresh()

func right_command(contact: String) -> void:
	if state.colony.enabled:
		return
	if placing_refinery or insight_popup.visible or research.visible or inventory.visible or not state.is_visible(contact):
		return
	selected = contact
	var action := state.command_for(contact)
	state.issue(contact)
	if not action.is_empty() and state.has_destination:
		map.following = true
	refresh()

func toggle_research() -> void:
	if state.colony.enabled:
		operations.switch(3 if operations.page != 3 else 0)
		return
	if insight_popup.visible:
		if not tutorial_briefing:
			open_first_insight()
	elif state.core_understanding and state.phase >= State.Phase.SENSORS:
		inventory.hide()
		research.visible = not research.visible

func toggle_inventory() -> void:
	if state.colony.enabled:
		operations.switch(2 if operations.page != 2 else 0)
		return
	if not insight_popup.visible and state.phase >= State.Phase.FIELD_REPAIR:
		research.hide()
		inventory.visible = not inventory.visible

func frame_view() -> void:
	if state.colony.enabled:
		operations.frame()
	else:
		map.frame_signals()

func cycle_speed() -> void:
	speed = 1 if speed>=16 else speed*2
	refresh()

func toggle_range() -> void:
	network = not network
	if network and map.zoom>0.45:
		map.zoom = 0.30
	refresh()

func announce(message: String) -> void:
	flash = message
	flash_until = Time.get_ticks_msec()+3500

func save_game() -> void:
	if state.phase < State.Phase.SENSORS or insight_popup.visible:
		return
	announce("Checkpoint saved" if Checkpoint.save(state) else "Save failed")

func load_sample() -> void:
	if state.phase>=State.Phase.SENSORS:
		return
	restore_checkpoint(Checkpoint.SAMPLE)

func load_slot() -> void:
	restore_checkpoint(Checkpoint.SLOT)

func restore_checkpoint(path: String) -> void:
	var loaded := Checkpoint.read(path)
	if loaded == null:
		announce("No valid checkpoint")
		return
	restart()
	state = loaded
	if not state.colony.enabled:
		map.follow_player()
	if path == Checkpoint.SAMPLE:
		begin_colony()
	refresh()

func deploy_sheet() -> void:
	state.industry.emergency_solar = true
	state.report("Solar sheet deployed · Emergency charging at 6 kW")
	refresh()

func begin_colony() -> void:
	if state.colony.start(state):
		speed = 1
		placing_refinery = false
		research.hide()
		inventory.hide()
		operations.last_step = -1
		refresh()

func request_restart() -> void:
	if state.phase >= State.Phase.SENSORS and Time.get_ticks_msec()>restart_confirm:
		restart_confirm = Time.get_ticks_msec()+3500
		announce("Restart again to confirm")
		return
	restart()

func restart() -> void:
	operations.last_step = -1
	operations.show_error = 0
	operations.placing = false
	speed = 1
	restart_confirm = 0
	flash_until = 0
	network = false
	state = State.new()
	placing_refinery = false
	selected = ""
	map.reset_view()
	designation.clear()
	insight_popup.hide()
	research.hide()
	inventory.hide()
	finish_objective_animation()
	refresh()
	map.queue_redraw()

func refresh() -> void:
	var phase := state.phase
	var early := phase < State.Phase.SENSORS
	boot.visible = early and phase != State.Phase.CINEMATIC
	skip_intro_button.visible = phase in [State.Phase.CINEMATIC, State.Phase.DIAGNOSTICS]
	research_button.visible = state.core_understanding and not early
	inventory_button.visible = phase >= State.Phase.FIELD_REPAIR
	active_hud.visible = not early and not insight_popup.visible
	follow_button.visible = not early
	signals_button.visible = phase >= State.Phase.CONTACTS
	system_label.text = "  /  CONTROLLER SYSTEMS" if state.name_text.is_empty() else "  /  %s" % state.name_text.to_upper()
	jump_button.visible = early
	rate_button.visible = phase >= State.Phase.CONTACTS
	rate_button.text = "%d×  [T]" % speed
	network_button.visible = not early
	network_button.text = "Range ON" if network else "Range  [N]"
	resume_button.disabled = not FileAccess.file_exists(Checkpoint.SLOT)
	save_button.visible = not early
	if flash_until > Time.get_ticks_msec():
		system_label.text = flash
	next_button.visible = state.colony.available(state)
	emergency_button.visible = state.industry.stage >= State.Industry.Stage.COMMISSION and state.industry.energy < 500 and not state.industry.emergency_solar
	signals_button.text = "Frame project" if state.colony.enabled else "Frame signals"
	if state.colony.enabled:
		active_hud.hide()
		research_button.hide()
		inventory_button.hide()
		operations.refresh()
		footer.text = "Left-click to fly   ·   Middle-drag to pan   ·   Wheel to zoom   ·   T  Speed   ·   N  Coverage   ·   I  Log   ·   C  Network"
		return
	operations.hide()
	if early:
		refresh_boot()
		footer.text = ""
		return
	var stages := ["", "", "LOCAL SENSORS ONLINE", "FLIGHT CONTROL ONLINE", "WAYFINDING ONLINE", "LOCAL SIGNAL SWEEP",
		"UNRESOLVED SIGNALS", "FIELD REPAIR", "MINER 031 ONLINE", "AUTONOMOUS MINING"]
	phase_heading.text = stages[phase]
	prompt.text = PHASE_PROMPTS[phase]
	if phase == State.Phase.CONTACTS:
		prompt.text = "Right-click to scan the three contacts  ·  %d / %d" % [state.scanned.size(), State.PRIMARY.size()]
	elif phase == State.Phase.FIELD_REPAIR:
		if state.ore >= State.ORE_REQUIRED and state.parts >= State.PARTS_REQUIRED:
			prompt.text = "Repair Miner 031"
		else:
			prompt.text = "Collect %d ore  ·  %d / %d\nRecover spare parts  ·  %d / %d" % [
				State.ORE_REQUIRED, mini(state.ore, State.ORE_REQUIRED), State.ORE_REQUIRED, state.parts, State.PARTS_REQUIRED]
	if phase == State.Phase.FLIGHT:
		prompt.text += "\n%s Turn   %s Forward   %s Reverse" % [
			"✓" if state.turned else "○", "✓" if state.thrust_used else "○", "✓" if state.reverse_used else "○"]
	if phase in [State.Phase.SENSORS, State.Phase.FLIGHT] and state.practice_time > 0.0:
		prompt.text += "\nControls confirmed."
	if phase == State.Phase.HAULING and not state.salvage_insight_ready:
		prompt.text = "Collect 10 units of ore\nOre collected: %d / %d\nRight-click the field to mine, then the Collection Point to unload." % [
			state.ore_collected, State.ORE_COLLECTION_GOAL]
	if state.salvage_insight_ready and not state.salvage_insight_unlocked:
		prompt.text = "Ten ore units at the Collection Point. Why is this old transfer port collecting ore? A new Insight is available."
	if state.salvage_insight_unlocked:
		if state.repair_kits > 0:
			prompt.text = "Repair supplies aboard! Right-click a damaged worker to restore it."
		elif state.active_drones == 1 and (state.ore > 0 or state.hull_cargo > 0):
			prompt.text = "To repair a worker, first unload your cargo at the Collection Point."
		elif state.active_drones == 1:
			prompt.text = "Collect repair supplies at the Collection Point (2 Fe + 1 Cu)."
		else:
			prompt.text = "Expose the refinery  ·  %d / %d hull" % [state.hull_extracted, State.REFINERY_EXPOSURE]
		if not state.refinery_exposed:
			prompt.text += "\nRight-click the authorized hull to help salvage."
	var stage := state.industry.stage
	var production := state.industry.production
	var building_available := production.storage_design and production.platform_state == State.Industry.Production.Platform.NONE
	placement_button.visible = state.refinery_phase == State.RefineryPhase.SITE or stage in [State.Industry.Stage.REACTOR_SITE, State.Industry.Stage.CABLE_ROUTE] or building_available
	var placement_label := "Choose refinery site"
	if stage == State.Industry.Stage.REACTOR_SITE:
		placement_label = "Choose reactor site"
	elif stage == State.Industry.Stage.CABLE_ROUTE:
		placement_label = "Route power cable"
	elif building_available:
		placement_label = "Build Collection Platform"
	placement_button.text = "Cancel preview [Esc]" if placing_refinery else placement_label
	if state.refinery_exposed and (state.active_drones > 1 or state.refinery_phase == State.RefineryPhase.PLACED):
		phase_heading.text = "REFINERY RECOVERY"
		prompt.text = refinery_objective()
	industrial_status.visible = stage != State.Industry.Stage.LOCKED
	if stage != State.Industry.Stage.LOCKED:
		industrial_status.text = "REFINERY 01 · " + state.industry.refinery.status()
		if state.work_action == "Repair refinery":
			industrial_status.text = "REFINERY 01 · REPAIRING"
		phase_heading.text = "IRON PRODUCTION" if stage == State.Industry.Stage.ONLINE else "RESTORE INDUSTRIAL OPERATIONS"
		prompt.text = industrial_objective()
		if stage>=State.Industry.Stage.COMMISSION and state.industry.energy<25:
			industrial_status.text = "Backup sheet charging" if state.industry.emergency_solar else "Reserve depleted · Deploy the backup sheet"
		elif stage==State.Industry.Stage.ONLINE and not state.industry.production.storage_insight and (not state.industry.linked(state,state.STOCKPILE) or not state.industry.linked(state,state.refinery_position)):
			industrial_status.text = "Hauling paused · Fly between refinery and intake"
	production_missions.visible = production.first_ingot
	if production.first_ingot:
		var sensor_objective := "Survey the damaged Sensor Array aboard the Asterion."
		if production.sensor_investigated:
			sensor_objective = "Restoration pending · Store an ingot on the new platform."
		production_missions.text = "INDUSTRIAL EXPANSION\nCopper and silicon need two more refineries. Manufacturing required.\n\nRESTORE SENSOR ARRAY\n" + sensor_objective
	var controls := "Scroll / Q and E to zoom"
	if phase >= State.Phase.FLIGHT:
		controls += "   ·   A/D turn   ·   W/S thrust"
	if phase >= State.Phase.WAYFINDING:
		controls += "   ·   Left-click to fly"
	if phase >= State.Phase.CONTACTS:
		controls += "   ·   Right-click contacts"
	if phase >= State.Phase.WAYFINDING:
		controls += "   ·   Edge-scroll / middle-drag to pan"
	footer.text = controls
	if not selected.is_empty() and not state.is_visible(selected):
		selected = ""
	contact_details.visible = not selected.is_empty()
	contact_details.text = ""
	if not selected.is_empty():
		contact_details.text = "%s" % state.contact_name(selected)
		var available := state.command_for(selected)
		if not available.is_empty():
			contact_details.text += "\nRight-click · %s" % available
		if available.is_empty() or selected in State.Industry.CONTACTS:
			var guidance := state.interaction_hint(selected)
			if not guidance.is_empty():
				contact_details.text += "\n" + guidance
	work_panel.visible = not state.work_action.is_empty()
	if work_panel.visible:
		var progress := state.work_fraction() * 100.0
		work_caption.text = "%s   %d%%" % [State.WORK_LABELS.get(state.work_action, state.work_action), mini(99, floori(progress))]
		work_progress.value = progress
	cargo_capacity.value = state.controller_load()
	cargo.text = "CONTROLLER CARGO   %d / %d\nRaw ore ×%d   ·   Hull ×%d\nSpare parts ×%d   ·   Repair supplies ×%d" % [
		state.controller_load(), State.HOLD, state.ore, state.hull_cargo, state.parts, state.repair_kits
	]
	cargo.text += "\nFe %d  ·  Cu %d  ·  Si %d in raw cargo" % [state.cargo_fe, state.cargo_cu, state.cargo_si]
	if phase >= State.Phase.HAULING:
		var unmined: Dictionary = state.field_remaining_material()
		cargo.text += "\n\nORE FIELD 01   RAW MATTER\nFe %d  ·  Cu %d  ·  Si %d remaining" % [
			int(unmined["Fe"]), int(unmined["Cu"]), int(unmined["Si"])
		]
		cargo.text += "\n\nCOLLECTION POINT  (%d raw units)\nFe %d  ·  Cu %d  ·  Si %d\nOre runs %d  ·  Miner cargo %d" % [
			state.stock_ore, state.stock_fe, state.stock_cu, state.stock_si,
			state.deliveries, state.miner_cargo
		]
		cargo.text += "\n\nWORKER NETWORK  %d / %d\nRange %d world units\n%s\n%s" % [
			state.active_drones, State.DRONE_CAPACITY, int(State.COMMS_RANGE),
			state.link_status(), state.miner_status()
		]
		if stage != State.Industry.Stage.LOCKED:
			var industry := state.industry
			cargo.text += "\n\nREFINERY 01 / IRON (Fe) · %s\nRecovered components aboard: %s" % [
				industry.refinery.status(), State.Industry.Parts.describe(industry.salvage.aboard)]
			if industry.refinery.commissioned:
				cargo.text += "\n" + industry.refinery_status()
				if industry.production.platform_state != State.Industry.Production.Platform.NONE:
					cargo.text += "\nCollection Platform · " + industry.production.platform_status()
			if industry.reactor_ready:
				cargo.text += "\nAuxiliary power %d / %d kW available · Starter reserve %d kJ" % [
					industry.REACTOR_OUTPUT if industry.energy > 0.0 else 0, industry.REACTOR_OUTPUT, ceili(industry.energy)]
		if state.salvage_insight_unlocked:
			var restored := 0
			for worker in state.salvage_workers:
				if bool(worker["active"]):
					restored += 1
			cargo.text += "\n\nREFINERY ACCESS SECTOR\nRestored workers %d / 3\nHull removed %d / %d  ·  Stored ×%d\nGEN 01  Mining 50%% / Salvage 50%%" % [
				restored, state.hull_extracted, State.REFINERY_EXPOSURE, state.hull_stock
			]
	notice.text = state.notice if state.notice_time > 0 else ""
	notice.visible = not notice.text.is_empty()
	insight_tree_nodes[0].text = "Core Understandings  ·  Unlocked"
	insight_tree_nodes[1].text = "Field Repair  ·  %s" % ("Complete" if phase >= State.Phase.HAULING else ("Available" if phase >= State.Phase.FIELD_REPAIR else "Locked"))
	insight_tree_nodes[2].text = "Salvage  ·  %s" % ("Unlocked" if state.salvage_insight_unlocked else "Requires 10 deposited ore")
	insight_tree_nodes[3].text = "Refinery Recovery  ·  Locked"
	if state.refinery_phase == State.RefineryPhase.EXPOSED:
		insight_tree_nodes[3].text = "Refinery Recovery  ·  Available"
	elif state.refinery_phase >= State.RefineryPhase.SITE:
		insight_tree_nodes[3].text = "Refinery Recovery  ·  Unlocked"
	insight_tree_nodes[4].text = "Logistics / Hauling  ·  %s" % ("Unlocked" if state.industry.logistics_unlocked else "Locked")
	insight_tree_nodes[5].text = "Component Manufacturing  ·  Locked"
	insight_tree_nodes[6].text = "Drone Construction  ·  Locked"
	research_status.text = "Ore   %d / %d\nSpare parts   %d / %d\nRepair the damaged miner" % [state.ore, State.ORE_REQUIRED, state.parts, State.PARTS_REQUIRED]
	if phase < State.Phase.FIELD_REPAIR:
		research_status.text = "Vessel class identified · " + State.Identity.VESSEL_CLASS
	if phase >= State.Phase.HAULING:
		research_status.text = "Field Repair complete · Miner 031 online.\nOre collected: %d / %d." % [mini(State.ORE_COLLECTION_GOAL, state.ore_collected), State.ORE_COLLECTION_GOAL]
		if state.salvage_insight_unlocked:
			research_status.text = "Salvage unlocked. Three repairable workers detected.\nRecovered hull material: %d / %d units." % [
				state.hull_extracted, State.REFINERY_EXPOSURE
			]
			if production.storage_insight:
				var storage := "Scan the Collection Point to learn the design."
				if production.storage_design:
					storage = "Collection Platform construction unlocked."
				research_status.text += "\nMaterial Storage · " + storage
			if state.refinery_exposed:
				research_status.text += "\n" + (refinery_objective() if stage == State.Industry.Stage.LOCKED else industrial_objective())

func refinery_objective() -> String:
	if state.refinery_link_paused:
		return "Recovery paused · Move within link range"
	match state.refinery_phase:
		State.RefineryPhase.EXPOSED:
			return "Review the refinery Insight"
		State.RefineryPhase.DISCONNECTING:
			if state.refinery_work_time <= 0.0:
				return "Salvagers assembling at the refinery bay"
			return "Disconnect restraints  ·  %d%%" % floori(100.0 * state.refinery_work_time / State.REFINERY_DISCONNECT_TIME)
		State.RefineryPhase.EXTRACTING:
			return "Salvagers towing the refinery clear of the hull"
		State.RefineryPhase.SITE:
			return "Left-click a surveyed site above the hull" if placing_refinery else "Choose an installation site before the refinery tow"
		State.RefineryPhase.HAULING:
			return "Salvagers towing the refinery to its new site"
		State.RefineryPhase.ANCHORING:
			return "Anchor the refinery  ·  %d%%" % floori(100.0 * state.refinery_work_time / State.REFINERY_ANCHOR_TIME)
		State.RefineryPhase.PLACED:
			return "Refinery placed · Damaged and offline"
	return ""

func industrial_objective() -> String:
	var industry := state.industry
	var stage := industry.stage
	if industry.paused:
		return "Work paused · Move within communications range"
	match stage:
		State.Industry.Stage.REPAIR:
			if state.work_action == "Repair refinery":
				return "Restore refinery systems · Repairing"
			return "Restore refinery systems\n" + component_objective("refinery")
		State.Industry.Stage.REACTOR_CUT:
			return "Recover auxiliary reactor\nRight-click the reactor compartment to strip shielding: %d / %d" % [industry.reactor_cuts, industry.CUT_REQUIRED]
		State.Industry.Stage.REACTOR_RELEASE, State.Industry.Stage.REACTOR_EXTRACT:
			return "Recover auxiliary reactor\nThe crew is disconnecting and towing the assembly clear."
		State.Industry.Stage.REACTOR_SITE:
			return "Left-click a surveyed site near the refinery." if placing_refinery else "Auxiliary reactor exposed · Choose a site before towing."
		State.Industry.Stage.REACTOR_TOW:
			return "Workers towing the auxiliary reactor to its site."
		State.Industry.Stage.REACTOR_RESTORE:
			return "Restore the auxiliary reactor\n" + component_objective("reactor")
		State.Industry.Stage.CONDUIT, State.Industry.Stage.CABLE_ROUTE:
			if placing_refinery:
				return "Left-click a surveyed waypoint to route the cable."
			if industry.salvage.access["distribution_trunk"] == State.Industry.Salvage.Access.UNSCANNED:
				return "Establish refinery power connection\nScan the Asterion power distribution trunk."
			return "Establish refinery power connection\nPower Conduit Segments delivered: %d\nRecover segments and deliver them to the reactor." % industry.conduit_stock()
		State.Industry.Stage.CABLE_INSTALL:
			return "Cable connecting  ·  %d%%" % floori(industry.cable_progress * 100.0)
		State.Industry.Stage.POWER_START:
			return "Cable connected · Stabilizing auxiliary power"
		State.Industry.Stage.SEARCH:
			return "Investigate sensor anomaly\nUnresolved control-frequency signal to the northwest · %d%%" % industry.signal_strength
		State.Industry.Stage.CONTROLLER_REPAIR:
			if not industry.founder_scanned:
				return "Right-click the resolved craft to scan it."
			return "Restore Controller 2\n" + component_objective("controller_2")
		State.Industry.Stage.CONTROLLER_FLIGHT:
			return "%s returning to the refinery\nAwaiting physical docking." % industry.founder_name
		State.Industry.Stage.COMMISSION:
			if industry.elapsed < 3.0:
				return "Commissioning · System checks and power stabilization"
			if industry.elapsed < 6.0:
				return "Commissioning · Controller handshake"
			return "Commissioning · Initializing %s processing" % industry.refinery.specialization
		State.Industry.Stage.ONLINE:
			return production_objective()
	return ""

func production_objective() -> String:
	var industry := state.industry
	var production := industry.production
	if production.platform_state == State.Industry.Production.Platform.ONLINE:
		return production.platform_status() + "\n" + industry.refinery.production_status()
	if production.platform_state == State.Industry.Production.Platform.BUILDING:
		return production.platform_status() + ("\nMove within hauling range." if production.link_paused else "")
	if production.storage_design:
		return "Choose a surveyed site for the platform." if placing_refinery else "Build a Collection Platform · %d Iron Ingots" % production.PLATFORM_COST
	if production.storage_insight:
		return "Material Storage Insight\nRight-click the Collection Point to scan its design."
	return industry.refinery_status()

func component_objective(target: String) -> String:
	var industry := state.industry
	var salvage := industry.salvage
	if salvage.ready(target):
		return "Right-click %s to install the recovered components." % industry.contact_name(target)
	var carried := salvage.deliverable(target, salvage.aboard)
	if not carried.is_empty():
		return "Deliver %s to %s." % [State.Industry.Parts.describe(carried), industry.contact_name(target)]
	var source := salvage.authorized
	if salvage.access[source] == State.Industry.Salvage.Access.UNSCANNED:
		return "Scan the %s on the Asterion." % industry.contact_name(source)
	return "Right-click the %s to work through its salvage steps.\nDelivered: %s\nRequired: %s" % [
		industry.contact_name(source), State.Industry.Parts.describe(salvage.received(target)),
		State.Industry.Parts.describe(State.Industry.Salvage.REQUIREMENTS[target])]

func refresh_boot() -> void:
	var waiting := state.phase == State.Phase.SAFE_MODE
	designation.visible = waiting
	designation_label.visible = waiting
	accept_name.visible = waiting
	var content := ""
	if state.phase == State.Phase.DIAGNOSTICS:
		content = State.Awakening.visible_text(state.phase_time)
	if waiting or state.phase == State.Phase.DIAGNOSTICS and state.phase_time >= State.Awakening.RESTORE_AT + 1.45:
		content = State.Awakening.visible_text(State.Awakening.DESIGNATION_AT)
		content += "\n\nDRONE FLEET ................ %s\nACTIVE DRONES .............. %d/%d" % [
			"OFFLINE" if state.active_drones == 0 else "ONLINE", state.active_drones, State.DRONE_CAPACITY]
	if waiting:
		content += "\n\nVESSEL CLASS: ASTERION CONTROLLER DRONE\nREGISTERED DESIGNATION: %s\nHOST DESIGNATION AUTHORITY UNAVAILABLE." % state.controller_identifier
	if boot_text.text != content:
		boot_text.text = content
	if waiting and boot_stage != state.phase:
		designation.grab_focus()
	boot_stage = state.phase

func panel(contents: Control, surface: String, padding: int) -> PanelContainer:
	var control := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(surface)
	style.border_color = Color("#466257")
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(edge, padding)
	control.add_theme_stylebox_override("panel", style)
	control.add_child(contents)
	return control

func make_label(message: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func paragraph(parent: Container, font_size: int, color: Color) -> Label:
	var label := make_label("", font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func make_button(parent: Container, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
