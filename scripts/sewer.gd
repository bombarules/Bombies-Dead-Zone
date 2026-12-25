class_name SewerLevel
extends Garage

# The flooded sewer (concept board: flooded-sewer-ambush.png). A long main channel of
# deep green water between raised concrete ledges, crossed by two side channels that run
# off into big outflow pipes slick with glowing slime. It is dark: a few dying lamps, the
# red of the emergency lights, the green of the slime, and your flashlight. Bombies come
# at you out of the side tunnels and straight up out of the water. Deep water is slow
# (waist deep); the ledges are dry but narrow. Three waves, the Brute, then the ladder out.

const X_HALF := 6.5             # tunnel walls
const CH_HALF := 2.5            # main channel half-width at the top of the banks
const BED_Y := -0.6             # channel bed
const SURFACE_Y := -0.12        # water surface
const Z_START := 8.0
const Z_END := -70.0
const JUNCTIONS := [-18.0, -44.0]
const SIDE_LEN := 15.0          # side channels run out to x = +-15
const CEIL := 5.0

var _concrete: Material
var _dark: Material
var _slime: StandardMaterial3D
var _pipe_mat: StandardMaterial3D

func _ready() -> void:
	_concrete = _make_material(_concrete_texture(), 0.2, 0.28, 0.08)       # wet: glossy
	_dark = _make_material(_concrete_texture(true), 0.2, 0.32, 0.05)
	var rust := _make_material(_rust_texture(), 0.25, 0.8, 0.15)
	_slime = Fx.glow_mat(Color(0.25, 0.9, 0.15), 1.6)
	_pipe_mat = StandardMaterial3D.new()
	_pipe_mat.albedo_color = Color(0.2, 0.2, 0.18)
	_pipe_mat.roughness = 0.5
	_pipe_mat.metallic = 0.3
	_build_tunnel()
	_build_side_tunnels()
	_build_details(rust)
	_build_ribs(rust)
	_build_junction_dressing(rust)
	_build_sewer_lights()
	_make_exit(Vector3(4.5, 0, Z_END + 0.4), 0.0)
	# ladder rungs up beside the exit hatch
	for i in 8:
		_add_box(Vector3(0.9, 0.06, 0.06), Vector3(2.4, 0.4 + i * 0.4, Z_END + 0.35), rust, false)
	_build_barrels([Vector3(5.6, 0, -8.0), Vector3(-5.6, 0, -30.0), Vector3(-5.5, 0, -30.8), Vector3(5.7, 0, -55.0)])
	for lp in _light_spots:
		Atmos.shaft(self, lp[0] + Vector3(0, 0.1, 0), lp[1], 4.6, 1.8, 0.11)
	Atmos.haze(self, Vector3(0, 1.4, (Z_START + Z_END) * 0.5), Vector3(12, 2.4, Z_START - Z_END), Color(0.32, 0.42, 0.3), 22, 0.07)
	# low mist lying on the water
	Atmos.haze(self, Vector3(0, 0.15, (Z_START + Z_END) * 0.5), Vector3(5, 0.3, Z_START - Z_END), Color(0.45, 0.55, 0.42), 18, 0.12)
	spawn_points.clear()
	for zc: float in JUNCTIONS:
		for sx: float in [-1.0, 1.0]:
			spawn_points.append(Vector3(sx * (SIDE_LEN - 1.6), BED_Y, zc))     # out of the pipes
	var z := Z_START - 6.0
	while z > Z_END + 4.0:
		spawn_points.append(Vector3(randf_range(-1.0, 1.0), BED_Y, z))          # up out of the water
		z -= 6.0

# --- level interface -------------------------------------------------------------
func level_name() -> String:
	return "sewer"

func intro_text() -> String:
	return "THE FLOODED SEWER — they come up out of the water"

func intro_art() -> String:
	return "res://assets/ui/locations/flooded-sewer-ambush.jpg"

func get_player_spawn() -> Vector3:
	return Vector3(4.4, 1.0, Z_START - 3.0)

