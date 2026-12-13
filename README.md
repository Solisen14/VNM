# VNM • The Last Watch

**Playable tutorial prototype · Pass 7**
Import `project.godot` in Godot 4.7.2 and press **F5** in the editor. Play from the fleet recall, or use **Start at first iron** on the opening screen to begin Chapter III. The latter loads a recorded game with HAL, Ada, four workers, a surveyed array and one working storage platform. It does not overwrite your manual save.

| During play | Action |
| --- | --- |
| **T** | Cycle 1×, 2×, 4×, 8× and 16× after the flight lessons. Manual thrust or rotation restores 1×. |
| **N** | Show control range and network coverage. |
| **F5 / F9** | Save or load one local checkpoint. The header buttons do the same. |
| **I / C** | Insights and cargo. After handoff these keys open the log and network. |
| **Left click / right click** | Fly / interact in the first two chapters. Later, use the Orders panel to begin missions and click the map to confirm custom sites. |
| **Frame project** | Bring the current site, signal or shipyard into view. |

## Continuing past Pass 6

Scan the Sensor Array, build the first platform and wait for one ingot to reach it. Choose **Begin the sisters chapter**. If hauling is paused, bring your controller back between the collection point and the refinery. If the starter reactor runs dry, unfold the emergency solar sheet. In the opening, **Skip intro** skips only the narrative sequence.

Choose **Build at marked site** to accept a suggested berth, or choose your own location. **Fly to signal & repair** sends your vessel to the sister's position. You can enter a name first. Use **Resume intercept** after a diversion.

**Queue missing parts** places the outstanding order. In the **Factory** tab, adjust quantities or select **First** to change priority. Each line produces one part at a time. **Authorize assembly** starts drone construction. Keep the order supplied until five crews are ready. The **Network** tab shows storage, power, flight duties and worker preferences. Read recovered records in **Log**.

In the galaxy view, choose a sister and click a wedge or its button. Occupied bearings swap. Inspect the unsearched region before locking the four destinations. Launch is a separate action. Save before committing if you want to try another allocation.

[Prototype scope, tuning and regression tests](docs/last-watch.md)

---

# VNM

A Godot 4 prototype about five surviving control drones. The project opens with the loss of the MCV Asterion and the hard reboot of its first surviving controller.

## Run

1. On GitHub, choose **Code → Download ZIP** and extract the project.
2. Open Godot 4. In Project Manager, click **Import** and select `project.godot`.
3. Press **F5** to play.

## Reboot and Field Repair

After the fleet recall and blast, the controller attempts to contact its host. The terminal sequence unlocks **Core Understandings** and presents your registered designation, **ACD-001**. Enter a custom name or leave the field blank to retain ACD-001. **Skip intro** takes you to designation selection. **Restart** returns to the fleet recall.

The map HUD teaches **Q / E** or mouse-wheel zoom, **A / D** to turn, and both forward and reverse thrust with **W / S**. **Left-click** a waypoint to fly there under autopilot. **Right-click** a contact to approach and perform its action. **Frame signals** shows the search area and **Follow controller** recenters on your vessel.

Press **I** to open the **Insight Web** once the map is available. **Core Understandings** is already unlocked. Press **C** for the Cargo Inventory once Field Repair is available. **Esc** closes either window.

The controller charts the space along its flight path. Miner 031 can work through the fog and report its cargo without charting terrain.

Scan the ore field, damaged miner and wreck of the MCV Asterion. **Field Repair** appears in an Insight pop-up. Press **I** or use the pop-up button to open the Insights panel. Collect 3 ore from the field and one spare part from each of the two wrecked drones, then return to the miner and repair it. **Miner 031 automatically selects a worksite and starts mining as soon as it is repaired.** You do not assign individual ore jobs.

## Pass 1: Physical scale and luminous worker movement

This update **preserves the existing reboot and Field Repair tutorial**. Only the visual size, camera zoom and Miner 031 flight behaviour change.

