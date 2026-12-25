class_name OverpassLevel
extends Garage

# The collapsed overpass (concept board: collapsed-overpass.png). Out in the open at last:
# an elevated highway under a grey storm sky, the city burning below, smoke columns
# leaning in the wind. The deck is choked with wrecks: a burnt-out bus, cars, a jack-knifed
# truck, concrete barriers. There's nowhere for the horde to come from but up: Bombies
# haul themselves over the railings from the streets below, all along both edges.
# Three waves, the Brute, then down the off-ramp gate.

const DECK_HALF := 9.0
const Z_START := 12.0
const Z_END := -74.0
const GROUND_Y := -14.0

var _asphalt: StandardMaterial3D
var _concrete: Material
var _dark: Material
var _rust: Material
var _fires: Array = []          # [OmniLight3D, base energy]

func _ready() -> void:
	_concrete = _make_material(_concrete_texture(), 0.12, 0.8, 0.0)
	_dark = _make_material(_concrete_texture(true), 0.12, 0.85, 0.0)
	_rust = _make_material(_rust_texture(), 0.25, 0.8, 0.15)
	_asphalt = StandardMaterial3D.new()
	_asphalt.albedo_color = Color(0.17, 0.17, 0.18)
	_asphalt.roughness = 0.85
	_build_deck()
	_build_wrecks()
	_build_city()
	_build_exit_gate()
	_flicker_base = 1.2
	_flicker_light = OmniLight3D.new()       # a sparking street lamp on the deck
	_flicker_light.light_color = Color(1.0, 0.75, 0.45)
	_flicker_light.omni_range = 10.0
	_flicker_light.position = Vector3(-DECK_HALF + 0.6, 5.0, -20.0)
	add_child(_flicker_light)
	_build_barrels([Vector3(-6.5, 0, -8.0), Vector3(6.8, 0, -27.0), Vector3(6.2, 0, -27.6), Vector3(-7.0, 0, -50.0), Vector3(2.0, 0, -61.0)])
	Atmos.haze(self, Vector3(0, 2.0, (Z_START + Z_END) * 0.5), Vector3(DECK_HALF * 2.0 + 10.0, 3.0, Z_START - Z_END), Color(0.55, 0.55, 0.56), 26, 0.07)
	# smoke drifting up from below the deck
	Atmos.haze(self, Vector3(0, -6.0, (Z_START + Z_END) * 0.5), Vector3(60.0, 8.0, Z_START - Z_END), Color(0.25, 0.24, 0.23), 18, 0.12)

# --- level interface -------------------------------------------------------------
func level_name() -> String:
	return "overpass"

func intro_text() -> String:
	return "THE COLLAPSED OVERPASS — they climb up from the streets"

func intro_art() -> String:
	return "res://assets/ui/locations/collapsed-overpass.jpg"

func get_player_spawn() -> Vector3:
	return Vector3(2.0, 1.0, Z_START - 4.0)

func get_mate_spawn() -> Vector3:
	return Vector3(-2.0, 0.05, Z_START - 4.0)

func water_y() -> float:
	return -100.0

func in_water(_p: Vector3) -> bool:
	return false

func env_settings() -> Dictionary:
	return {"bg": Color(0.3, 0.31, 0.33), "ambient": Color(0.62, 0.63, 0.66), "ambient_energy": 0.75,
		"fog": Color(0.34, 0.34, 0.36), "fog_density": 0.022, "sun": Color(0.75, 0.75, 0.78), "sun_energy": 0.55}

func exit_point() -> Vector3:
	return Vector3(0, 0, Z_END + 2.0)

func boss_spawn_point(away_from: Vector3) -> Vector3:
	# the Brute climbs up out of the smoke well away from you
	var z := clampf(away_from.z - 22.0, Z_END + 6.0, Z_START - 6.0)
	if absf(z - away_from.z) < 12.0:
		z = clampf(away_from.z + 20.0, Z_END + 6.0, Z_START - 6.0)
	return Vector3(DECK_HALF + 1.2, -2.0, z)

func random_spawn_point(near: Vector3, min_dist: float) -> Vector3:
	# a point just outside the railings, within striking range of the squad
	for tries in 12:
		var side := -1.0 if randf() < 0.5 else 1.0
		var z := clampf(near.z + randf_range(-26.0, 22.0), Z_END + 4.0, Z_START - 3.0)
		var p := Vector3(side * (DECK_HALF + 1.2), -2.0, z)
		if Vector2(p.x - near.x, p.z - near.z).length() >= min_dist:
			return p
	return Vector3(DECK_HALF + 1.2, -2.0, near.z - 15.0)

# climbing over the railing: up the outside of the deck, over the top, onto the road
func spawn_climb(p: Vector3) -> Dictionary:
	var to := Vector3(signf(p.x) * (DECK_HALF - 1.4), 0.05, p.z)
	return {"from": p, "via": Vector3(signf(p.x) * (DECK_HALF + 0.1), 1.35, p.z), "to": to, "time": 1.6}

