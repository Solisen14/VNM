extends RefCounted
## Authorized machinery and its physical recovery state.

const Parts = preload("res://component_catalogue.gd")
const SOURCES := {
	"ore_sorter": {"name": "Ore sorting assembly", "at": Vector2(1470, 132),
		"stock": {Parts.FRAME: 1, Parts.CONTROL: 1, Parts.POWER: 1}},
	"coolant_pump": {"name": "Reactor coolant pump", "at": Vector2(1790, 148),
		"stock": {Parts.DRIVE: 1, Parts.POWER: 1}},
	"distribution_trunk": {"name": "Power distribution trunk", "at": Vector2(1560, 154),
		"stock": {Parts.CONDUIT: 11}},
	"docking_avionics": {"name": "Docking avionics rack", "at": Vector2(1055, 137),
		"stock": {Parts.CONTROL: 1, Parts.DRIVE: 1}},
}
const REQUIREMENTS := {
	"refinery": {Parts.FRAME: 1, Parts.CONTROL: 1, Parts.POWER: 1},
	"reactor": {Parts.DRIVE: 1, Parts.POWER: 1},
	"controller_2": {Parts.CONTROL: 1, Parts.DRIVE: 1},
}
enum Access { UNSCANNED, COVERED, MOUNTED, RELEASED }

var authorized := ""
var stock := {}
var access := {}
var aboard := {}
var worker := {}
var delivered := {}
var installed := {}
var reserved_cable := {}

func _init() -> void:
	for id in SOURCES:
		stock[id] = SOURCES[id]["stock"].duplicate()
		access[id] = Access.UNSCANNED

func action(source: String, free: int) -> String:
	if source.is_empty() or source != authorized or stock[source].is_empty():
		return ""
	match access[source]:
		Access.UNSCANNED: return "Scan salvage machinery"
		Access.COVERED: return "Cut salvage access plating"
		Access.MOUNTED: return "Disconnect components"
		Access.RELEASED: return "Recover components" if free > 0 else ""
	return ""

func work(source: String, operation: String, cargo: Dictionary, free: int) -> bool:
	if operation.is_empty() or action(source, free) != operation:
		return false
	if operation == "Recover components":
		return Parts.take(stock[source], cargo, free) > 0
	access[source] += 1
	return true

func deliverable(target: String, cargo: Dictionary) -> Dictionary:
	var batch := {}
	var allowed: Dictionary = {Parts.CONDUIT: 1} if target == "cable" else REQUIREMENTS.get(target, {})
	for id in allowed:
		if int(cargo.get(id, 0)) > 0:
			batch[id] = cargo[id]
	return batch

func deliver(target: String, cargo: Dictionary) -> bool:
	var batch := deliverable(target, cargo)
	if batch.is_empty():
		return false
	if not delivered.has(target):
		delivered[target] = {}
	return Parts.transfer(cargo, delivered[target], batch)

func received(target: String) -> Dictionary:
	return delivered.get(target, {})

func ready(target: String) -> bool:
	return REQUIREMENTS.has(target) and not installed.has(target) and Parts.contains(received(target), REQUIREMENTS[target])

func repair(target: String) -> bool:
	if not ready(target):
		return false
	var fitted := {}
	if not Parts.transfer(delivered[target], fitted, REQUIREMENTS[target]):
		return false
	installed[target] = fitted
	return true

func reserve_conduit(amount: int) -> bool:
	return Parts.transfer(received("cable"), reserved_cable, {Parts.CONDUIT: amount})

func complete_cable() -> void:
	if not reserved_cable.is_empty() and not installed.has("cable"):
		installed["cable"] = reserved_cable
		reserved_cable = {}
