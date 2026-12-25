extends Node
# Screenshot of the phone layout (touch controls forced on).
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var game: DeadZone = main.get_node("Game")
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/touch_a.png")
	if OS.has_environment("TOUCH_LOC"):
		await game._load_location(DeadZone.LOCATIONS.find(OS.get_environment("TOUCH_LOC")), false)
		await get_tree().create_timer(1.5).timeout
		game.player.global_position = game.level.gens[0]["panel"] + Vector3(0, 1, 0.8) if OS.get_environment("TOUCH_LOC") == "power" else game.player.global_position
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/touch_b.png")
	get_tree().quit()
