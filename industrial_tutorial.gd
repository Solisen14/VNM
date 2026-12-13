extends RefCounted
## Physical commissioning sequence for the first refinery.

const Identity = preload("res://controller_identity.gd")
const Salvage = preload("res://asterion_components.gd")
const Parts = Salvage.Parts
const Production = preload("res://production_chain.gd")
const Refinery = preload("res://refinery_unit.gd")
const Motion = preload("res://worker_motion.gd")
const OreField = preload("res://ore_field.gd")

enum Stage { LOCKED, REPAIR, REACTOR_CUT, REACTOR_SITE, REACTOR_RELEASE, REACTOR_EXTRACT,
	REACTOR_TOW, REACTOR_RESTORE, CONDUIT, CABLE_ROUTE, CABLE_INSTALL, POWER_START, SEARCH,
	CONTROLLER_REPAIR, CONTROLLER_AWAKENED, CONTROLLER_FLIGHT, COMMISSION, ONLINE }

const REACTOR_BAY := Vector2(1675, 266)
const REACTOR_STAGING := Vector2(1675, -86)
const SEARCH_CENTER := Vector2(140, -610)
const FOUNDER_SITE := Vector2(102, -720)
const RICH_FIELD := Vector2(315, -665)
const RICH_ROCKS := 26
const RICH_UNITS_PER_ROCK := 24
const REVEAL_DISTANCE := 190.0
const SIGNAL_DISTANCE := 670.0
const REACTOR_OUTPUT := 30
const STARTER_ENERGY := 14400.0
const CUT_REQUIRED := 6
const REACTOR_SIZE := Vector2(128, 94)
const CABLE_UNIT_LENGTH := 95.0
const COMMISSION_TIME := 9.0

const CONTACTS := ["refinery", "ore_sorter", "coolant_pump", "distribution_trunk", "docking_avionics", "reactor_bay", "reactor", "controller_2", "rich_ore", "sensor_array", "collection_platform"]
const TIMES := {
	"Scan salvage machinery": 3.0, "Cut salvage access plating": 5.0,
	"Disconnect components": 5.0, "Recover components": 4.0, "Deliver components": 3.0,
	"Repair refinery": 8.0, "Strip reactor shielding": 6.0,
	"Restore auxiliary reactor": 8.0,
	"Scan Sensor Array": 5.0, "Scan Collection Point": 4.0,
	"Scan Controller 2": 4.0, "Restore Controller 2": 7.0, "Extract rich ore": 6.0,
}
var stage := Stage.LOCKED
var refinery: Refinery = Refinery.new()
var production := Production.new()
var salvage := Salvage.new()
var cable_cost := 0
var cable_route := PackedVector2Array()
var cable_progress := 0.0
var reactor_position := REACTOR_BAY
var reactor_destination := REACTOR_STAGING
var reactor_cuts := 0
var reactor_hull_stock := 0
var reactor_ready := false
var energy := STARTER_ENERGY
var emergency_solar := false
var founder_name := Identity.SECOND
var founder_identifier: String:
	get:
		return Identity.SECOND
var founder_position := FOUNDER_SITE
var founder_velocity := Vector2.ZERO
var founder_heading := 0.0
var founder_clock := 0.0
var founder_scanned := false
var founder_docking := false
var signal_strength := 0
var rich_field_discovered := false
var rich_mined := PackedInt32Array()
var rich_total := 0
var rich_sample_rock := -1
var rich_sample_surface := Vector2.ZERO
var rich_sample_valid := false
var logistics_unlocked := false
var elapsed := 0.0
var paused := false

# Temporary industrial assignment uses an existing autonomous drone. The
# assigned worker finishes its current bulk delivery before being reserved.
var crew := -1
var work_clock := 0.0

func _init() -> void:
	rich_mined.resize(RICH_ROCKS)

func start(position: Vector2) -> void:
	if stage == Stage.LOCKED:
		refinery.position = position
		refinery.select_material("Fe")
		stage = Stage.REPAIR
		salvage.authorized = "ore_sorter"

func hal_load() -> int:
	return Parts.count(salvage.aboard)