func get_mate_spawn() -> Vector3:
	return Vector3(-4.4, 0.05, Z_START - 3.0)

func water_y() -> float:
	return SURFACE_Y

func _in_channel(p: Vector3) -> bool:
	if absf(p.x) < CH_HALF and p.z < Z_START and p.z > Z_END:
		return true
	for zc: float in JUNCTIONS:
		if absf(p.z - zc) < CH_HALF and absf(p.x) < SIDE_LEN:
			return true
	return false

func in_water(p: Vector3) -> bool:
	return _in_channel(p) and p.y < SURFACE_Y + 0.05

func wade_factor(p: Vector3) -> float:
	if not in_water(p):
		return 1.0
	return 0.6 if p.y < BED_Y + 0.25 else 0.8     # waist deep in the middle

func env_settings() -> Dictionary:
	return {"bg": Color(0.01, 0.015, 0.012), "ambient": Color(0.36, 0.46, 0.38), "ambient_energy": 0.62,
		"fog": Color(0.06, 0.09, 0.06), "fog_density": 0.034, "sun": Color(0.45, 0.6, 0.48), "sun_energy": 0.22}

func exit_point() -> Vector3:
	return Vector3(4.5, 0, Z_END + 1.8)

func boss_spawn_point(away_from: Vector3) -> Vector3:
	var best: Vector3 = spawn_points[0]
	for i in 4:
		if spawn_points[i].distance_to(away_from) > best.distance_to(away_from):
			best = spawn_points[i]
	return best

# Ambushes: close but not on top of you, ahead and behind, out of pipes and water.
func random_spawn_point(near: Vector3, min_dist: float) -> Vector3:
	var c: Array[Vector3] = []
	for p in spawn_points:
		var d := p.distance_to(near)
		if d >= min_dist and d < 30.0:
			c.append(p)
	if c.is_empty():
		return spawn_points[randi() % spawn_points.size()]
	return c[randi() % c.size()]

# Side tunnels are dead ends: anyone in one walks out along it to the main channel first.
func nav_waypoint(from: Vector3, to: Vector3) -> Vector3:
	if absf(from.x) > X_HALF - 0.6 and absf(to.x) < X_HALF:
		for zc: float in JUNCTIONS:
			if absf(from.z - zc) < CH_HALF + 2.0:
				return Vector3(signf(from.x) * (CH_HALF - 0.5), from.y, zc)
	return to

# Bombies spawned in the water surface out of it; those from the pipes crawl out.
func spawn_climb(p: Vector3) -> Dictionary:
	if absf(p.x) > SIDE_LEN - 2.5:
		var inward := Vector3(-signf(p.x) * 2.2, 0, 0)
		return {"from": p + Vector3(-inward.x * 0.6, 0.9, 0), "to": p + inward, "time": 1.3}
	return {"from": p - Vector3(0, 1.9, 0), "to": p, "time": 1.5}

# --- building --------------------------------------------------------------------
func _ledge(x0: float, x1: float, z0: float, z1: float, bank_sides: Array) -> void:
	# Raised walkway (top at y = 0) with sloped concrete banks down to the bed on the
	# listed sides ("+x", "-x", "+z", "-z") so you can wade in and climb back out.
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var h := -BED_Y
	_add_box(Vector3(absf(x1 - x0), h, absf(z1 - z0)), Vector3(cx, BED_Y + h * 0.5, cz), _concrete)
	var run := 1.0
	var slope_len := sqrt(run * run + h * h)
	var ang := atan2(h, run)
	for side in bank_sides:
		var body: StaticBody3D
		match side:
			"+x":
				body = _add_box(Vector3(slope_len, 0.25, absf(z1 - z0)), Vector3(maxf(x0, x1) + run * 0.5, BED_Y + h * 0.5 - 0.1, cz), _dark)
				body.rotation.z = -ang
			"-x":
				body = _add_box(Vector3(slope_len, 0.25, absf(z1 - z0)), Vector3(minf(x0, x1) - run * 0.5, BED_Y + h * 0.5 - 0.1, cz), _dark)
				body.rotation.z = ang
			"+z":
				body = _add_box(Vector3(absf(x1 - x0), 0.25, slope_len), Vector3(cx, BED_Y + h * 0.5 - 0.1, maxf(z0, z1) + run * 0.5), _dark)
				body.rotation.x = ang
			"-z":
				body = _add_box(Vector3(absf(x1 - x0), 0.25, slope_len), Vector3(cx, BED_Y + h * 0.5 - 0.1, minf(z0, z1) - run * 0.5), _dark)
				body.rotation.x = -ang

