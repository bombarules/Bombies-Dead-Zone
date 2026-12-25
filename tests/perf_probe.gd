extends Node
# Frame-time probe: each location with 12 Bombies on screen, third person.
#   xvfb-run -a godot --rendering-driver opengl3 res://tests/perf_probe.tscn   (DZ_LOW=1 for the phone path)
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var game: DeadZone = main.get_node("Game")
	await get_tree().create_timer(1.0).timeout
	var out := []
	for loc in DeadZone.LOCATIONS:
		await game._load_location(DeadZone.LOCATIONS.find(loc), false)
		game.state = "fighting"
		game.spawn_queue.clear()
		var p := game.player
		if p.view_mode != "tps":
			p.toggle_view()
		p.global_position = game.level.get_player_spawn()
		for i in 12:
			game._spawn(["shambler", "runner", "tank"][i % 3], game.level.random_spawn_point(p.global_position, 5.0))
		await get_tree().create_timer(1.5).timeout
		var t0 := Time.get_ticks_usec()
		var n := 0
		while n < 90:
			await get_tree().process_frame
			n += 1
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
		out.append("%s %.1fms" % [loc, ms])
		for b in get_tree().get_nodes_in_group("bombie"):
			b.queue_free()
	print("[PERF] ", ("LOW " if Perf.low else "FULL "), " | ".join(out), "  draw calls n/a")
	get_tree().quit()
