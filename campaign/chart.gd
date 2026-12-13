extends RefCounted
const Plan = preload("res://campaign/plan.gd")
const Colony = preload("res://campaign/settlement.gd")
const MINT = Color("#89ebd2")
const BLUE = Color("#82c9f5")
const GOLD = Color("#f9ba70")
const SLATE = Color("#425461")
const WHITE = Color("#dfeae7")
const SHADE = Color("#111d23")
const SHIPS = [MINT,GOLD,BLUE,Color("#cdadff")]
const TILE = Color("#62767c")

static func overlay(m, state) -> void:
	var p: Vector2 = m.screen_point(state.player)
	var r: float = state.COMMS_RANGE*m.zoom
	m.draw_circle(p,r,Color(BLUE,0.038))
	m.draw_arc(p,r,0,TAU,144,Color(BLUE,0.8),1.6,true)
	m.write(Vector2(25,m.size.y-48),"BLUE  /  Controller range     •     GREEN  /  Station links",BLUE,13)
	var c: Colony = state.colony
	if c.enabled:
		var prior: Vector2 = c.nodes.Intake
		for id in ["Intake","Array","Relay I","Relay II"]:
			if c.nodes.has(id):
				var loc: Vector2 = m.screen_point(c.nodes[id])
				m.draw_circle(loc,r,Color(MINT,0.033))
				m.draw_arc(loc,r,0,TAU,144,Color(MINT,0.6),1.3,true)
				if id!="Intake":
					m.draw_dashed_line(m.screen_point(prior),loc,MINT,1.5,6.0)
				if id!="Array":
					prior = c.nodes[id]