func repair_target() -> String:
	match stage:
		Stage.REPAIR: return "refinery"
		Stage.REACTOR_RESTORE: return "reactor"
		Stage.CONTROLLER_REPAIR: return "controller_2" if founder_scanned else ""
	return ""

func conduit_stock() -> int:
	return int(salvage.received("cable").get(Parts.CONDUIT, 0))

func conduit_installed() -> int:
	return int(salvage.installed.get("cable", {}).get(Parts.CONDUIT, 0))

func visible(contact: String) -> bool:
	if Salvage.SOURCES.has(contact):
		return salvage.authorized == contact
	match contact:
		"refinery": return stage != Stage.LOCKED
		"reactor_bay": return stage >= Stage.REACTOR_CUT and stage <= Stage.REACTOR_RELEASE
		"reactor": return stage >= Stage.REACTOR_EXTRACT
		"controller_2": return stage >= Stage.CONTROLLER_REPAIR
		"rich_ore": return rich_field_discovered
		"sensor_array": return production.first_ingot
		"collection_platform": return production.platform_state != Production.Platform.NONE
	return false

func position_of(contact: String) -> Vector2:
	if Salvage.SOURCES.has(contact):
		return Salvage.SOURCES[contact]["at"]
	match contact:
		"refinery": return refinery.position
		"reactor_bay": return REACTOR_BAY
		"reactor", "cable": return reactor_position
		"controller_2": return founder_position
		"rich_ore": return RICH_FIELD
		"sensor_array": return Production.SENSOR_POSITION
		"collection_platform": return production.platform_position
	return Vector2.ZERO

func contact_name(contact: String) -> String:
	if Salvage.SOURCES.has(contact):
		return Salvage.SOURCES[contact]["name"]
	match contact:
		"refinery": return "Refinery 01"
		"reactor_bay": return "Auxiliary reactor compartment"
		"reactor": return "Auxiliary Fusion Reactor"
		"controller_2": return founder_name if founder_scanned else "Unresolved control craft"
		"rich_ore": return "Ore Field 02 · Rich deposit"
		"sensor_array": return "Asterion Sensor Array"
		"collection_platform": return "Collection Platform"
	return ""

func command(contact: String, free_hold: int) -> String:
	if not visible(contact):
		return ""
	if Salvage.SOURCES.has(contact):
		return salvage.action(contact, free_hold)
	var destination := "cable" if contact == "reactor" and salvage.aboard.has(Parts.CONDUIT) else repair_target()
	if (contact == destination or (contact == "reactor" and destination == "cable")) and not salvage.deliverable(destination, salvage.aboard).is_empty():
		return "Deliver components"
	match contact:
		"sensor_array":
			if not production.sensor_investigated:
				return "Scan Sensor Array"
		"refinery", "reactor", "controller_2":
			if contact == "controller_2" and stage == Stage.CONTROLLER_REPAIR and not founder_scanned:
				return "Scan Controller 2"
			if contact == repair_target() and salvage.ready(contact):
				match contact:
					"refinery": return "Repair refinery"
					"reactor": return "Restore auxiliary reactor"
					"controller_2": return "Restore Controller 2"
		"reactor_bay":
			if stage == Stage.REACTOR_CUT and reactor_cuts < CUT_REQUIRED:
				return "Strip reactor shielding"
		"rich_ore":
			if free_hold > 0 and rich_total < RICH_ROCKS * RICH_UNITS_PER_ROCK:
				return "Extract rich ore"
	return ""

func interaction_hint(contact: String, free_hold: int) -> String:
	if Salvage.SOURCES.has(contact) and visible(contact):
		if salvage.access[contact] == Salvage.Access.UNSCANNED:
			return "Scan the machinery to identify recoverable components."
		return "Still aboard: " + Parts.describe(salvage.stock[contact])
	if contact == repair_target():
		return "Delivered: " + Parts.describe(salvage.received(contact))
	if contact == "rich_ore" and free_hold <= 0:
		return "Your hold is full. Deliver its cargo before recovering more."
	if contact == "sensor_array" and production.sensor_investigated:
		return "Survey complete · Damaged, potentially recoverable. Restoration pending."
	if contact == "collection_platform":
		return production.platform_status()
	if contact == "refinery":
		if refinery.commissioned:
			return refinery_status()
		return refinery.status()
	if contact == "reactor" and reactor_ready:
		return "Auxiliary output: %d kW · Starter reserve: %d kJ" % [REACTOR_OUTPUT if energy > 0.0 else 0, ceili(energy)]
	if contact == "controller_2" and refinery.controller_id == 2:
		return "Docked · Dedicated to Refinery 01"
	return ""

