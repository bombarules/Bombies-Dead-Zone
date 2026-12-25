extends Node
# Screenshots of the content without playing through:
#   DZ_NOTITLE=1 xvfb-run -a godot --rendering-driver opengl3 res://tests/scene_shots.tscn
# DZ_SHOTS=garage,sewer,... limits which sections run.
var game: DeadZone
var main: Node
var only: Array = []

func _ready() -> void:
	if OS.has_environment("DZ_SHOTS"):
		only = OS.get_environment("DZ_SHOTS").split(",")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	game = main.get_node("Game")
	await _w(1.5)
	game.state = "fighting"            # keep the director from spawning waves on its own
	game.spawn_queue.clear()
	var p := game.player
	if _on("garage"):
		p.global_position = Vector3(0, 1.0, 12)
		p.rotation.y = 0.0
		p.toggle_view()                    # third person
		await _w(0.6)
		_spawn("runner", Vector3(-3, 0.1, 5))
		_spawn("spitter", Vector3(3.5, 0.1, 3))
		_spawn("screamer", Vector3(0.5, 0.1, 1))
		var m := _spawn("shambler", Vector3(-1.2, 0.1, 6.5))
		await _w(1.4)
		m.mutate()
		await _w(1.2)
		await _shot("s01_garage_fight")
		_clear()
		var boss := _spawn("boss", Vector3(1.5, 0.1, 2))
		await _w(1.5)
		await _shot("s02_boss")
		boss.queue_free()
		p.toggle_view()                    # front view
		await _w(1.0)
		await _shot("s03_front")
		p.toggle_view()                    # back to first person
	if _on("weapons"):
		# the survivor, third person: pistol up, then the machete swing
		p.global_position = Vector3(0, 1.0, 12)
		p.rotation.y = 0.0
		game.state = "intermission"
		while p.member != "survivor":
			game.request_swap()
			await _w(0.3)
		game.state = "fighting"
		if p.view_mode != "tps":
			p.toggle_view()
		p.aiming = true
		await _w(1.0)
		await _shot("s04_survivor_pistol")
		p.aiming = false
		p.switch_weapon()
		await _w(0.6)
		p._swing_t = 0.25
		p._hero_rig.swing = 0.25
		await _w(0.03)
		await _shot("s05_survivor_machete")
		p.toggle_view()
		p.toggle_view()                    # first person machete
		await _w(0.5)
		await _shot("s06_machete_fps")
		p.switch_weapon()
		await _w(0.6)
		await _shot("s06b_pistol_fps")
		# engineer's acid sprayer stream
		game.state = "intermission"
		while p.member != "engineer":
			game.request_swap()
			await _w(0.3)
		game.state = "fighting"
		p.switch_weapon()
		_spawn("shambler", Vector3(0.3, 0.1, 6.5))
		await _w(0.8)
		p.set_firing(true)
		await _w(0.5)
		await _shot("s07_acid_sprayer")
		p.set_firing(false)
		_clear()
		# cover behind a car, third person
		p.switch_weapon()
		p.global_position = Vector3(-6, 1.0, 11.2)
		p.rotation.y = 0.0
		await _w(0.4)
		p.toggle_cover()
		p.toggle_view()
		await _w(1.0)
		await _shot("s08_cover")
		p.toggle_cover()
		p.toggle_view()
		p.toggle_view()
	for loc in ["sewer", "factory", "power", "overpass", "barricade"]:
		if not _on(loc):
			continue
		await game._load_location(DeadZone.LOCATIONS.find(loc), false)
		await _w(0.6)
		game.state = "fighting"
		game.spawn_queue.clear()
		if p.view_mode != "tps":
			p.toggle_view()
		var sp: Vector3 = game.level.get_player_spawn()
		p.global_position = sp
		p.rotation.y = 0.0
		p.head.rotation.x = -0.05
		for i in 5:
			game._spawn(["shambler", "runner", "shambler", "tank", "spitter"][i], game.level.random_spawn_point(p.global_position, 6.0))
		await _w(2.6)
		await _shot("s_%s_a" % loc)
		await _w(1.6)
		await _shot("s_%s_b" % loc)
		_clear()
		if loc == "power":
			for i in 3:
				var g: Dictionary = game.level.gens[i]
				game.level.work_gen(i, 99.0)
			game._apply_env()
			await _w(2.5)
			await _shot("s_power_lit")
		if loc == "barricade":
			p.toggle_view()
			p.toggle_view()      # front view of the fort
			await _w(1.0)
			await _shot("s_barricade_front")
	get_tree().quit()

func _on(sec: String) -> bool:
	return only.is_empty() or sec in only

func _clear() -> void:
	for b in get_tree().get_nodes_in_group("bombie"):
		b.queue_free()

func _spawn(t: String, pos: Vector3) -> Bombie:
	return game._spawn(t, pos)

func _w(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/%s.png" % n)
	print("shot ", n)
