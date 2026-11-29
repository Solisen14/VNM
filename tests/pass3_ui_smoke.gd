extends SceneTree

const State = preload("res://reboot_state.gd")

func _initialize() -> void:
	call_deferred("verify_insight")

func verify_insight() -> void:
	var scene: PackedScene = load("res://reboot.tscn")
	var game: Control = scene.instantiate()
	root.add_child(game)
	await process_frame
	game.skip_intro_button.pressed.emit()
	assert(game.state.phase == State.Phase.SAFE_MODE and game.designation.visible)
	assert(game.boot_text.text.contains("ACD-001") and game.boot_text.text.contains("0/10"))
	game.designation.text = "Pioneer"
	game.accept_name.pressed.emit()
	game._physics_process(0.01)
	assert(not game.insight_popup.visible and game.active_hud.visible, "Sensors should use the objective HUD")
	assert(game.state.name_text == "Pioneer" and game.state.controller_identifier == "ACD-001")
	var open_web := InputEventKey.new()
	open_web.physical_keycode = KEY_I
	open_web.pressed = true
	game._unhandled_key_input(open_web)
	assert(game.research.visible and game.research_button.text.contains("Insight Web"))
	assert(game.insight_tree_nodes[0].text == "Core Understandings  ·  Unlocked")
	assert(game.insight_tree_nodes[1].text.contains("Locked"))
	game._unhandled_key_input(open_web)
	game.state.set_phase(State.Phase.HAULING)
	game.state.scanned = {"ore": true, "miner": true, "wreck": true}
	game.state.active_drones = 1
	game.state.salvage_insight_ready = true
	game._physics_process(0.01)
	assert(game.insight_popup.visible, "Salvage Insight should pause the simulation")
	var briefed_at: float = game.state.phase_time
	game._physics_process(1.0)
	assert(game.state.phase_time == briefed_at, "Briefing did not pause the tutorial")
	assert(game.insight_headline.text.contains("Why is the ore stockpiling here?"),
		"Missing intake motivation on second Insight popup")
	var insight_key := InputEventKey.new()
	insight_key.physical_keycode = KEY_I
	insight_key.pressed = true
	game._unhandled_key_input(insight_key)
	assert(game.state.salvage_insight_unlocked, "Opening the tree didn't unlock salvage")
	assert(not game.insight_popup.visible, "Salvage popup stayed open")
	assert(game.objective_flight != null and game.active_hud.visible, "Objective did not start docking")
	await create_timer(0.45).timeout
	assert(game.objective_flight == null and game.objective_docked.modulate.a == 1.0, "Objective did not finish docking")
	assert(game.state.is_visible("salvage_1") and game.state.is_visible("salvage_3"),
		"New repairable workers not pinged")
	game.refresh()
	assert(game.research_status.text.contains("Salvage unlocked"), "Insight tree didn't advance")
	assert(game.research.visible and game.insight_tree_nodes.size() == 7, "Insight window did not show the progression")
	game.inventory_button.pressed.emit()
	assert(game.inventory.visible and not game.research.visible, "Cargo button did not switch windows")
	game.state.ore = 2
	game.state.cargo_fe = 2
	game.refresh()
	assert(game.cargo_capacity.value == 2 and game.cargo.text.contains("Fe 2"), "Cargo display did not update")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	game._unhandled_key_input(escape)
	assert(not game.inventory.visible, "Escape did not close cargo")
	game.state.active_drones = 2
	game.state.refinery_exposed = true
	game.state.refinery_phase = State.RefineryPhase.EXPOSED
	game._physics_process(0.01)
	assert(game.insight_popup.visible and game.insight_headline.text.contains("recover the refinery"))
	game._unhandled_key_input(insight_key)
	assert(game.state.refinery_phase == State.RefineryPhase.SITE)
	game._unhandled_key_input(escape)
	game.state.refinery_phase = State.RefineryPhase.SITE
	assert(game.state.refinery_position == State.REFINERY_BAY)
	game.refresh()
	assert(game.placement_button.visible)
	game.placement_button.pressed.emit()
	assert(game.placing_refinery)
	var site := State.REFINERY_STAGING + Vector2(240, -130)
	game.state.player = site + Vector2(30, 0)
	game.state.chart_position()
	game.map.queue_redraw()
	await process_frame
	game.left_command(State.REFINERY_BAY)
	assert(game.placing_refinery and game.state.refinery_phase == State.RefineryPhase.SITE)
	game._unhandled_key_input(escape)
	assert(not game.placing_refinery)
	game.placement_button.pressed.emit()
	game.left_command(site)
	assert(not game.placing_refinery and game.state.refinery_phase == State.RefineryPhase.DISCONNECTING)
	assert(not game.state.has_destination, "Placement also issued a flight waypoint")
	var original := Vector2(100, 100)
	game.map.camera = original
	game.map.following = true
	game.map.pan_from_edge(Vector2(game.map.size.x - 1, game.map.size.y * 0.5), 0.25)
	assert(not game.map.following and game.map.camera.x > original.x)
	var panned: Vector2 = game.map.camera
	game.map.pan_from_edge(game.map.size * 0.5, 0.25)
	assert(game.map.camera == panned)
	game.state.industry.start(site)
	game.state.industry.stage = State.Industry.Stage.REACTOR_CUT
	game.state.industry.reactor_cuts = 2
	game.map.sync_matter_visuals(game.state)
	assert(game.map.reactor_erased > 0 and game.map.reactor_erased < game.map.reactor_cells.size())
	game.state.industry.stage = State.Industry.Stage.SEARCH
	game.map.queue_redraw()
	await process_frame
	assert(not game.state.is_visible("controller_2"))
	game.state.field_extracted = State.FIELD_RESERVE
	assert(not game.state.is_visible("ore") and game.state.command_for("ore").is_empty())
	game.state.industry.stage = State.Industry.Stage.CONTROLLER_AWAKENED
	game._physics_process(0.01)
	assert(game.founder_designation.visible and game.insight_headline.text.contains("Pioneer"))
	game.founder_designation.text = "Ada"
	game.insight_open_button.pressed.emit()
	assert(not game.founder_designation.visible and game.state.industry.founder_name == "Ada")
	game.state.industry.stage = State.Industry.Stage.COMMISSION
	game.refresh()
	assert(game.state.industry.refinery.specialization == "Fe" and game.prompt.text.contains("Commissioning"))
	game.state.industry.stage = State.Industry.Stage.ONLINE
	var production = game.state.industry.production
	production.first_ingot = true
	game.refresh()
	assert(game.production_missions.visible and game.production_missions.text.contains("Copper and silicon"))
	assert(game.production_missions.text.contains("Survey the damaged Sensor Array"))
	production.sensor_investigated = true
	production.storage_insight = true
	game.refresh()
	assert(game.production_missions.text.contains("Restoration pending"))
	assert(game.prompt.text.to_lower().contains("scan"))
	production.storage_design = true
	game.refresh()
	assert(game.placement_button.visible and game.placement_button.text == "Build Collection Platform")
	var platform_site := site + Vector2(0, -210)
	game.state.player = platform_site
	game.state.chart_position()
	game.placement_button.pressed.emit()
	game.left_command(platform_site)
	assert(production.platform_state == State.Industry.Production.Platform.BUILDING)
	game.map.queue_redraw()
	await process_frame
	game.restart()
	assert(game.state.phase == State.Phase.CINEMATIC and game.state.opening.time == 0.0)
	assert(not game.state.core_understanding and game.state.name_text.is_empty())
	assert(not game.research.visible and not game.inventory.visible and not game.active_hud.visible,
		"Restart left a gameplay overlay open")
	print("PASS: VNM Insight windows, objective HUD and refinery placement controls")
	quit(0)
