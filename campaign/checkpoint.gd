extends RefCounted
## Plain variants only. Rebuild embedded scripts from a fresh State.
const State = preload("res://reboot_state.gd")
const SLOT = "user://last-watch.save"
const SAMPLE = "res://campaign/first-iron.dat"
const SCHEMA = "VNM/watch/1"

static func snapshot(obj: Object) -> Dictionary:
	var data := {}
	for prop in obj.get_property_list():
		if not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or prop.name in ["opening","plan","controller_identifier","founder_identifier"]:
			continue
		var value = obj.get(prop.name)
		data[prop.name] = snapshot(value) if value is Object else value
	return data

static func restore(obj: Object, data: Dictionary) -> bool:
	for prop in obj.get_property_list():
		if not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not data.has(prop.name):
			continue
		var field = obj.get(prop.name)
		var value = data[prop.name]
		if field is Object:
			if not value is Dictionary or not restore(field,value):
				return false
		elif field is Array and value is Array:
			field.assign(value)
		elif typeof(field) == typeof(value):
			obj.set(prop.name,value)
		else:
			return false
	return true

static func save(game: State, path := SLOT) -> bool:
	if game.phase < State.Phase.SENSORS:
		return false
	var file := FileAccess.open_compressed(path+".tmp",FileAccess.WRITE,FileAccess.COMPRESSION_DEFLATE)
	if file == null:
		return false
	file.store_var([SCHEMA,snapshot(game)],false)
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path)) == OK

static func read(path := SLOT) -> State:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open_compressed(path, FileAccess.READ,FileAccess.COMPRESSION_DEFLATE)
	if file == null:
		return null
	var data = file.get_var(false)
	if not data is Array or data.size() != 2 or data[0] != SCHEMA or not data[1] is Dictionary:
		return null
	var game := State.new()
	if not restore(game,data[1]) or game.phase < State.Phase.SENSORS:
		return null
	return game
