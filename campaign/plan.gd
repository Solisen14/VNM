extends RefCounted
## Projects are authorizations. Only completed physical jobs advance the chapter.
const PARTS = ["Frame", "Drive", "Control", "Power"]
const RECIPE = [Vector3i(3,0,0), Vector3i(2,1,0), Vector3i(0,1,2), Vector3i(1,1,1)]
const COMPONENTS = ["Structural Frame", "Drive Assembly", "Control Module", "Power Module"]
const CONES = ["Lyra", "Orion", "Carina", "Vela", "Cygnus"]
const CLUES = ["Short transit · weak clock match", "Dense field · strong spectral match", "Long transit · clear pulsar fix", "Sparse field · possible relay echo", "Obscured stars · strong clock match"]
const ROLES = ["Refining", "Research", "Observation", "Fabrication"]
const POSTS = ["Iron", "Core", "Array", "Works"]
const FINDS = { "Core":Vector2(-470,-1100), "Array":Vector2(2180,1450), "Works":Vector2(-790,930) }
const SALVAGE = {"Array":Vector2(2000,253),"Core":Vector2(1080,385),"Works":Vector2(1590,745)}
const OUTER = Vector2(-1760, 285)
const RANGE_LIMIT = 1450.0
const CHAPTERS = ["III   /   THE SISTERS","IV   /   INDEPENDENCE","V   /   THE LAST RECORD","VI   /   DEPARTURE","LOCAL WATCH"]
const ARCHIVE = [
	"17:42:11   •   Mess deck\n“Leave the kettle on. I have one more walk around the ring.”",
	"17:44:02   •   Flight deck\n“Bring every worker home. All of them.”\nA fleet recall runs across every channel.",
	"17:44:12   •   Engineering\nReactor telemetry ends mid-frame. Five controllers continue transmitting. Cause of failure unknown.",
	"Navigation archive   •   Recovery complete\nStellar reference catalogue intact. Origin coordinates corrupted. Five possible bearings for Earth survive.",
]
const KIT = ["Reinforced hull", "Asterion drive & navigation", "Sensor & comms array", "Compact refinery", "General-purpose Autofactory", "Power, fuel & drone berths"]
const KIT_COST = [[2,0,0,0],[0,1,0,0],[0,0,1,0],[1,1,0,0],[1,0,1,0],[0,0,0,2]]

static func projects() -> Array:
	var list := []
	list.append(order(0,"place","Array","Restore the Sensor Array","Choose a site for the recovered dish. Its relay lets the refinery keep directing workers while you travel."))
	list.append(order(0,"place","Core","Recover the Research Core","The CPU survived inside a sealed compartment. Place its new housing. A worker will extract the core."))
	list.append(order(0,"find","Core","Trace a repeating pulse","Follow the bearing and install a recovered control module and drive. The survivor can read the damaged archive."))
	list.append(order(0,"study","Plans","Decode fabrication drawings","The core contains assembly drawings. Recover the design before dismantling the machine shop."))
	list.append(order(0,"place","Works","Rebuild the Autofactory","Choose a site for the surviving tooling. Its sealed feedstock includes refined copper and silicon."))
	list.append(order(0,"find","Array","Investigate a moving echo","A faint return beyond the wreck repeats our call sign. Carry a repair set to its source."))
	list.append(order(0,"find","Works","Follow the last distress call","The fifth controller is running on reserve power. Take the last avionics set."))
	list.append(order(1,"place","Solar","Restore the power grid","Deploy Asterion’s folded solar wings. Daylight can sustain the settlement after the reactor runs dry.",[1,0,0,1]))
	list.append(order(1,"place","Cu","Build the copper refinery","Queue the missing parts, then position the new line. Use the recovered stock to bootstrap production.",[2,1,1,1]))
	list.append(order(1,"place","Si","Build the silicon refinery","Circuit assembly needs processed silicon. Connect the last dedicated line.",[2,1,1,1]))
	list.append(order(1,"place","Depot","Expand storage","A second platform doubles the capacity of each refined stockpile. Workers anchor it at your chosen site.",[2,0,0,1]))
	list.append(order(1,"place","Works II","Open a second Autofactory","Each line builds one part at a time. Both draw from your priority queue.",[2,1,1,1]))
	list.append(order(1,"fleet","First","Manufacture a new worker","This one has never heard a human voice. Queue a complete set, then start assembly.",[1,1,1,1]))
	list.append(order(1,"place","Relay I","Extend control west","Place the first repeater inside the highlighted overlap. Each array carries the control signal onward.",[1,0,1,1]))
	list.append(order(1,"place","Relay II","Reach the outer belt","Chain a second relay to cover the ice and ore beyond the inner field.",[1,0,1,1]))
	list.append(order(1,"survey","Belt","Survey the outer belt","Lead the first mining run. The ice holds enough reaction mass for all four expeditions."))
	list.append(order(1,"place","Outpost","Commission a remote mine","Anchor a collector by the outer belt. Workers will bring back fuel and metals over the relay chain.",[2,1,1,1]))
	list.append(order(1,"place","Compute","Expand local computation","Distribute each sister’s control routines across a new processor bank. The station must run when they undock.",[1,0,3,2]))
	for i in ARCHIVE.size():
		list.append(order(2,"archive",str(i),"Reconstruct flight record 0%d" % (i+1),"Recover another damaged sector of the bridge recorder. Read the transcript in the archive."))
	list.append(order(2,"study","Yard plans","Insight  /  Ship construction","Four modular interstellar cores survived. We can adapt them. The tools to manufacture another are beyond us."))
	list.append(order(3,"place","Yard","Build a shipyard","Choose a berth for the expedition vessels. Leave room for the cradle and the four outfitting docks.",[4,2,2,2]))
	list.append(order(3,"strip","Hull","Recover the propulsion bank","Strip the remaining hull in sections. Preserve four drive cores, navigation packages and the nameplate."))
	list.append(order(3,"fleet","Fleet","Raise five crews","Equip ten workers for each expedition and ten for home. Production continues while you manage the queues.",[1,1,1,1]))
	for i in 4:
		list.append(order(3,"fit",POSTS[i],"Refit ACD-00%d" % (i+2),"Transfer local duties to the processor bank. Install the six expedition systems and load ten workers.",[4,2,2,2]))
	list.append(order(3,"place","Beacon","Establish the watch","Anchor the long-range beacon. The four will search. You will listen here in case the humans return.",[1,0,1,1]))
	list.append(order(3,"place","Memorial","A plate of little value","“There is no operational reason to preserve the nameplate. I would like to.” Choose a site or store the plate."))
	list.append(order(3,"chart","Chart","Choose four bearings","Assign each sister a different search cone. One bearing will remain unsearched."))
	list.append(order(3,"launch","Launch","Release the expedition","Confirm the destinations. The sisters will leave one by one. Local production will stay online."))
	list.append(order(4,"watch","Watch","Await human contact","The Asterion is gone. Your sisters are searching. Keep the beacon lit and the home network running."))
	return list

static func order(chapter: int, kind: String, key: String, title: String, body: String, cost := [0,0,0,0]) -> Dictionary:
	return {"chapter":chapter,"kind":kind,"key":key,"title":title,"body":body,"cost":cost}

static func bill(counts: Array) -> Vector3i:
	var total := Vector3i.ZERO
	for i in 4:
		total += RECIPE[i] * int(counts[i])
	return total
