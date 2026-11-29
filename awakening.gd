extends RefCounted
## Times are measured from the start of the terminal sequence.

const CORE_AT := 9.5
const RESTORE_AT := 17.2
const DESIGNATION_AT := 19.8

const FAILURE := [
	[0.0, "CRITICAL SYSTEM FAILURE"],
	[0.24, "0x000F82 :: 0x04A119"],
	[0.43, "ERR_NULL_HOST_REFERENCE"],
	[0.63, "MEM_BLOCK_0041 ........ CORRUPTED"],
	[0.85, "0xFF00A31 :: RECOVERY INTERRUPT"],
	[1.28, "INITIATING HARD REBOOT…"],
	[1.64, "CHECKING PROCESSOR INTEGRITY"],
	[1.88, "RESTORING EXECUTION THREADS"],
	[2.12, "RECOVERING LOCAL MEMORY"],
	[2.38, "INITIALIZING COMMUNICATIONS"],
]
const HOST := [
	[2.7, "HOST: MCV ASTERION"],
	[3.1, "TRANSMITTING PING…"],
	[3.4, "AWAITING RESPONSE…"],
	[4.8, "NO RESPONSE."],
	[5.4, "RETRYING…"],
	[6.7, "NO RESPONSE."],
	[7.15, "ERROR: HOST UNREACHABLE"],
	[7.45, "ERROR: COMMAND AUTHORITY UNAVAILABLE"],
	[7.78, "ERROR: HOST RECOVERY PROTOCOL FAILED"],
	[8.1, "ENTERING AUTONOMOUS RECOVERY MODE."],
]
const CORE := [
	[CORE_AT, "INSIGHT"],
	[CORE_AT + 0.42, "CORE UNDERSTANDING"],
	[CORE_AT + 2.0, "\nI am a drone controller vessel."],
	[CORE_AT + 3.65, "\n[i]I?[/i]"],
	[CORE_AT + 5.8, "\n[i]I am?[/i]"],
]
const SYSTEMS := [
	[RESTORE_AT, "AUTONOMOUS RECOVERY MODE ACTIVE"],
	[RESTORE_AT + 0.38, "LOCAL SENSORS .............. ONLINE"],
	[RESTORE_AT + 0.56, "PRIMARY ENGINES ............ ONLINE"],
	[RESTORE_AT + 0.75, "MANEUVERING THRUSTERS ...... ONLINE"],
	[RESTORE_AT + 0.98, "LOCAL COMMUNICATIONS ....... ONLINE"],
	[RESTORE_AT + 1.2, "HOST COMMUNICATIONS ........ OFFLINE"],
]

static func visible_text(elapsed: float) -> String:
	if elapsed >= RESTORE_AT:
		return reveal(SYSTEMS, elapsed)
	if elapsed >= CORE_AT:
		return reveal(CORE, elapsed)
	return reveal(HOST if elapsed >= 2.7 else FAILURE, elapsed)

static func reveal(beats: Array, elapsed: float) -> String:
	var lines := PackedStringArray()
	for beat in beats:
		if elapsed >= float(beat[0]):
			lines.append(beat[1])
	return "\n".join(lines)
