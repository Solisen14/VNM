extends RefCounted
## One placed structure with dedicated raw and refined buffers.

const MATERIALS := ["Fe", "Cu", "Si"]
const INPUT_CAPACITY := 50
const OUTPUT_CAPACITY := 50

var position := Vector2.ZERO
var specialization := ""
var raw_input := 0
var refined_output := 0
var cycle_time := 0.0
var total_refined := 0
var seconds_per_unit := 4.0
var power_draw := 18
var controller_id := 0
var repaired := false
var powered := false
var commissioned := false

func select_material(material: String) -> bool:
	if not specialization.is_empty() or material not in MATERIALS:
		return false
	specialization = material
	return true

func accepts_material(material: String) -> bool:
	return not specialization.is_empty() and material == specialization and raw_input < INPUT_CAPACITY

func receive_raw(material: String, offered: int) -> int:
	if offered <= 0 or not accepts_material(material):
		return 0
	var accepted := mini(offered, INPUT_CAPACITY - raw_input)
	raw_input += accepted
	return accepted

func can_operate() -> bool:
	return repaired and powered and controller_id != 0 and not specialization.is_empty()

func request_raw(watermark: int) -> int:
	if not commissioned or refined_output >= OUTPUT_CAPACITY or raw_input > watermark:
		return 0
	return INPUT_CAPACITY - raw_input

func processing() -> bool:
	return commissioned and can_operate() and raw_input > 0 and refined_output < OUTPUT_CAPACITY

func tick_processing(delta: float) -> bool:
	if not processing():
		return false
	cycle_time += delta
	if cycle_time < seconds_per_unit:
		return false
	cycle_time -= seconds_per_unit
	raw_input -= 1
	refined_output += 1
	total_refined += 1
	return true

func production_status() -> String:
	if not can_operate():
		return status()
	if refined_output >= OUTPUT_CAPACITY:
		return "Output full · Production suspended"
	if raw_input == 0:
		return "Waiting for raw iron"
	return "Refining iron · %d%%" % floori(100.0 * cycle_time / seconds_per_unit)

func status() -> String:
	if not repaired:
		return "DAMAGED / OFFLINE"
	if not powered:
		return "RESTORED / UNPOWERED"
	if controller_id == 0:
		return "POWERED / CONTROL UNAVAILABLE"
	return "ONLINE / IDLE" if commissioned else "COMMISSIONING"