func _process(delta: float) -> void:
	super._process(delta)
	for f in _fires:
		(f[0] as OmniLight3D).light_energy = f[1] * (0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.011 + f[2]) * sin(Time.get_ticks_msec() * 0.0073 + f[2] * 2.0))

# --- building --------------------------------------------------------------------
func _build_deck() -> void:
	var length := Z_START - Z_END
	var zc := (Z_START + Z_END) * 0.5
	_add_box(Vector3(DECK_HALF * 2.0 + 1.0, 1.2, length), Vector3(0, -0.6, zc), _concrete)
	var road := BoxMesh.new()
	road.size = Vector3(DECK_HALF * 2.0 - 0.4, 0.02, length)
	_add_mesh(road, Vector3(0, 0.01, zc), Props.asphalt_mat())
	# lane markings
	var lane_m := StandardMaterial3D.new()
	lane_m.albedo_color = Color(0.7, 0.66, 0.5)
	lane_m.roughness = 0.8
	for x: float in [-3.0, 3.0]:
		var z := Z_START - 2.0
		while z > Z_END + 2.0:
			var dash := BoxMesh.new()
			dash.size = Vector3(0.14, 0.01, 2.0)
			_add_mesh(dash, Vector3(x, 0.025, z), lane_m)
			z -= 5.0
	# railings: low concrete wall with a steel rail on top
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(0.35, 0.9, length), Vector3(sx * (DECK_HALF + 0.15), 0.45, zc), _dark)
		_add_box(Vector3(0.1, 0.1, length), Vector3(sx * (DECK_HALF + 0.15), 1.25, zc), _rust, false)
		var z2 := Z_START
		while z2 > Z_END:
			_add_box(Vector3(0.08, 0.4, 0.08), Vector3(sx * (DECK_HALF + 0.15), 1.05, z2), _rust, false)
			z2 -= 2.5
		# invisible guard so nobody walks off the deck (the low wall alone is hoppable)
		var guard := StaticBody3D.new()
		var gc := CollisionShape3D.new()
		var gs := BoxShape3D.new()
		gs.size = Vector3(0.3, 2.4, length)       # starts above the wall: bullets still reach climbers
		gc.shape = gs
		guard.add_child(gc)
		guard.position = Vector3(sx * (DECK_HALF + 0.15), 2.8, zc)
		guard.collision_layer = 1
		add_child(guard)
	# back wall of wreckage closing the start of the deck
	_add_box(Vector3(DECK_HALF * 2.0, 2.4, 1.6), Vector3(0, 1.2, Z_START + 0.4), _rust, true, 0.05)
	# support piers down to the ground
	var z3 := Z_START - 6.0
	while z3 > Z_END:
		_add_box(Vector3(3.0, -GROUND_Y - 1.2, 2.2), Vector3(0, (GROUND_Y - 1.2) * 0.5, z3), _dark, false)
		_add_box(Vector3(DECK_HALF * 2.0, 1.0, 2.6), Vector3(0, -1.7, z3), _dark, false)
		z3 -= 18.0
	# overhead sign gantry
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(0.35, 6.0, 0.35), Vector3(sx * (DECK_HALF - 0.4), 3.0, -34.0), _rust)
	_add_box(Vector3(DECK_HALF * 2.0, 0.5, 0.5), Vector3(0, 6.0, -34.0), _rust, false)
	var sign_m := StandardMaterial3D.new()
	sign_m.albedo_color = Color(0.08, 0.25, 0.14)
	sign_m.roughness = 0.5
	_add_box(Vector3(5.0, 1.8, 0.1), Vector3(-3.5, 5.0, -34.1), sign_m, false)
	_add_box(Vector3(4.0, 1.8, 0.1), Vector3(3.8, 5.0, -34.1), sign_m, false, 0.08)
	# street lamps along the edges
	for z: float in [-6.0, -20.0, -48.0, -62.0]:
		var sx2 := -1.0 if int(z) % 4 == 0 else 1.0
		_add_box(Vector3(0.14, 5.2, 0.14), Vector3(sx2 * (DECK_HALF - 0.3), 2.6, z), _rust, false)
		_add_box(Vector3(1.4, 0.1, 0.25), Vector3(sx2 * (DECK_HALF - 0.9), 5.2, z), _rust, false)

