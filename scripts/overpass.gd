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
	_add_mesh(road, Vector3(0, 0.01, zc), _asphalt)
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
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = Color(0.1, 0.09, 0.08)
	burnt.roughness = 0.9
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
	for i in spots.size():
		var sp: Array = spots[i]
		var car: StaticBody3D = Destructibles.AlarmCar.new() if i in [0, 3] else StaticBody3D.new()
		car.position = sp[0] + Vector3(0, 0.0, 0)
		car.rotation.y = sp[1]
		var bm := BoxMesh.new()
		bm.size = Vector3(1.9, 0.7, 4.4)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = _rust if i % 2 == 0 else burnt
		mi.position = Vector3(0, 0.55, 0)
		car.add_child(mi)
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(1.7, 0.55, 2.2)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = bm2
		mi2.material_override = _rust if i % 2 == 0 else burnt
		mi2.position = Vector3(0, 1.15, -0.2)
		car.add_child(mi2)
		var col := CollisionShape3D.new()
		var cs := BoxShape3D.new()
		cs.size = Vector3(2.0, 1.5, 4.5)
		col.shape = cs
		col.position = Vector3(0, 0.75, 0)
		car.add_child(col)
		add_child(car)
		if i == 2 or i == 5:
			_fire(sp[0] + Vector3(0, 1.4, 0), 1.1)
	# jack-knifed truck
	_add_box(Vector3(2.5, 2.8, 4.0), Vector3(4.5, 1.4, -22.0), _rust, true, -0.4)
	_add_box(Vector3(2.5, 3.2, 9.0), Vector3(1.5, 1.6, -27.5), _rust, true, 0.9)
	# concrete barriers down the median
	for z: float in [-8.0, -10.5, -36.0, -38.5, -52.0, -58.0]:
		_add_box(Vector3(0.6, 1.0, 2.2), Vector3(0, 0.5, z), _concrete, true, randf_range(-0.2, 0.2))

func _fire(p: Vector3, size: float) -> void:
	var flame := Fx.glow_mat(Color(1.0, 0.45, 0.1), 5.0, 0.9)
	for k in 3:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.35 * size
		cm.height = 1.1 * size
		mi.mesh = cm
		mi.material_override = flame
		mi.position = p + Vector3(randf_range(-0.4, 0.4), 0.4 * size, randf_range(-0.4, 0.4))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	if p.y < -5.0 and not Perf.decor_light():
		return                      # distant street fires: flames only on phones
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.18)
	l.light_energy = 3.0 * size
	l.omni_range = 7.0 * size
	l.position = p + Vector3(0, 1.0, 0)
	add_child(l)
	_fires.append([l, 3.0 * size, randf() * 10.0])
	if not Perf.low:
		var sm := CPUParticles3D.new()
		sm.amount = 16
		sm.lifetime = 4.0
		sm.preprocess = 4.0
		sm.direction = Vector3(0.3, 1, 0)
		sm.spread = 12.0
		sm.initial_velocity_min = 1.0
		sm.initial_velocity_max = 2.0
		sm.gravity = Vector3(0.6, 0.4, 0)
		sm.scale_amount_min = 1.0
		sm.scale_amount_max = 2.5
		var qm := QuadMesh.new()
		qm.size = Vector2(1.2, 1.2) * size
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.albedo_color = Color(0.1, 0.1, 0.1, 0.35)
		qm.material = mm
		sm.mesh = qm
		sm.position = p + Vector3(0, 1.2, 0)
		add_child(sm)

func _build_city() -> void:
	# the burning city below and beyond: streets, blocks, fires, smoke
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color(0.12, 0.12, 0.12)
	ground.roughness = 0.95
	var gp := PlaneMesh.new()
	gp.size = Vector2(240, 240)
	_add_mesh(gp, Vector3(0, GROUND_Y, -30), ground)
	var bld := StandardMaterial3D.new()
	bld.albedo_color = Color(0.2, 0.2, 0.21)
	bld.roughness = 0.9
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
		if rng.randf() < 0.35:
			var wm := BoxMesh.new()
			wm.size = Vector3(w * 0.6, rng.randf_range(0.6, 2.0), 0.2)
			_add_mesh(wm, Vector3(x, GROUND_Y + rng.randf_range(2.0, h - 1.0), z + bm.size.z * 0.5 + 0.12), win)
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