func _build_tunnel() -> void:
	var length := Z_START - Z_END
	var zc := (Z_START + Z_END) * 0.5
	# channel bed under everything (side tunnels included)
	_add_box(Vector3(SIDE_LEN * 2.0 + 2.0, 1.0, length + 2.0), Vector3(0, BED_Y - 0.5, zc), _dark)
	_add_box(Vector3(X_HALF * 2.0 + 1.0, 0.6, length + 2.0), Vector3(0, CEIL + 0.3, zc), _dark, false)
	# end walls
	_add_box(Vector3(X_HALF * 2.0 + 1.0, CEIL - BED_Y, 1.0), Vector3(0, (CEIL + BED_Y) * 0.5, Z_START + 0.5), _dark)
	_add_box(Vector3(X_HALF * 2.0 + 1.0, CEIL - BED_Y, 1.0), Vector3(0, (CEIL + BED_Y) * 0.5, Z_END - 0.5), _dark)
	# ledges + walls, split by the side channels
	var cuts: Array = [Z_START]
	for j: float in JUNCTIONS:
		cuts.append(j + CH_HALF + 1.0)
		cuts.append(j - CH_HALF - 1.0)
	cuts.append(Z_END)
	for i in range(0, cuts.size(), 2):
		var za: float = cuts[i]
		var zb: float = cuts[i + 1]
		for sx: float in [-1.0, 1.0]:
			var banks: Array = ["-x" if sx > 0 else "+x"]
			if i > 0:
				banks.append("+z")
			if i + 2 < cuts.size():
				banks.append("-z")
			var xa := sx * (CH_HALF + 1.0)
			_ledge(xa, sx * X_HALF, za, zb, banks)
			_add_box(Vector3(1.0, CEIL - BED_Y, absf(za - zb)), Vector3(sx * (X_HALF + 0.5), (CEIL + BED_Y) * 0.5, (za + zb) * 0.5), _dark)
			# grime stripe along the wall at the waterline
			var stripe := BoxMesh.new()
			stripe.size = Vector3(0.05, 0.5, absf(za - zb))
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.08, 0.12, 0.05)
			sm.roughness = 0.2
			_add_mesh(stripe, Vector3(sx * (X_HALF - 0.02), 0.3, (za + zb) * 0.5), sm)
	_water_plane(Vector2(SIDE_LEN * 2.0, length), Vector3(0, SURFACE_Y, zc), Color(0.1, 0.2, 0.08, 0.82), Color(0.02, 0.05, 0.02, 0.94))

