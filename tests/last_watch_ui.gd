extends SceneTree

const UI = preload("res://reboot.gd")
var view: UI
func _initialize() -> void:
	call_deferred("test")

func test() -> void:
	view = load("res://reboot.tscn").instantiate()
	root.add_child(view)
	await process_frame
	view.set_physics_process(false)
	view.jump_button.pressed.emit()
	await process_frame
	var c := view.state.colony
	var panel := view.operations
	assert(c.enabled and panel.visible and view.map.visible)
	assert(view.active_hud.visible==false and panel.action.visible)
	view.network_button.pressed.emit()
	assert(view.network)
	while c.current().kind!="watch":
		var n := c.step
		var job := c.current()
		view.refresh()
		view.map.queue_redraw()
		await process_frame
		await process_frame
		if job.kind=="find":
			panel.naming.text = "Echo "+str(n)
		if job.key=="Fleet":
			panel.edit_queue(0,5)
			panel.edit_queue(0,-1)
			assert(c.queue[0]==4)
			panel.prioritize(1)
			assert(c.priority[0]==1)
		assert(panel.size.x<=380 and panel.size.y>500)
		if job.kind=="chart":
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = Vector2((view.map.size.x-370)*0.5,view.map.size.y*0.46-120)
			view.map._gui_input(click)
			assert(c.sisters[0].cone==0)
			panel.choose(1)
			panel.choose(2)
			panel.choose(3)
		if panel.order.visible:
			panel.order.pressed.emit()
		if n==0:
			panel.preview.pressed.emit()
			view.left_command(c.nodes.Iron)
			assert(panel.placing)
			view.left_command(panel.suggested)
			assert(not panel.placing)
		for f in 24000:
			if n!=c.step:
				break
			if not c.project_running and c.status().is_empty():
				view.refresh()
				assert(panel.action.visible and not panel.action.disabled)
				panel.action.pressed.emit()
			if f in [5,80,300,500]:
				panel.switch([0,1,2,3][[5,80,300,500].find(f)])
				view.refresh()
				view.map.queue_redraw()
				await process_frame
				panel.switch(0)
			view.state.tick(0.1,0,0)
		assert(n!=c.step)
	view.refresh()
	await process_frame
	assert(c.sisters[1].name=="Echo 2" and c.sisters[3].name=="Echo 6")
	assert(panel.progress.text.contains("Unsearched"))
	assert(panel.progress.text.contains("HUMAN CONTACT"))
	assert(view.map.get_tree()!=null)
	print("PASS: first-iron entry, placement, production orders, galaxy map, launch and last contact HUD")
	quit()