func execute(game, contact: String, action: String) -> void:
	var free: int = game.HOLD - game.controller_load()
	if Salvage.SOURCES.has(contact):
		if salvage.work(contact, action, salvage.aboard, free):
			if action == "Scan salvage machinery":
				game.report("%s identified · %s" % [contact_name(contact), Parts.describe(salvage.stock[contact])])
			elif action == "Recover components":
				game.report("Recovered from %s · Hold: %s" % [contact_name(contact), Parts.describe(salvage.aboard)])
		return
	match action:
		"Scan Sensor Array":
			production.sensor_investigated = true
			game.report("Sensor Array surveyed · Damaged, potentially recoverable")
		"Deliver components":
			var target := "cable" if contact == "reactor" and salvage.aboard.has(Parts.CONDUIT) else repair_target()
			var batch := salvage.deliverable(target, salvage.aboard)
			if salvage.deliver(target, salvage.aboard):
				game.report("Delivered · " + Parts.describe(batch))
		"Repair refinery", "Restore auxiliary reactor", "Restore Controller 2":
			if not salvage.repair(contact):
				return
			var fitted := Parts.describe(salvage.installed[contact])
			match contact:
				"refinery":
					refinery.repaired = true
					stage = Stage.REACTOR_CUT
				"reactor":
					reactor_ready = true
					stage = Stage.CONDUIT
				"controller_2":
					stage = Stage.CONTROLLER_AWAKENED
			salvage.authorized = "distribution_trunk" if stage == Stage.CONDUIT else ""
			game.report("%s restored · Installed %s" % [contact_name(contact), fitted])
		"Strip reactor shielding":
			cut_reactor(2)
		"Scan Controller 2":
			founder_scanned = true
			salvage.authorized = "docking_avionics"
			game.report("Controller 2 needs a Control Module and Drive Assembly. Survey the Asterion docking avionics.")
		"Extract rich ore":
			extract_rich_ore(game, free)

func refinery_status() -> String:
	var power := "Power available" if refinery.powered else "Power unavailable"
	var activity := refinery.production_status()
	if production.link_paused:
		activity += " · Hauling out of link"
	elif refinery.raw_input == 0 and production.job == Production.Job.RAW_FE:
		activity += " · Delivery requested"
	return "%s · %s\nRaw Fe %d / %d · Ingots %d / %d\n%s" % [
		refinery.status(), power, refinery.raw_input, Refinery.INPUT_CAPACITY,
		refinery.refined_output, Refinery.OUTPUT_CAPACITY, activity]

func send_founder_to_refinery(designation: String) -> bool:
	if stage != Stage.CONTROLLER_AWAKENED:
		return false
	var cleaned := designation.strip_edges().substr(0, 20)
	if not cleaned.is_empty():
		founder_name = cleaned
	stage = Stage.CONTROLLER_FLIGHT
	return true

func extract_rich_ore(game, free: int) -> void:
	if not rich_sample_valid or rich_sample_rock < 0:
		return
	var cargo := mine_rich_rock(rich_sample_rock, mini(free, 3))
	game.cargo_fe += int(cargo["Fe"])
	game.cargo_cu += int(cargo["Cu"])
	game.cargo_si += int(cargo["Si"])
	game.ore += int(cargo["Fe"]) + int(cargo["Cu"]) + int(cargo["Si"])
	rich_sample_valid = false

