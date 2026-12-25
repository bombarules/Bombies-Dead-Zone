extends Node
# Wide establishing views of each new location, to compare with its concept board.
const VIEWS := {
	"sewer": [Vector3(5.5, 3.6, -9.0), Vector3(0, 0, -20.0)],
	"power": [Vector3(0, 7.5, 15.5), Vector3(0, 1.5, -4.0)],
	"overpass": [Vector3(6.5, 4.0, 4.0), Vector3(-2, 1.0, -22.0)],
	"barricade": [Vector3(13, 7, 15), Vector3(0, 0.5, 0)],
}
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var game: DeadZone = main.get_node("Game")
	await get_tree().create_timer(1.0).timeout
	for loc in VIEWS:
		await game._load_location(DeadZone.LOCATIONS.find(loc), false)
		game.state = "fighting"
		game.spawn_queue.clear()
		var p := game.player
		var sp: Vector3 = game.level.get_player_spawn()
		for i in 6:
			game._spawn(["shambler", "runner", "shambler", "tank", "spitter", "screamer"][i], game.level.random_spawn_point(sp, 5.0))
		await get_tree().create_timer(4.0).timeout
		var cam := Camera3D.new()
		cam.fov = 62
		get_tree().root.add_child(cam)
		cam.global_position = VIEWS[loc][0]
		cam.look_at(VIEWS[loc][1], Vector3.UP)
		cam.current = true
		game.hud.visible = false
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/lv_%s.png" % loc)
		cam.queue_free()
		game.hud.visible = true
		p.camera.current = true
		for b in get_tree().get_nodes_in_group("bombie"):
			b.queue_free()
	get_tree().quit()