func _build_side_tunnels() -> void:
	for zc: float in JUNCTIONS:
		for sx: float in [-1.0, 1.0]:
			var x_mid := sx * (X_HALF + SIDE_LEN) * 0.5
			var len_x := SIDE_LEN - X_HALF
			# side tunnel walls + roof
			for sz: float in [-1.0, 1.0]:
				_add_box(Vector3(len_x, CEIL - BED_Y, 1.0), Vector3(x_mid, (CEIL + BED_Y) * 0.5, zc + sz * (CH_HALF + 1.5)), _dark)
			_add_box(Vector3(len_x, 0.6, CH_HALF * 2.0 + 3.0), Vector3(x_mid, CEIL + 0.3, zc), _dark, false)
			# end wall with the big outflow pipe
			_add_box(Vector3(1.0, CEIL - BED_Y, CH_HALF * 2.0 + 3.0), Vector3(sx * (SIDE_LEN + 0.5), (CEIL + BED_Y) * 0.5, zc), _dark)
			var ring := TorusMesh.new()
			ring.inner_radius = 1.35
			ring.outer_radius = 1.75
			ring.rings = 24
			ring.ring_segments = 10
			var rmi := _add_mesh(ring, Vector3(sx * (SIDE_LEN - 0.1), 0.9, zc), _pipe_mat)
			rmi.rotation.z = PI * 0.5
			var hole := CylinderMesh.new()
			hole.top_radius = 1.4
			hole.bottom_radius = 1.4
			hole.height = 0.2
			var blk := StandardMaterial3D.new()
			blk.albedo_color = Color(0.0, 0.0, 0.0)
			var hmi := _add_mesh(hole, Vector3(sx * (SIDE_LEN + 0.05), 0.9, zc), blk)
			hmi.rotation.z = PI * 0.5
			# slime dribbling down from the pipe mouth and around it
			for k in 5:
				var drip := BoxMesh.new()
				drip.size = Vector3(0.06, randf_range(0.8, 2.2), randf_range(0.15, 0.4))
				_add_mesh(drip, Vector3(sx * (SIDE_LEN - 0.04), randf_range(0.0, 2.2), zc + randf_range(-2.2, 2.2)), _slime)
			var gl := OmniLight3D.new()
			gl.light_color = Color(0.3, 1.0, 0.25)
			gl.light_energy = 2.2
			gl.omni_range = 6.5
			gl.position = Vector3(sx * (SIDE_LEN - 1.5), 1.2, zc)
			add_child(gl)

func _build_details(rust: Material) -> void:
	# pipes running along the walls, a gantry over each junction, grates, debris
	for sx: float in [-1.0, 1.0]:
		var pipe := CylinderMesh.new()
		pipe.top_radius = 0.22
		pipe.bottom_radius = 0.22
		pipe.height = Z_START - Z_END
		pipe.radial_segments = 10
		var pmi := _add_mesh(pipe, Vector3(sx * (X_HALF - 0.35), 3.6, (Z_START + Z_END) * 0.5), _pipe_mat)
		pmi.rotation.x = PI * 0.5
		var pipe2 := CylinderMesh.new()
		pipe2.top_radius = 0.12
		pipe2.bottom_radius = 0.12
		pipe2.height = Z_START - Z_END
		var pmi2 := _add_mesh(pipe2, Vector3(sx * (X_HALF - 0.3), 4.2, (Z_START + Z_END) * 0.5), rust)
		pmi2.rotation.x = PI * 0.5
	for zc: float in JUNCTIONS:
		# steel gantry across the channel
		_add_box(Vector3(CH_HALF * 2.0 + 2.0, 0.12, 1.2), Vector3(0, 2.6, zc + CH_HALF + 1.6), rust, false)
		for sx: float in [-1.0, 1.0]:
			_add_box(Vector3(0.14, 2.6, 0.14), Vector3(sx * (CH_HALF + 0.9), 1.3, zc + CH_HALF + 1.6), rust)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for i in 14:
		var sx := -1.0 if rng.randf() < 0.5 else 1.0
		var z := rng.randf_range(Z_END + 4.0, Z_START - 6.0)
		var near_j := false
		for j: float in JUNCTIONS:
			if absf(z - j) < CH_HALF + 2.0:
				near_j = true
		if near_j:
			continue
		_add_box(Vector3(rng.randf_range(0.4, 1.0), rng.randf_range(0.3, 0.7), rng.randf_range(0.4, 1.2)),
			Vector3(sx * rng.randf_range(4.0, 5.8), 0.25, z), rust, true, rng.randf() * TAU)