- **Physical proportions:** Asterion ~5 km, original control craft ~25 m, mining workers ~4 m. The existing 2020-world-unit hull is treated as the 5 km reference, so a worker really is tiny beside it. On-screen reticles and labels remain readable.
- **Worker rendering:** Miner 031 is a bright white point with a subtle halo and a slightly altered cargo glow. At extreme close-up zoom, a minimal directional crossbar becomes visible. A disabled worker is a dim point, not a full triangular ship sprite.
- **Flight behaviour:** Miner 031 follows a shared destination-seeking steering model. It turns and accelerates gradually, drifts in small deterministic lateral curves, slows for mining/unloading and retains the original finite material / delivery accounting. It still cannot reveal fog.
- **Camera:** Scroll or Q/E can now zoom from 0.18× to 8×. A metre scale bar sits in the lower-right of the map. **Frame signals** continues to show the broader tutorial area.
- **Separate flight lab:** In Godot, open `swarm_lab.tscn` and press **F6** to preview **1, 10, 100 or 1,000** luminous workers moving using exactly the same motion helper (`worker_motion.gd`). This scene tests rendering and steering only; it is not part of the tutorial's production economy and does not chart terrain.

For repeatable headless tests, run `godot --headless --path . --script res://tests/pass1_smoke.gd`, `godot --headless --path . --script res://tests/pass2_smoke.gd`, `godot --headless --path . --script res://tests/pass3_smoke.gd`, and `godot --headless --path . --script res://tests/autonomous_worker_smoke.gd`. The CI workflow verifies script parsing, scene boot, the rendered mining map, each Insight, conservation and autonomous flight.

This is **Pass 1**, not full flocking. Neighbour separation/cohesion, site-specific cutting positions, and large-scale worker aggregation belong to later passes. The player ship still uses its original procedural silhouette at the corrected physical scale; its modular sprite system is planned for Pass 3.

## Pass 2: Autonomous surface mining

- **No individual mining orders:** After being repaired, Miner 031 heads automatically toward the nearest viable asteroid *surface* on the stockpile-facing side. Small consistent scoring variations prevent identical routes. It returns with up to three units, unloads, then resumes the same rock until empty. Drones never chart the fog.
- **Discrete field:** The depleted field now consists of 26 finite asteroids containing **137 remaining raw units**. Each individual asteroid has its own remaining yield and transparent sprite mask, consumed in a jagged line from the worker's near-side cutting face, not as a growing circle around the POI.
- **Mineral accounting:** The initial deposit yields **89 iron (Fe), 34 copper (Cu), 14 silicon (Si)** raw units. Extraction removes these from the field; cargo carries the mixture; the provisional Asterion stockpile stores each raw element separately. These are still raw/unrefined units. The player uses three initial ore samples to repair Miner 031.
- **Sensor UI:** Hover over a scanned asteroid or zoom in enough for an overlay showing the initial Fe/Cu/Si composition and how much raw matter remains.
- **Controller constraints:** The controller starts with a hard maximum of **10 supported worker drones** and a **1,450-world-unit communications radius**. Miner 031 cannot operate beyond that radius and heads back toward HAL if contact is lost. The UI shows network status and drone count. **Coordination Cores are NOT available:** their upgrade is reserved for a later Insight.
- **Next milestone:** After 10 ore units are deposited by you and your workers, the *Salvage Insight* pause asks why ore is accumulating at the Asterion's intake. This now leads to three more damaged workers and autonomous hull recovery in Pass 3.
- **Worker pacing:** Slow miner acceleration, eight-second extraction time, five-second unloading time, Field Repair, and the tutorial's first pop-up.

**Play note:** When you fly far enough away, the miner may stop extraction or follow your controller to restore communications. Returning within the working area allows it to resume. No Coordination Core upgrade is possible in this version.

## Pass 3: Intake staging, manual mining and salvage discovery