func _build_wrecks() -> void:
	var burnt := Props._car_paint("burnt")
	# the bus: burnt-out, slewed across two lanes
	var bus := _add_box(Vector3(2.6, 3.0, 11.0), Vector3(-2.5, 1.5, -15.0), burnt, true, 0.35)
	var win_m := StandardMaterial3D.new()
	win_m.albedo_color = Color(0.02, 0.02, 0.02)
	for k in 5:
		var w := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.65, 0.9, 1.4)
		w.mesh = bm
		w.material_override = win_m
		w.position = Vector3(0, 0.6, -4.0 + k * 2.0)
		bus.add_child(w)
	_fire(Vector3(-2.0, 3.2, -16.0), 1.6)
	# cars
	var spots := [[Vector3(5.5, 0, -4.0), 0.2], [Vector3(-6.0, 0, -28.0), -0.5], [Vector3(3.0, 0, -40.0), 1.3],
		[Vector3(-4.0, 0, -45.0), 0.1], [Vector3(6.0, 0, -55.0), -0.2], [Vector3(-5.5, 0, -66.0), 0.9]]
	var kinds := ["red", "burnt", "grey", "blue", "white", "burnt"]
	for i in spots.size():
		var sp: Array = spots[i]
		Props.car(self, sp[0], sp[1], kinds[i], 300 + i, i in [0, 3])
		if i == 1 or i == 5:
			_fires_add(Props.fire(self, sp[0] + Vector3(0, 0.9, 0), 1.1))
	# jack-knifed truck
	_add_box(Vector3(2.5, 2.8, 4.0), Vector3(4.5, 1.4, -22.0), _rust, true, -0.4)
	_add_box(Vector3(2.5, 3.2, 9.0), Vector3(1.5, 1.6, -27.5), _rust, true, 0.9)
	# scorch marks and debris on the road
	var scorch := StandardMaterial3D.new()
	scorch.albedo_texture = Props.soft_tex()
	scorch.albedo_color = Color(0.02, 0.02, 0.02, 0.85)
	scorch.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var drng := RandomNumberGenerator.new()
	drng.seed = 61
	for k in 14:
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE * drng.randf_range(1.5, 4.0)
		var mi := _add_mesh(qm, Vector3(drng.randf_range(-7.5, 7.5), 0.03, drng.randf_range(Z_END + 4, Z_START - 4)), scorch)
		mi.rotation.x = -PI * 0.5
	for k in 40:
		_add_box(Vector3(drng.randf_range(0.15, 0.6), drng.randf_range(0.05, 0.25), drng.randf_range(0.15, 0.7)),
			Vector3(drng.randf_range(-8.0, 8.0), 0.08, drng.randf_range(Z_END + 3, Z_START - 3)), _concrete if k % 3 else _rust, false, drng.randf() * TAU)
	# concrete barriers down the median
	for z: float in [-8.0, -10.5, -36.0, -38.5, -52.0, -58.0]:
		_add_box(Vector3(0.6, 1.0, 2.2), Vector3(0, 0.5, z), _concrete, true, randf_range(-0.2, 0.2))

func _fire(p: Vector3, size: float) -> void:
	var far := p.y < -5.0
	_fires_add(Props.fire(self, p, size, true, not far or Perf.decor_light()))

func _fires_add(l: OmniLight3D) -> void:
	if l != null:
		_fires.append([l, l.light_energy, randf() * 10.0])

func _build_city() -> void:
	# the burning city below and beyond: streets, blocks, fires, smoke
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color(0.12, 0.12, 0.12)
	ground.roughness = 0.95
	var gp := PlaneMesh.new()
	gp.size = Vector2(240, 240)
	_add_mesh(gp, Vector3(0, GROUND_Y, -30), ground)
	var bld := Props.facade_mat(0.1, Color(0.24, 0.23, 0.22))
	var win := Fx.glow_mat(Color(1.0, 0.55, 0.2), 1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 70:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(16.0, 110.0)
		var z := rng.randf_range(-150.0, 60.0)
		var h := rng.randf_range(6.0, 42.0)
		var w := rng.randf_range(8.0, 18.0)
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, rng.randf_range(8.0, 18.0))
		_add_mesh(bm, Vector3(x, GROUND_Y + h * 0.5, z), bld)

	# chimneys
	for i in 5:
		var cm := CylinderMesh.new()
		cm.top_radius = 1.2
		cm.bottom_radius = 1.8
		cm.height = 46.0
		_add_mesh(cm, Vector3(rng.randf_range(-90, 90) if i != 2 else -60.0, GROUND_Y + 23.0, rng.randf_range(-160, -90)), bld)
	# fires in the streets
	for i in 9:
		var side := -1.0 if i % 2 == 0 else 1.0
		var fp := Vector3(side * rng.randf_range(14.0, 50.0), GROUND_Y + 0.5, rng.randf_range(-90.0, 20.0))
		_fire(fp, rng.randf_range(2.0, 3.5))

func _build_exit_gate() -> void:
	# a toll / checkpoint gate across the off-ramp end
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(DECK_HALF - 1.2, 3.6, 0.8), Vector3(sx * (DECK_HALF * 0.5 + 0.6), 1.8, Z_END + 0.6), _rust)
	_make_exit(Vector3(0, 0, Z_END + 0.6), 0.0)
	_add_box(Vector3(DECK_HALF * 2.0 + 1.0, 3.0, 1.0), Vector3(0, 1.5, Z_END - 0.6), _dark)
