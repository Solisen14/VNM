extends RefCounted
## Stable inventory IDs shared by recovered and future manufactured components.

const FRAME := "structural_frame"
const DRIVE := "drive_assembly"
const CONTROL := "control_module"
const POWER := "power_module"
const CONDUIT := "power_conduit_segment"
const NAMES := {
	FRAME: "Structural Frame", DRIVE: "Drive Assembly", CONTROL: "Control Module",
	POWER: "Power Module", CONDUIT: "Power Conduit Segment",
}

static func count(stock: Dictionary) -> int:
	var total := 0
	for amount in stock.values():
		total += int(amount)
	return total

static func contains(stock: Dictionary, required: Dictionary) -> bool:
	for id in required:
		if not NAMES.has(id) or int(required[id]) <= 0 or int(stock.get(id, 0)) < int(required[id]):
			return false
	return true

static func transfer(source: Dictionary, destination: Dictionary, batch: Dictionary) -> bool:
	if batch.is_empty() or not contains(source, batch):
		return false
	for id in batch:
		var amount := int(batch[id])
		var remaining := int(source[id]) - amount
		if remaining == 0:
			source.erase(id)
		else:
			source[id] = remaining
		destination[id] = int(destination.get(id, 0)) + amount
	return true

static func take(source: Dictionary, destination: Dictionary, capacity: int) -> int:
	var batch := {}
	for id in source:
		var amount := mini(capacity, int(source[id]))
		if amount <= 0:
			break
		batch[id] = amount
		capacity -= amount
	return count(batch) if transfer(source, destination, batch) else 0

static func describe(stock: Dictionary) -> String:
	var lines := PackedStringArray()
	for id in NAMES:
		var amount := int(stock.get(id, 0))
		if amount > 0:
			lines.append("%s ×%d" % [NAMES[id], amount])
	return ", ".join(lines) if not lines.is_empty() else "Empty"
