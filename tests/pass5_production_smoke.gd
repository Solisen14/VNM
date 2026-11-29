extends SceneTree

const State = preload("res://reboot_state.gd")
const Industry = State.Industry
const Production = Industry.Production
const Refinery = Industry.Refinery
const DT := 1.0 / 30.0

func _initialize() -> void:
	var game := State.new()
	game.set_phase(State.Phase.HAULING)
	game.salvage_insight_unlocked = true
	game.player = Vector2(1450, -325)
	game.chart_position()
	game.refinery_exposed = true
	game.refinery_phase = State.RefineryPhase.PLACED
	game.industry.start(game.player)
	var industry := game.industry
	var factory := industry.refinery
	var chain := industry.production
	factory.repaired = true
	factory.controller_id = 2
	factory.commissioned = true
	industry.reactor_ready = true
	industry.reactor_position = Vector2(1760, -310)
	industry.salvage.installed["cable"] = {Industry.Parts.CONDUIT: 4}
	industry.stage = Industry.Stage.ONLINE
	industry.logistics_unlocked = true
	game.active_drones = 2
	game.salvage_workers[0]["active"] = true
	game.salvage_workers[0]["position"] = game.player
	# Seed the existing Collection Point and exhaust the test fixture's original
	# field, leaving this test to exercise known quantities through the chain.
	for i in range(State.OreField.ROCK_COUNT):
		game.extract_rock(i, State.OreField.rock_capacity(i))
	game.deposit_ore(120, 7, 8)
	assert(not game.is_visible("sensor_array") and not chain.place_platform(game, game.player).is_empty())

	game.tick(DT, 0, 0)
	assert(chain.job == Production.Job.RAW_FE and chain.reserved_raw_fe() == 3)
	assert(game.stock_fe == 120 and factory.raw_input == 0, "Dispatch did not reserve stock in place")
	var linked_position := game.player
	game.player = Vector2(-1950, 1100)
	game.tick(DT, 0, 0)
	assert(chain.job == Production.Job.NONE and game.stock_fe == 120 and industry.crew < 0)
	game.player = linked_position
	step_until(game, func() -> bool: return chain.in_transit > 0)
	assert(game.stock_fe == 117 and chain.in_transit == 3 and factory.raw_input == 0)
	game.player = Vector2(-1950, 1100)
	for i in range(60):
		game.tick(DT, 0, 0)
	assert(chain.in_transit == 3 and chain.link_paused and factory.raw_input == 0)
	assert_conserved(game, 120)
	game.player = linked_position
	step_until(game, func() -> bool: return factory.raw_input == 3)
	assert(game.stock_cu == 7 and game.stock_si == 8 and game.stock_ore == game.stock_fe + 15)

	step_until(game, func() -> bool: return factory.total_refined == 1)
	assert(chain.first_ingot and game.is_visible("sensor_array") and not chain.storage_insight)
	var partial := factory.cycle_time
	industry.reactor_ready = false
	for i in range(180):
		game.tick(DT, 0, 0)
	assert(factory.total_refined == 1 and factory.cycle_time == partial)
	industry.reactor_ready = true
	var before_scan := factory.total_refined
	game.issue("sensor_array")
	assert(game.has_destination and not chain.sensor_investigated)
	step_until(game, func() -> bool: return chain.sensor_investigated)
	assert(game.command_for("sensor_array").is_empty())
	assert(factory.total_refined > before_scan and chain.first_ingot)
	step_until(game, func() -> bool: return chain.storage_insight)
	assert(factory.refined_output == 50 and not chain.storage_design)
	assert(game.command_for("stockpile") == "Scan Collection Point")
	assert_conserved(game, 120)
	for i in range(180):
		game.tick(DT, 0, 0)
	assert(factory.total_refined == 50)
	game.issue("stockpile")
	assert(game.has_destination and not chain.storage_design)
	step_until(game, func() -> bool: return chain.storage_design)
	assert(chain.first_ingot and chain.sensor_investigated and chain.storage_insight)
	assert(game.is_visible("stockpile") and game.command_for("stockpile") != "Scan Collection Point")
	assert(not chain.place_platform(game, factory.position).is_empty())
	var platform_site := Vector2(1345, -510)
	game.plot_move(platform_site)
	step_until(game, func() -> bool: return not game.has_destination)
	assert(chain.place_platform(game, platform_site).is_empty())
	assert(chain.platform_state == Production.Platform.BUILDING and chain.construction_ingots == 0)
	assert(chain.embodied_ingots == 0 and chain.stored_iron() == 0)
	step_until(game, func() -> bool: return chain.construction_ingots == Production.PLATFORM_COST)
	assert(chain.platform_state == Production.Platform.BUILDING and chain.embodied_ingots == 0)
	assert_conserved(game, 120)
	step_until(game, func() -> bool: return chain.platform_state == Production.Platform.ONLINE)
	assert(chain.embodied_ingots == 10 and chain.construction_ingots == 0 and factory.total_refined > 50)
	step_until(game, func() -> bool: return chain.stored_iron() > 0)
	assert(chain.platform_status().contains("/ 500"))
	assert_conserved(game, 120)

	# Stress a nearly full storage destination without simulating many deposits.
	var added := Production.PLATFORM_CAPACITY - chain.stored_iron() - 1
	chain.inventory["iron_ingot"] += added
	step_until(game, func() -> bool: return chain.stored_iron() == Production.PLATFORM_CAPACITY)
	assert_conserved(game, 120 + added)
	var empty_refinery := Refinery.new()
	assert(empty_refinery.select_material("Fe"))
	assert(empty_refinery.receive_raw("Fe", 60) == 50 and empty_refinery.receive_raw("Fe", 1) == 0)
	assert(not empty_refinery.tick_processing(20))
	print("PASS: VNM physical iron logistics, independent survey, full-buffer insight, platform construction and conservation")
	quit(0)

func assert_conserved(game: State, expected: int) -> void:
	var factory := game.industry.refinery
	var chain := game.industry.production
	var accounted := game.stock_fe + factory.raw_input + factory.refined_output + chain.in_transit
	accounted += chain.construction_ingots + chain.embodied_ingots + chain.stored_iron()
	assert(accounted == expected, "Iron accounting mismatch: %d / %d" % [accounted, expected])
	assert(factory.raw_input <= Refinery.INPUT_CAPACITY and factory.refined_output <= Refinery.OUTPUT_CAPACITY)

func step_until(game: State, condition: Callable) -> void:
	for i in range(27000):
		if condition.call():
			return
		game.tick(DT, 0, 0)
	assert(false, "Timed out: %s · %s" % [game.industry.refinery_status(), game.industry.production.platform_status()])