# concrete arch ribs every few metres, slime streaks under them, sagging cables
func _build_ribs(rust: Material) -> void:
	var z := Z_START - 3.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	while z > Z_END + 2.0:
		var skip := false
		for j: float in JUNCTIONS:
			if absf(z - j) < CH_HALF + 2.0:
				skip = true
		if not skip:
			for sx: float in [-1.0, 1.0]:
				_add_box(Vector3(0.5, CEIL, 0.7), Vector3(sx * (X_HALF - 0.2), CEIL * 0.5, z), _dark, false)
				# haunch: angled block into the ceiling
				var h := _add_box(Vector3(1.6, 0.5, 0.7), Vector3(sx * (X_HALF - 0.8), CEIL - 0.45, z), _dark, false)
				h.rotation.z = sx * 0.6
				if rng.randf() < 0.45:
					var streak := BoxMesh.new()
					streak.size = Vector3(0.04, rng.randf_range(1.0, 3.0), rng.randf_range(0.2, 0.5))
					_add_mesh(streak, Vector3(sx * (X_HALF - 0.47), rng.randf_range(1.5, 3.2), z + rng.randf_range(0.5, 2.0)), _slime)
			_add_box(Vector3(X_HALF * 2.0, 0.5, 0.7), Vector3(0, CEIL - 0.1, z), _dark, false)
		z -= 6.0
	# cables sagging between the pipes
	var cable := StandardMaterial3D.new()
	cable.albedo_color = Color(0.03, 0.03, 0.03)
	for i in 10:
		var cz := rng.randf_range(Z_END + 4.0, Z_START - 4.0)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.02
		cm.height = X_HALF * 2.0
		var mi := _add_mesh(cm, Vector3(0, CEIL - 0.9 - rng.randf() * 0.6, cz), cable)
		mi.rotation.z = PI * 0.5 + rng.randf_range(-0.08, 0.08)

