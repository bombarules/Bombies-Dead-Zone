class_name Nav
extends RefCounted

# Runtime navigation mesh for each location, so the horde paths around cars, pillars,
# turbines and tunnel walls instead of walking into them. Baked once when a location
# loads (from its static collision), on the level's own NavigationRegion3D, so it goes
# away with the level. Things that change during play (barricades, barrels) are left out
# of the bake so their gaps stay walkable once they're gone.

const CELL := 0.25

static func bake(level: Node3D) -> void:
	var nm := NavigationMesh.new()
	nm.cell_size = CELL
	nm.cell_height = 0.25        # must match the navigation map
	nm.agent_radius = 0.45
	nm.agent_height = 1.6
	nm.agent_max_climb = 0.35
	nm.agent_max_slope = 42.0
	nm.region_min_size = 4.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	# temporarily lift out anything that can be destroyed or opened
	var hidden: Array[CollisionShape3D] = []
	for n in level.find_children("*", "CollisionShape3D", true, false):
		var cs: CollisionShape3D = n
		var body := cs.get_parent()
		if body != null and (body.is_in_group("destructible") or body.is_in_group("barricade")) and not cs.disabled:
			cs.disabled = true
			hidden.append(cs)
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, level)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	for cs in hidden:
		cs.disabled = false
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	region.navigation_mesh = nm
	level.add_child(region)

# Next point to walk toward on the way from `from` to `to` (or `to` itself if there's no mesh).
static func next_point(world: World3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := world.navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(map, from, to, true)