func mine_rich_rock(index: int, count: int) -> Dictionary:
	var amount := mini(count, RICH_UNITS_PER_ROCK - rich_mined[index])
	var cargo := {"Fe": 0, "Cu": 0, "Si": 0}
	for i in range(amount):
		cargo[OreField.mineral_at(rich_total + i)] += 1
	rich_mined[index] += amount
	rich_total += amount
	return cargo

func cut_reactor(amount: int) -> void:
	if stage != Stage.REACTOR_CUT:
		return
	var removed := mini(amount, CUT_REQUIRED - reactor_cuts)
	reactor_cuts += removed
	# The shielding is removed into the adjacent compartment's secured bin.
	reactor_hull_stock += removed
	if reactor_cuts == CUT_REQUIRED:
		stage = Stage.REACTOR_SITE
		work_clock = 0.0

func rich_center(index: int) -> Vector2:
	return OreField.rock_center(index) - OreField.CENTER + RICH_FIELD

func select_rich_rock(origin: Vector2) -> void:
	rich_sample_rock = -1
	var distance := INF
	for i in range(RICH_ROCKS):
		if rich_mined[i] >= RICH_UNITS_PER_ROCK:
			continue
		var next := origin.distance_squared_to(rich_center(i))
		if next < distance:
			distance = next
			rich_sample_rock = i
	if rich_sample_rock >= 0:
		var center := rich_center(rich_sample_rock)
		rich_sample_surface = center + (origin - center).normalized() * (OreField.rock_radius(rich_sample_rock) + 4.0)
		rich_sample_valid = true

func reactor_site_error(game, point: Vector2) -> String:
	if not game.WORLD.grow(-85).has_point(point) or point.y > -85:
		return "Choose open space above the hull"
	if not game.is_charted(point):
		return "Survey the installation site with your local sensors"
	if point.distance_to(refinery.position) < 170.0 or point.distance_to(refinery.position) > 625.0:
		return "Choose a site 170–625 units from the refinery"
	if not linked(game, point) or not linked(game, REACTOR_STAGING):
		return "Keep the staging area and site within your link"
	var nearest := Geometry2D.get_closest_point_to_segment(refinery.position, REACTOR_STAGING, point)
	if nearest.distance_to(refinery.position) < 170.0:
		return "Keep the tow clear of the refinery"
	var cache := Geometry2D.get_closest_point_to_segment(game.STOCKPILE, REACTOR_STAGING, point)
	if cache.distance_to(game.STOCKPILE) < 110:
		return "Keep the tow clear of the Collection Point"
	for i in range(OreField.ROCK_COUNT):
		var center := OreField.rock_center(i)
		if game.rock_remaining(i) > 0 and Geometry2D.get_closest_point_to_segment(center, REACTOR_STAGING, point).distance_to(center) < 86.0 + OreField.rock_radius(i):
			return "Keep the tow clear of the asteroid field"
	return ""

func place_reactor(game, point: Vector2) -> String:
	if stage != Stage.REACTOR_SITE:
		return "The reactor bay is not cleared"
	var error := reactor_site_error(game, point)
	if error.is_empty():
		reactor_destination = point
		stage = Stage.REACTOR_RELEASE
	return error

func route_cost(point: Vector2) -> int:
	return ceili((reactor_position.distance_to(point) + point.distance_to(refinery.position)) / CABLE_UNIT_LENGTH)

func cable_error(game, point: Vector2) -> String:
	if not game.WORLD.has_point(point) or point.y >= game.HULL_BOUNDS.position.y or not game.is_charted(point):
		return "Choose a surveyed waypoint above the hull"
	if not linked(game, point) or not linked(game, reactor_position) or not linked(game, refinery.position):
		return "Keep the entire route within your link"
	var previous := reactor_position
	for endpoint in [point, refinery.position]:
		if Geometry2D.get_closest_point_to_segment(game.STOCKPILE, previous, endpoint).distance_to(game.STOCKPILE) < 42.0:
			return "Route around the Collection Point"
		for i in range(OreField.ROCK_COUNT):
			var center := OreField.rock_center(i)
			if game.rock_remaining(i) > 0 and Geometry2D.get_closest_point_to_segment(center, previous, endpoint).distance_to(center) < OreField.rock_radius(i) + 8.0:
				return "Route around the asteroid field"
		previous = endpoint
	var cost := route_cost(point)
	if cost > conduit_stock():
		return "Route needs %d conduit · %d delivered" % [cost, conduit_stock()]
	return ""