# What the concept board is made of: rusted columns at the junction corners, a railed
# catwalk across each crossing, small outflow pipes along the walls oozing green slime,
# and red caged lanterns.
func _build_junction_dressing(rust: Material) -> void:
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.3, 0.14, 0.08)
	rail.metallic = 0.6
	rail.roughness = 0.55
	for zc: float in JUNCTIONS:
		# rusted steel columns at the four corners of the crossing
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var c := CylinderMesh.new()
				c.top_radius = 0.22
				c.bottom_radius = 0.26
				c.height = CEIL - BED_Y
				c.radial_segments = 12
				var p := Vector3(sx * (CH_HALF + 1.35), (CEIL + BED_Y) * 0.5, zc + sz * (CH_HALF + 1.35))
				var body := StaticBody3D.new()
				body.position = p
				add_child(body)
				var mi := MeshInstance3D.new()
				mi.mesh = c
				mi.material_override = rust
				body.add_child(mi)
				var col := CollisionShape3D.new()
				var cs := CylinderShape3D.new()
				cs.radius = 0.25
				cs.height = c.height
				col.shape = cs
				body.add_child(col)
				# flange bands
				for y: float in [0.6, 2.4, 4.2]:
					var fl := CylinderMesh.new()
					fl.top_radius = 0.3
					fl.bottom_radius = 0.3
					fl.height = 0.1
					_add_mesh(fl, Vector3(p.x, y, p.z), rail)
		# railed catwalk crossing the side channel, above head height
		var cw_y := 2.9
		_add_box(Vector3(1.4, 0.1, CH_HALF * 2.0 + 3.2), Vector3(CH_HALF + 4.2, cw_y, zc), rail, false)
		_add_box(Vector3(1.4, 0.1, CH_HALF * 2.0 + 3.2), Vector3(-CH_HALF - 4.2, cw_y, zc), rail, false)
		for sx: float in [-1.0, 1.0]:
			for side: float in [-0.65, 0.65]:
				_add_box(Vector3(0.05, 0.05, CH_HALF * 2.0 + 3.2), Vector3(sx * (CH_HALF + 4.2) + side, cw_y + 0.95, zc), rail, false)
				var k := -CH_HALF - 1.5
				while k <= CH_HALF + 1.5:
					_add_box(Vector3(0.04, 0.95, 0.04), Vector3(sx * (CH_HALF + 4.2) + side, cw_y + 0.48, zc + k), rail, false)
					k += 1.0
		# red caged lantern on each corner column
		for sx: float in [-1.0, 1.0]:
			var lp := Vector3(sx * (CH_HALF + 1.05), 2.3, zc + CH_HALF + 1.35)
			var lm := BoxMesh.new()
			lm.size = Vector3(0.16, 0.26, 0.16)
			_add_mesh(lm, lp, Fx.glow_mat(Color(1.0, 0.35, 0.12), 3.5))
			var ll := OmniLight3D.new()
			ll.light_color = Color(1.0, 0.38, 0.15)
			ll.light_energy = 1.2
			ll.omni_range = 5.0
			ll.position = lp
			add_child(ll)
	# small outflow pipes along both walls at the waterline, each oozing slime
	var z := Z_START - 9.0
	var pipe_ring := TorusMesh.new()
	pipe_ring.inner_radius = 0.32
	pipe_ring.outer_radius = 0.45
	pipe_ring.rings = 16
	pipe_ring.ring_segments = 8
	var hole := CylinderMesh.new()
	hole.top_radius = 0.34
	hole.bottom_radius = 0.34
	hole.height = 0.08
	var blk := StandardMaterial3D.new()
	blk.albedo_color = Color(0, 0, 0)
	var i := 0
	while z > Z_END + 6.0:
		var near_j := false
		for j: float in JUNCTIONS:
			if absf(z - j) < CH_HALF + 3.0:
				near_j = true
		if not near_j:
			var sx := -1.0 if i % 2 == 0 else 1.0
			var p := Vector3(sx * (X_HALF - 0.03), 0.9, z)
			var r := _add_mesh(pipe_ring, p, _pipe_mat)
			r.rotation.z = PI * 0.5
			var h := _add_mesh(hole, p + Vector3(sx * 0.02, 0, 0), blk)
			h.rotation.z = PI * 0.5
			var drip := BoxMesh.new()
			drip.size = Vector3(0.05, 0.9, 0.3)
			_add_mesh(drip, p + Vector3(-sx * 0.02, -0.55, 0), _slime)
			var pool := CylinderMesh.new()
			pool.top_radius = 0.6
			pool.bottom_radius = 0.6
			pool.height = 0.01
			_add_mesh(pool, Vector3(p.x - sx * 0.5, 0.012, z), _slime)
			if i % 2 == 0:
				var gl := OmniLight3D.new()
				gl.light_color = Color(0.3, 1.0, 0.25)
				gl.light_energy = 0.8
				gl.omni_range = 3.5
				gl.position = p + Vector3(-sx * 0.8, 0.2, 0)
				add_child(gl)
		i += 1
		z -= 7.0

func _build_sewer_lights() -> void:
	# dying caged lamps: dim, far apart; a red emergency light at each junction
	for z in [Z_START - 5.0, -30.0, -57.0]:
		_tube_light(Vector3(4.0 if int(z) % 2 == 0 else -4.0, CEIL - 0.6, z), Color(0.75, 0.85, 0.55), 2.2)
	for zc: float in JUNCTIONS:
		_emergency_lamp(Vector3(-X_HALF + 0.4, 3.4, zc + CH_HALF + 2.2))
	_flicker_base = 0.9
	_flicker_light = _tube_light(Vector3(-4.0, CEIL - 0.6, -44.0), Color(1.0, 0.15, 0.1), _flicker_base)
	# moonlight down the exit shaft
	var shaft_l := OmniLight3D.new()
	shaft_l.light_color = Color(0.6, 0.7, 0.9)
	shaft_l.light_energy = 1.6
	shaft_l.omni_range = 9.0
	shaft_l.position = Vector3(4.0, 4.0, Z_END + 2.0)
	add_child(shaft_l)
	Atmos.shaft(self, Vector3(4.0, CEIL, Z_END + 1.6), Color(0.6, 0.72, 0.95), 5.6, 1.6, 0.16)
