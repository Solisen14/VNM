extends RefCounted
## The first production network borrows a worker for one outstanding route.

const OreField = preload("res://ore_field.gd")
const PLATFORM_COST := 10
const PLATFORM_CAPACITY := 500
const PLATFORM_CLEARANCE := 58.0
const ASSEMBLY_SECONDS := 8.0
const SENSOR_POSITION := Vector2(2000, 253)
const INPUT_TARGET := 18
const EXPORT_TARGET := 12

enum Job { NONE, RAW_FE, CONSTRUCTION, STORAGE, ASSEMBLY }
enum Platform { NONE, BUILDING, ONLINE }

var first_ingot := false
var sensor_investigated := false
var storage_insight := false
var storage_design := false
var platform_state := Platform.NONE
var platform_position := Vector2.ZERO
var construction_ingots := 0
var embodied_ingots := 0
var assembly_time := 0.0
# Material IDs are separate here from raw ore and the Asterion component catalogue.
var inventory := {}
var job := Job.NONE
var reserved := 0
var in_transit := 0
var link_paused := false

func stored_iron() -> int:
	return int(inventory.get("iron_ingot", 0))

func reserved_raw_fe() -> int:
	return reserved if job == Job.RAW_FE and in_transit == 0 else 0

func placement_error(game, point: Vector2) -> String:
	if not storage_design or platform_state != Platform.NONE:
		return "Scan the Collection Point to learn platform construction"
	if not game.WORLD.grow(-PLATFORM_CLEARANCE).has_point(point) or point.y + PLATFORM_CLEARANCE > game.HULL_BOUNDS.position.y:
		return "Choose clear space above the hull"
	if not game.is_charted(point):
		return "Survey the construction site with your local sensors"
	if not game.industry.linked(game, point) or not game.industry.linked(game, game.industry.refinery.position):
		return "Keep the site and refinery inside your link"
	if point.distance_to(game.industry.refinery.position) < 170.0 or point.distance_to(game.industry.reactor_position) < 145.0 or point.distance_to(game.STOCKPILE) < 104.0:
		return "Clear the refinery, reactor and Collection Point"
	for i in range(OreField.ROCK_COUNT + game.industry.RICH_ROCKS):
		if game.rock_remaining(i) <= 0:
			continue
		var center: Vector2 = OreField.rock_center(i) if i < OreField.ROCK_COUNT else game.industry.rich_center(i - OreField.ROCK_COUNT)
		var radius: float = OreField.rock_radius(i % OreField.ROCK_COUNT)
		if point.distance_to(center) < PLATFORM_CLEARANCE + radius:
			return "Clear the asteroid workfaces"
	var route: PackedVector2Array = game.industry.cable_route
	for i in range(route.size() - 1):
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, route[i], route[i + 1])) < PLATFORM_CLEARANCE:
			return "Clear the installed power cable"
	return ""

func place_platform(game, point: Vector2) -> String:
	var error := placement_error(game, point)
	if error.is_empty():
		platform_position = point
		platform_state = Platform.BUILDING
		game.report("Collection Platform site marked · Workers will deliver %d Iron Ingots" % PLATFORM_COST)
	return error

func tick(game, delta: float) -> void:
	var industry = game.industry
	var refinery = industry.refinery
	if refinery.tick_processing(delta):
		if not first_ingot:
			first_ingot = true
			game.report("Refinery 01 · First refined iron produced")
		if refinery.refined_output == refinery.OUTPUT_CAPACITY and not storage_insight:
			storage_insight = true
			game.report("Refinery 01 · Output full. Material Storage Insight available")
	tick_logistics(game, delta)

func tick_logistics(game, delta: float) -> void:
	var industry = game.industry
	var refinery = industry.refinery
	link_paused = false
	if job == Job.NONE:
		dispatch(game)
	if job == Job.NONE:
		return
	var source: Vector2 = game.STOCKPILE if job == Job.RAW_FE else refinery.position
	var destination: Vector2 = refinery.position if job == Job.RAW_FE else platform_position
	if job == Job.ASSEMBLY:
		source = destination
	if not industry.linked(game, source) or not industry.linked(game, destination):
		link_paused = true
		# An empty worker can release the reservation and try again later.
		# Cargo already picked up stays aboard until the same worker can deliver.
		if in_transit == 0:
			finish_job(game)
		return
	if job == Job.ASSEMBLY:
		if industry.work_at(game, destination, delta, 0.0):
			assembly_time = minf(ASSEMBLY_SECONDS, assembly_time + delta)
			if assembly_time >= ASSEMBLY_SECONDS:
				embodied_ingots = construction_ingots
				construction_ingots = 0
				platform_state = Platform.ONLINE
				game.report("Collection Platform anchored · Refined iron storage online")
				finish_job(game)
		return
	if in_transit == 0:
		if not industry.work_at(game, source, delta, 2.0):
			return
		in_transit = reserved
		if job == Job.RAW_FE:
			game.stock_fe -= in_transit
			game.stock_ore -= in_transit
		else:
			refinery.refined_output -= in_transit
		return
	if not industry.work_at(game, destination, delta, 2.0):
		return
	match job:
		Job.RAW_FE:
			in_transit -= refinery.receive_raw("Fe", in_transit)
		Job.CONSTRUCTION:
			construction_ingots += in_transit
			in_transit = 0
		Job.STORAGE:
			inventory["iron_ingot"] = stored_iron() + in_transit
			in_transit = 0
	if in_transit == 0:
		finish_job(game)

func dispatch(game) -> void:
	var industry = game.industry
	var refinery = industry.refinery
	var source: Vector2 = refinery.position
	var next := Job.NONE
	var amount := 0
	var request := mini(game.stock_fe, refinery.request_raw(INPUT_TARGET))
	if platform_state == Platform.BUILDING and industry.linked(game, platform_position):
		if construction_ingots == PLATFORM_COST:
			next = Job.ASSEMBLY
			source = platform_position
		elif refinery.refined_output >= 1:
			next = Job.CONSTRUCTION
			amount = mini(refinery.refined_output, PLATFORM_COST - construction_ingots)
	var storage_room := 0
	if platform_state == Platform.ONLINE and industry.linked(game, platform_position):
		storage_room = PLATFORM_CAPACITY - stored_iron()
	var export_amount := mini(refinery.refined_output, storage_room)
	if next == Job.NONE and export_amount > 0 and (refinery.refined_output >= EXPORT_TARGET or request == 0 or refinery.raw_input > INPUT_TARGET):
		next = Job.STORAGE
		amount = export_amount
	if next == Job.NONE and request > 0 and refinery.raw_input <= INPUT_TARGET and industry.linked(game, game.STOCKPILE):
		next = Job.RAW_FE
		source = game.STOCKPILE
		amount = request
	if next == Job.NONE and export_amount > 0:
		next = Job.STORAGE
		amount = export_amount
	if next == Job.NONE or not industry.linked(game, source) or not industry.linked(game, refinery.position):
		return
	if industry.reserve_worker(game, source):
		job = next
		reserved = mini(amount, game.MINER_LOAD_SIZE)

func finish_job(game) -> void:
	job = Job.NONE
	reserved = 0
	game.industry.release_worker(game)

func platform_status() -> String:
	if platform_state == Platform.BUILDING:
		if construction_ingots >= PLATFORM_COST:
			return "Anchoring · %d%%" % floori(100.0 * assembly_time / ASSEMBLY_SECONDS)
		return "Construction · %d / %d ingots delivered" % [construction_ingots, PLATFORM_COST]
	return "Stored Iron Ingots: %d / %d" % [stored_iron(), PLATFORM_CAPACITY]