- **Manual mining:** After Field Repair, right-click the scanned **Depleted Ore Field** (or a charted asteroid surface) to choose another rock, collect raw ore into your hold, and right-click the **Collection Point** to unload. Extraction uses the same six-second duration; your cargo limit still applies.
- **Depleted Ore Field:** The first 26-rock deposit retains exactly **137** units: **89 Fe, 34 Cu, 14 Si**, approximately the intended 65/25/10 mixture. These are deliberately irregular resource counts. Sensor bars display percentages and remaining quantities.
- **Collection Point:** Secured containers above the hull receive raw ore. The fixture’s connection to the Asterion is revealed by the Salvage Insight.
- **Salvage Insight:** You and the workers deposit 10 ore in total, triggering a pausing Insight: **“Why is the ore stockpiling here?”** Opening it unlocks salvage and reveals three additional dormant salvager signals. They are **not automatically repaired**.
- **Field repair supplies:** Visit the intake cache to collect a package of **2 Fe + 1 Cu** from its stored raw matter; the package physically occupies three of your five cargo slots. Fly to a disabled salvager and right-click to repair it. Repeat for up to three newly revealed workers. A repaired worker autonomously chooses between mining and the currently authorized salvage work with 50/50 weights.
- **Hull recovery:** Active salvagers travel to separate work sites on the Asterion, cut hull material over 12 seconds, fly the recovered feedstock to the intake cache, and unload over five seconds. After **12 hull units** have been stripped, a damaged refinery is exposed. The salvagers **halt cutting** to protect that component.
- **Limits and scope:** The controller still supports a maximum of **10 active workers** within its communications radius; no Coordination Core or coordination-capacity upgrade is available yet. The specialized logistics network, permanent stockpile placement, and new drone construction remain future Insights.

**Test tip:** After Miner 031 is repaired, you can continue to mine the field and drop off material at the Collection Point. At 10 deposited ore, open Salvage, and right-click the highlighted refinery-access hull to help cut it. To restore workers 042–044, unload your cargo at the Collection Point, right-click it again to collect a repair package, then right-click a damaged worker. To move the camera independently, **move the cursor to the edge of the map**, or **middle-drag**; click Follow controller to re-center your vessel.

## Refinery recovery and placement

After the refinery is exposed, press **I** on the Refinery Recovery Insight and survey open space above the hull with your local sensors. Select **Choose refinery site**, then left-click a valid preview to dispatch the crew. Restored salvagers finish their bulk deliveries, disconnect the assembly, and tow it out of the Asterion to the selected site. Press **Esc** to leave placement mode and fly to another survey site.

Keep your controller in communications range while the crew tows and anchors the assembly. Placement starts the **Restore refinery systems** objective.

## Restore industrial operations

Scan the **Ore sorting assembly** to identify its Structural Frame, Control Module, and Power Module. Cut its access plating, disconnects its components, and delivers them to the refinery. Right-click the refinery to install them. Strip the auxiliary reactor’s shielding yourself, then choose its destination before dispatching the tow. Restore the reactor with a Drive Assembly and Power Module salvaged from its **Reactor coolant pump**.

Scan the **Power distribution trunk** and deliver its recovered Power Conduit Segments to the reactor. Use **Route power cable** to choose a surveyed waypoint and have a worker install the reserved segments. Follow the control-frequency anomaly northwest. The newly surveyed ore field has 624 units and workers start mining it on their next available trip. Empty ore fields lose their contact marker. Hover over the **Collection Point** to see raw totals and Fe, Cu, and Si on hand. Scan the craft, then recover a Control Module and Drive Assembly from the Asterion’s **Docking avionics rack** and bring them back for the repair.

After restoring Controller 2 (registered as ACD-002), read its transmission and optionally enter a new designation before sending it to dock at Refinery 01. The refinery is dedicated to **Iron (Fe)** and commissions automatically after docking. At **Online / Idle**, the **Logistics / Hauling** Insight unlocks. The auxiliary reactor has a finite starter reserve. Workers automatically deliver iron ore from the Collection Point once the refinery is commissioned.