static func paint(m, state) -> void:
	var c: Colony = state.colony
	var ui = m.game.operations
	if c.current().kind=="chart":
		galaxy(m,c,ui)
		return
	m.sync_matter_visuals(state)
	var z: float = m.zoom
	# Remove sections from the actual eroded hull as each salvage flight lands.
	if c.sections>0:
		var tex: Texture2D = m.wreck_texture if m.wreck_texture!=null else m.hull
		var ratio := c.sections/16.0
		var scale := Vector2(ratio,1.0)
		m.draw_texture_rect_region(tex,Rect2(m.screen_point(state.HULL_BOUNDS.position),state.HULL_BOUNDS.size*scale*z),Rect2(Vector2.ZERO,tex.get_size()*scale))
	m.draw_ore_field()
	m.draw_industrial_structures(state)
	if m.game.network or c.current().key.begins_with("Relay"):
		overlay(m,state)
	if c.nodes.has("Relay I"):
		var center: Vector2 = m.screen_point(Plan.OUTER)
		for i in 44:
			if c.outer==Vector3i.ZERO and c.ice==0:
				break
			var rock := center + Vector2.from_angle(i*2.4)*sqrt(float(i))*16*z
			m.draw_circle(rock,maxf(1.5,(5+i%10)*z),SLATE if i%4 else BLUE)
		m.write(center+Vector2(-52,86*z+16),"OUTER BELT   /   %d ICE" % c.ice,BLUE,12)
	var hub: Vector2 = m.screen_point(c.nodes.Store)
	for id in c.nodes:
		if id in ["Memorial","Store","Relay I","Relay II","Outpost"]:
			continue
		var end: Vector2 = m.screen_point(c.nodes[id])
		m.draw_line(hub,end,Color("#354747"),maxf(1,5*z),true)
		m.draw_line(hub,end,Color("#ab9568"),1.0,true)
	for r in c.traffic.values():
		if r.level == 0:
			continue
		var a: Vector2 = m.screen_point(r.src)
		var b: Vector2 = m.screen_point(r.dst)
		var width: float = (4+4*r.level)*z
		m.draw_line(a,b,SHADE,width+2,true)
		m.draw_line(a,b,SLATE,width,true)
		m.draw_line(a,b,Color("#8b9a90"),maxf(1.0,width*0.2),true)
		var normal := a.direction_to(b).orthogonal()
		var count := int(a.distance_to(b)/maxf(12,32*z))
		for i in range(1,count):
			var pt := a.lerp(b,float(i)/count)
			var rib := normal*width*(0.68+0.28*sin(i*2.3))
			m.draw_line(pt-rib,pt+rib,TILE,maxf(1,2*z))
	if c.clad>0:
		var path: PackedVector2Array = state.industry.cable_route
		for i in range(1,path.size()):
			var a: Vector2 = m.screen_point(path[i-1])
			var b: Vector2 = m.screen_point(path[i])
			m.draw_line(a,b,SLATE,minf(c.clad,14)*z,true)
			m.draw_line(a,b,MINT,1,true)
	for id in c.nodes:
		var pos: Vector2 = c.nodes[id]
		match id:
			"Iron": m.draw_refinery_assembly(pos,Color.WHITE)
			"Intake": m.draw_collection_fixture(state)
			"Store","Depot": m.draw_platform(pos,MINT,1.0,true)
			"Reactor": pass
			_: facility(m,id,m.screen_point(pos),z,c)
	for w in c.workers:
		if w.berth>=0:
			continue
		var p: Vector2 = m.screen_point(w.p)
		if w.kind!="":
			var dst: Vector2 = m.screen_point(w.dst if w.stage else w.src)
			if m.game.network:
				m.draw_line(p,dst,Color(MINT,0.13),1,true)
			if w.wait>0 and w.kind in ["build","strip","mine","outer"]:
				m.draw_arc(p,8,0,TAU*w.wait/3.5,20,GOLD,2)
		m.draw_worker_light(w.p,w.v.angle(),true,w.cargo!=Vector3i.ZERO or (w.kind in ["build","strip","ice"] and w.stage==1))
	for i in 4:
		var s: Dictionary = c.sisters[i]
		if s.state in ["gone","lost"]:
			continue
		var loc: Vector2 = m.screen_point(s.p)
		if s.fit>0:
			var angle := c.bearing(s.cone) if s.state=="leaving" else -PI*0.5
			vessel(m,loc,angle,z,s,SHIPS[i],c.elapsed)
		else:
			m.reticle(loc,SHIPS[i],8)
			m.draw_circle(loc,3,SHIPS[i])
		if z>0.72 or s.state in ["leaving","returning"]:
			m.write(loc+Vector2(11,-9),s.name,SHIPS[i],12)
	for id in c.nodes:
		var p: Vector2 = m.screen_point(c.nodes[id])
		if z<0.42 and not id in ["Array","Outpost","Relay I","Relay II","Yard","Beacon","Memorial"]:
			continue
		var tag: String = {"Works":"Autofactory", "Works II":"Autofactory II", "Core":"Research", "Memorial":"MCV ASTERION", "Yard":"Shipyard"}.get(id,id)
		m.write(p+Vector2(-22,57*z+14),tag,GOLD if id=="Memorial" else WHITE,12)
	if state.has_destination:
		m.draw_dashed_line(m.screen_point(state.player),m.screen_point(state.destination),Color(MINT,0.5),1.2,7.0)
	m.draw_controller(state)
	m.draw_arc(m.screen_point(state.player),state.SENSOR_RANGE*z,0,TAU,72,Color(MINT,0.43),1,true)
	var job := c.current()
	if job.kind in ["place","survey","find"]:
		var dest: Vector2 = c.target_site if c.project_running else (ui.suggested if job.kind=="place" else c.hint(state))
		var p: Vector2 = m.screen_point(dest)
		m.reticle(p,GOLD,24+sin(c.elapsed*2)*3)
		m.write(p+Vector2(29,-19),job.key.to_upper() if job.kind=="place" else "SIGNAL",GOLD,13)
		if ui.placing:
			var here: Vector2 = m.get_local_mouse_position()
			var err := c.placement_error(state,m.world_point(here))
			m.draw_circle(here,72*z,Color(MINT if err=="" else GOLD,0.28))
			m.write(here+Vector2(20,22),err if err!="" else "ANCHOR",GOLD if err!="" else MINT,13)
	m.draw_scale_ruler()

static func slab(m, p: Vector2, size: Vector2, shade: Color, edge: Color) -> void:
	var box := Rect2(p-size*0.5,size)
	m.draw_rect(box,shade)
	m.draw_rect(box,edge,false,1.0)

