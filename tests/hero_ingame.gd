extends Node
# In-game look at the hero: third-person and front showcase views in the garage.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0, true).timeout
	for t in get_tree().get_nodes_in_group("__none__"): pass
	var title := main.get_node_or_null("TitleScreen")
	for c in main.get_children():
		if c is TitleScreen:
			c.deployed.emit(); c.queue_free()
	await get_tree().create_timer(2.5, true).timeout
	var p: DeadZonePlayer = main.get_node("Player")
	for i in 2:
		p.toggle_view()
		Input.action_press("move_forward")
		await get_tree().create_timer(1.6, true).timeout
		Input.action_release("move_forward")
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/ingame_%d.png" % i)
		print("shot ", i, " view=", p.view_mode)
		await get_tree().create_timer(0.6, true).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/ingame_%d_idle.png" % i)
	get_tree().quit()