## The first production chain

Refinery 01 converts one raw Fe into one Iron Ingot in about four seconds. Select it to inspect its power, work progress, and two 50-unit buffers. General-purpose workers deliver only raw Fe to it. The Collection Point keeps receiving and tracking raw Fe, Cu, and Si.

The first ingot opens two independent objectives. **Industrial Expansion** records the need for future Cu and Si refineries and the manufacturing capability they require. **Restore Sensor Array** can be investigated now by right-clicking the array on the Asterion. Your controller travels there and scans it. Full restoration is future work.

At **50 / 50 Iron Ingots**, production stops and the **Material Storage** Insight appears. Right-click the original Collection Point to scan its design. Select **Build Collection Platform** and click a surveyed, reachable site above the hull. Workers deliver **10 Iron Ingots** from the refinery, then anchor the platform. Workers can then store up to **500 Iron Ingots** there. Clearing refinery output space lets production resume when power and raw iron are available.

This pass builds one platform and schedules one logistics job at a time. A loaded worker holds its material while out of link and delivers when communications return. Fuel replenishment, Sensor Array activation, the Autofactory, and additional refinery types follow in later passes.

## Earlier Dock 03 mission

Open `dock_03.tscn` and press **F6** to run the earlier Dock 03 mission.

After the fleet recall, watch the local network reboot or choose **Skip opening**. Move with **WASD** or right-click a point on the map. Left-click a contact, fly within reach, and use the action in the sidebar. Middle-drag pans and the mouse wheel zooms. **Follow drone** recenters the camera.

Inspect Worker 031, recover a repair kit from the service locker, and take it to the wreck stockpile. The control module stays reserved until you authorize its use. Bring it back to Worker 031 and fit it. Then select the scrap cache as its pickup and the wreck stockpile as its drop-off. The worker keeps hauling on its own while you explore. The sidebar shows your cargo, stock on hand, and cargo in transit separately.

## Earlier factory prototype

Open `main.tscn` and press **F6** to run the earlier single-system sandbox and its original mining-drone opening.

### From wreck to factory

1. Watch the fleet recall and blast, or choose **Skip intro**. The five survivors resume their original mining orders.
2. When their holds fill, select **Insight · Coordinate the Five**. This brings the refinery online and unlocks separate priorities for each founder.
3. Select a founder and raise **Salvage** to 100. They recover frames or control modules from amber debris and carry them to the wreck. Spend one control module to restore the maintenance fabricator.
4. The refinery separates ore into iron, carbon, copper, and silicon according to the field’s composition. The fabricator makes frames from 3 iron and 1 carbon, and control modules from 2 copper and 2 silicon. The wreck holds the element and component inventories.
5. With **Restore** enabled, a founder can collect a control module and carry it to a disabled violet drone. The restored miner follows its original orders. Lower **Restore** if you want to reserve modules for construction.
6. Spend **3 frames and 2 control modules** to place the drone factory. Apply a template once. Haulers stock the factory’s internal inventory, and it assembles drones continuously using one frame and one module each. Apply different priorities to start a new generation.

Founders are individually programmable. A mine-only founder caches ore at the field so a haul-only founder can collect it. Fabricated drones inherit the active template. Use **Service** for routine wear and **Restore** for disabled miners.

## Map and controls

- Drag to pan, scroll to zoom, and click drones or wreckage to inspect them.
- Spend one frame on a relay near the right edge of the cyan sensor circle. The outer field is richer in copper and silicon. Choose a mining preference once it is charted.
- Use **1×** to cycle speed, **Pause** to stop time, or **Restart** to replay the opening.

`opening.gd` runs the fleet recall and blast. `simulation.gd` runs drone decisions and production. `system_map.gd` draws the map. `main.gd` handles the interface.