func install_cable(game, point: Vector2) -> String:
	if stage not in [Stage.CONDUIT, Stage.CABLE_ROUTE] or not reactor_ready:
		return "Restore the auxiliary reactor first"
	var error := cable_error(game, point)
	if error.is_empty():
		cable_cost = route_cost(point)
		if not salvage.reserve_conduit(cable_cost):
			return "Conduit is unavailable"
		cable_route = PackedVector2Array([reactor_position, point, refinery.position])
		stage = Stage.CABLE_INSTALL
	return error

func linked(game, point: Vector2) -> bool:
	return point.distance_to(game.player) <= game.COMMS_RANGE - 90.0

func dock_port() -> Vector2:
	return refinery.position + Vector2(-53, 67)

func tick(game, delta: float) -> void:
	paused = false
	match stage:
		Stage.REACTOR_RELEASE:
			tick_reactor_bay(game, delta)
		Stage.REACTOR_EXTRACT, Stage.REACTOR_TOW:
			tick_reactor_tow(game, delta)
		Stage.CONDUIT, Stage.CABLE_ROUTE:
			if conduit_stock() >= ceili(reactor_position.distance_to(refinery.position) / CABLE_UNIT_LENGTH):
				stage = Stage.CABLE_ROUTE
		Stage.CABLE_INSTALL:
			tick_cable(game, delta)
		Stage.POWER_START:
			elapsed += delta
			if elapsed >= 3.0:
				refinery.powered = reactor_ready and conduit_installed() > 0 and REACTOR_OUTPUT >= refinery.power_draw and energy > 0.0
				stage = Stage.SEARCH
				game.report("Power available · Intermittent control-frequency anomaly to the northwest")
		Stage.SEARCH:
			tick_search(game)
		Stage.CONTROLLER_FLIGHT:
			tick_founder(delta)
		Stage.COMMISSION, Stage.ONLINE:
			if emergency_solar:
				energy = minf(STARTER_ENERGY,energy+delta*6.0)
			refinery.powered = reactor_ready and conduit_installed() > 0 and energy > 0.0 and REACTOR_OUTPUT >= refinery.power_draw
			if emergency_solar and energy < 24.0:
				refinery.powered = false
			if refinery.can_operate():
				var draw := float(refinery.power_draw) if stage == Stage.COMMISSION or refinery.processing() else 2.0
				var required := delta * draw
				if energy <= required:
					energy = 0.0
					refinery.powered = false
				else:
					energy -= required
			if stage == Stage.COMMISSION and refinery.can_operate():
				elapsed += delta
				if elapsed >= COMMISSION_TIME:
					refinery.commissioned = true
					logistics_unlocked = true
					stage = Stage.ONLINE
					game.report("Refinery online · Awaiting first raw iron delivery")
			if stage == Stage.ONLINE:
				production.tick(game, delta)

func tick_search(game) -> void:
	var distance: float = game.player.distance_to(FOUNDER_SITE)
	signal_strength = roundi(100.0 * clampf(1.0 - distance / SIGNAL_DISTANCE, 0.0, 1.0))
	if game.is_charted(RICH_FIELD) and game.player.distance_to(RICH_FIELD) <= game.SENSOR_RANGE:
		rich_field_discovered = true
	if rich_field_discovered and distance <= REVEAL_DISTANCE and game.is_charted(FOUNDER_SITE):
		stage = Stage.CONTROLLER_REPAIR
		game.report("Control-frequency source resolved · Right-click to scan the craft")

