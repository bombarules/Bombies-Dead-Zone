extends Node
# Bakes each location's nav mesh and reports bake time and a path across it.
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var game: DeadZone = main.get_node("Game")
	await get_tree().create_timer(0.5).timeout
	for loc in DeadZone.LOCATIONS:
		var t0 := Time.get_ticks_msec()
		await game._load_location(DeadZone.LOCATIONS.find(loc), false)
		await get_tree().create_timer(0.6).timeout
		var reg: NavigationRegion3D = game.level.get_node_or_null("NavRegion")
		var polys: int = reg.navigation_mesh.get_polygon_count() if reg != null else -1
		var a: Vector3 = game.level.get_player_spawn()
		var b: Vector3 = game.level.boss_spawn_point(a)
		var map := get_viewport().world_3d.navigation_map
		print("  map iter=", NavigationServer3D.map_get_iteration_id(map), " active=", NavigationServer3D.map_is_active(map), " regions=", NavigationServer3D.map_get_regions(map).size(), " reg map ok=", reg.get_navigation_map() == map if reg else false, " closest=", NavigationServer3D.map_get_closest_point(map, a), " verts=", reg.navigation_mesh.get_vertices().size(), " regpos=", reg.global_position, " inside=", reg.is_inside_tree(), " enabled=", reg.enabled)
		var path := NavigationServer3D.map_get_path(get_viewport().world_3d.navigation_map, b, a, true)
		var plen := 0.0
		for i in range(1, path.size()):
			plen += path[i].distance_to(path[i - 1])
		print("[NAV] %s load+bake %dms polys=%d path pts=%d len=%.1f straight=%.1f end=%s" % [loc, Time.get_ticks_msec() - t0, polys, path.size(), plen, a.distance_to(b), str(path[path.size() - 1]) if path.size() > 0 else "-"])
	get_tree().quit()