static func facility(m,id: String,p: Vector2,z: float,c: Colony) -> void:
	var tint := MINT
	if id in ["Cu","Yard","Works","Works II"]:
		tint = GOLD
	if id in ["Array","Relay I","Relay II","Beacon"]:
		for i in 3:
			m.draw_arc(p, (18+i*10)*z,-2.65,-0.49,36,Color(BLUE,0.85),1.6,true)
		m.draw_line(p,p+Vector2(0,-46)*z,WHITE,2)
		for i in 3:
			m.draw_line(p,p+Vector2.from_angle(PI/6+i*TAU/3)*24*z,TILE,4*z)
		m.draw_circle(p,10*z,SLATE)
		m.draw_circle(p,3*z+1,BLUE)
		var pulse := fposmod(c.elapsed*0.4,1.0)
		m.draw_arc(p, (44+100*pulse)*z,0,TAU,56,Color(BLUE,0.6*(1-pulse)),1.1,true)
	elif id=="Solar":
		for i in 2:
			for j in 5:
				slab(m,p+Vector2((j-2)*27,(i-0.5)*40)*z,Vector2(25,36)*z,Color("#26405c"),BLUE)
		m.draw_line(p-Vector2(72,0)*z,p+Vector2(72,0)*z,WHITE,2)
	elif id=="Yard":
		slab(m,p,Vector2(306,22)*z,SLATE,WHITE)
		for i in 5:
			slab(m,p+Vector2((i-2)*74,27)*z,Vector2(10,108)*z,SHADE,TILE)
			for j in 5:
				m.draw_circle(p+Vector2((i-2)*74,j*22-18)*z,2,GOLD)
	elif id=="Memorial":
		slab(m,p,Vector2(40,16)*z,Color("#875a34"),GOLD)
		m.draw_circle(p-Vector2(0,15)*z,2,WHITE)
	else:
		slab(m,p,Vector2(104,62)*z,SHADE,TILE)
		for j in 5:
			var col := p+Vector2((j-2)*20,0)*z
			slab(m,col,Vector2(16,84-14*(j%2))*z,SLATE,TILE)
			m.draw_line(col-Vector2(4,30)*z,col+Vector2(4,-30)*z,tint,1.4,true)
		slab(m,p,Vector2(73,15)*z,SHADE,tint)
		m.draw_circle(p+Vector2(28*sin(c.elapsed),0)*z,2,tint)

static func vessel(m,p: Vector2,a: float,z: float,s: Dictionary,tint: Color,time: float) -> void:
	m.draw_set_transform(p,a,Vector2.ONE*z)
	m.draw_colored_polygon(PackedVector2Array([Vector2(-38,-13),Vector2(20,-13),Vector2(46,0),Vector2(20,13),Vector2(-38,13)]),TILE)
	for i in range(1,s.fit):
		slab(m,Vector2(i*12-40,0),Vector2(9,34),SLATE,tint)
	if s.state=="leaving":
		for y in [-7,7]:
			m.draw_line(Vector2(-36,y),Vector2(-68-11*sin(time*14),y),BLUE,5,true)
	m.draw_set_transform(Vector2.ZERO)

static func galaxy(m,c: Colony,ui) -> void:
	var w: float = m.size.x-370
	var mid := Vector2(w*0.5,m.size.y*0.46)
	var rad := minf(w*0.36,m.size.y*0.31)
	for i in 600:
		var p := mid + Vector2.from_angle(i*2.4)*sqrt(float(i))*rad*0.048
		m.draw_circle(p,0.5+abs(sin(i))*0.7,Color(WHITE,0.48))
	for r in 4:
		m.draw_arc(mid,rad*(r+1)*0.25,0,TAU,100,Color(TILE,0.6),1,true)
	for i in 5:
		var tint := GOLD
		var caption: String = Plan.CONES[i]
		for j in 4:
			if c.sisters[j].cone==i:
				tint = SHIPS[j]
				caption += "  /  "+c.sisters[j].name
		var a := c.bearing(i)
		var poly := PackedVector2Array([mid])
		for j in 25:
			poly.append(mid+Vector2.from_angle(a-0.32+j*0.64/24)*rad)
		poly.append(mid)
		m.draw_colored_polygon(poly,Color(tint,0.16))
		m.draw_polyline(poly,tint,1.2,true)
		var at := mid+Vector2.from_angle(a)*rad*0.77
		m.write(at-Vector2(30,0),"%02d  %s" % [i+1,caption],tint,14)
	m.draw_circle(mid,6,WHITE)
	m.write(Vector2(30,38),"LOCAL GALAXY   /   POSSIBLE EARTH BEARINGS",MINT,17)
	m.write(Vector2(30,m.size.y-99),"Select a sister, then a cone. Selecting an occupied cone swaps routes.",WHITE,14)
	for i in 5:
		m.write(Vector2(30+(i%3)*(w-50)/3,m.size.y-64+28*(i/3)),"%02d  %s" % [i+1,Plan.CLUES[i]],SOFT_COLOR,12)

const SOFT_COLOR = Color("#a0b7c1")

static func click(m, p: Vector2) -> void:
	var w: float = m.size.x-370
	var rel := p-Vector2(w*0.5,m.size.y*0.46)
	var rad := minf(w*0.36,m.size.y*0.31)
	if rel.length()<12 or rel.length()>rad+14:
		return
	for i in 5:
		if absf(angle_difference(m.game.state.colony.bearing(i),rel.angle()))<0.35:
			m.game.operations.choose(i)
			return