func tick_founder(delta: float) -> void:
	founder_clock += delta
	var port := dock_port()
	var target := port + Vector2(0, 95) if not founder_docking else port
	var offset := target - founder_position
	if offset.length() <= 3.0 and founder_velocity.length() < 22.0:
		founder_position = target
		founder_velocity = Vector2.ZERO
		if not founder_docking:
			founder_docking = true
		else:
			founder_heading = rotate_toward(founder_heading, -PI / 2.0, delta)
			if absf(angle_difference(founder_heading, -PI / 2.0)) < 0.03:
				refinery.controller_id = 2
				stage = Stage.COMMISSION
				elapsed = 0.0
		return
	var speed := 32.0 if founder_docking else 118.0
	founder_velocity = Motion.next_velocity(founder_position, founder_velocity, target, delta, founder_clock, 1.7, speed, 32.0)
	founder_heading = rotate_toward(founder_heading, offset.angle(), 1.3 * delta)
	founder_position += founder_velocity * delta

func reserve_worker(game, origin = null) -> bool:
	if crew >= 0:
		return true
	var distance := INF
	for i in range(game.salvage_workers.size()):
		var worker: Dictionary = game.salvage_workers[i]
		if not bool(worker["active"]) or int(worker["cargo"]) > 0:
			continue
		var worker_position: Vector2 = worker["position"]
		var cost := float(i) if origin == null else worker_position.distance_squared_to(origin)
		if cost < distance:
			distance = cost
			crew = i
	if crew < 0:
		return false
	game.salvage_workers[crew]["time"] = 0.0
	return true

func release_worker(game) -> void:
	if crew >= 0:
		game.assign_worker_task(game.salvage_workers[crew], 42 + crew)
		crew = -1
	work_clock = 0.0

func work_at(game, point: Vector2, delta: float, duration: float) -> bool:
	if not linked(game, point):
		paused = true
		return false
	if not reserve_worker(game):
		return false
	var worker: Dictionary = game.salvage_workers[crew]
	var position: Vector2 = worker["position"]
	if position.distance_to(point) > 3.0:
		var destination: Vector2 = game.player if position.distance_to(game.player) > game.COMMS_RANGE else point
		game.move_salvager(worker, destination, delta, crew)
		return false
	worker["position"] = point
	worker["velocity"] = Vector2.ZERO
	work_clock += delta
	if work_clock < duration:
		return false
	work_clock = 0.0
	return true

func tick_reactor_bay(game, delta: float) -> void:
	if work_at(game, REACTOR_BAY, delta, 8.0):
		stage = Stage.REACTOR_EXTRACT
		game.report("Auxiliary reactor disconnected · Towing it to the chosen site")

func tick_reactor_tow(game, delta: float) -> void:
	var target := REACTOR_STAGING if stage == Stage.REACTOR_EXTRACT else reactor_destination
	if not linked(game, reactor_position) or not linked(game, target):
		paused = true
		return
	reactor_position = reactor_position.move_toward(target, 33.0 * delta)
	var worker: Dictionary = game.salvage_workers[crew]
	worker["position"] = reactor_position + Vector2(-65, 8)
	worker["velocity"] = Vector2.ZERO
	if reactor_position == target:
		if stage == Stage.REACTOR_EXTRACT:
			stage = Stage.REACTOR_TOW
		else:
			stage = Stage.REACTOR_RESTORE
			salvage.authorized = "coolant_pump"
			release_worker(game)

func cable_point(fraction: float) -> Vector2:
	var first := cable_route[0].distance_to(cable_route[1])
	var second := cable_route[1].distance_to(cable_route[2])
	var distance := (first + second) * fraction
	if distance <= first and first > 0.0:
		return cable_route[0].lerp(cable_route[1], distance / first)
	return cable_route[1].lerp(cable_route[2], (distance - first) / maxf(second, 0.001))

func tick_cable(game, delta: float) -> void:
	for point in cable_route:
		if not linked(game, point):
			paused = true
			return
	var point := cable_point(cable_progress)
	if not work_at(game, point, delta, 0.0):
		return
	cable_progress = minf(1.0, cable_progress + delta / (4.0 + float(cable_cost) * 2.0))
	if cable_progress >= 1.0:
		salvage.complete_cable()
		salvage.authorized = ""
		stage = Stage.POWER_START
		elapsed = 0.0
		release_worker(game)
		game.report("Cable connected · Stabilizing auxiliary power")
