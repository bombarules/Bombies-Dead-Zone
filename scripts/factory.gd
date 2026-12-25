class_name Factory
extends Garage

# The collapsed factory (concept board: collapsed-factory.png): the game's forward-only
# promise. Three halls in a line along -Z. You can only go forward: when you step into
# the next hall the heavy door behind you drops and seals; the door ahead only rises
# once the hall is clear. Machinery lines both walls, the roof has come down in places,
# broken windows let the Bombies pour in, acid pools glow on the wet floor, and a green
# EXIT burns at the far end.

const HALL_W := 18.0
const HALL_H := 9.0
const ROOM_LEN := 22.0
const ROOMS := 3
const Z_START := 4.0                      # back wall (the stairwell you came down)

var current_room: int = 0                 # 1..3 once you are inside one
var _doors: Array[StaticBody3D] = []      # _doors[i] separates room i and room i+1 (i = 1, 2)
var _door_lights: Array[OmniLight3D] = []
var _pools: Array = []                    # [Vector3 centre, radius, acid?]
var _flickers: Array = []
var _concrete: Material
var _dark: Material
var _rust: Material
var _metal: StandardMaterial3D
var _green: StandardMaterial3D

func _ready() -> void:
	_concrete = _make_material(_concrete_texture(), 0.18, 0.6, 0.05)
	_dark = _make_material(_concrete_texture(true), 0.18, 0.75, 0.0)
	_rust = _make_material(_rust_texture(), 0.25, 0.8, 0.15)
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.2, 0.22, 0.2)
	_metal.metallic = 0.7
	_metal.roughness = 0.45
	_green = StandardMaterial3D.new()
	_green.albedo_color = Color(0.26, 0.3, 0.24)      # the olive machine paint in the concept
	_green.roughness = 0.7
	_build_hall()
	for r in range(1, ROOMS + 1):
		_build_room(r)
	_build_exit_end()
	_doors.resize(ROOMS + 1)
	_door_lights.resize(ROOMS + 1)
	for i in range(1, ROOMS):
		_build_divider(i)
	_build_pools()
	var barrels: Array = []
	for r in range(1, ROOMS + 1):
		var z0 := room_z0(r)
		barrels.append(Vector3(-4.5, 0, z0 - 6.0))
		barrels.append(Vector3(-4.0, 0, z0 - 6.7))
		barrels.append(Vector3(4.6, 0, z0 - 15.0))
	_build_barrels(barrels)
	for lp in _light_spots:
		Atmos.shaft(self, lp[0] + Vector3(0, 0.15, 0), lp[1], 6.0, 2.4)
	Atmos.haze(self, Vector3(0, 2.0, (room_z0(1) + room_z1(ROOMS)) * 0.5), Vector3(HALL_W - 2.0, 3.5, ROOM_LEN * ROOMS), Color(0.5, 0.55, 0.5), 30)

# --- level interface ------------------------------------------------------------
func level_name() -> String:
	return "factory"

func mode() -> String:
	return "rooms"

func waves() -> int:
	return ROOMS

func intro_text() -> String:
	return "THE COLLAPSED FACTORY — doors seal behind you"

func intro_art() -> String:
	return "res://assets/ui/locations/collapsed-factory.jpg"

func room_z0(r: int) -> float:          # near edge (towards the start)
	return Z_START - 2.0 - float(r - 1) * ROOM_LEN

func room_z1(r: int) -> float:          # far edge
	return room_z0(r) - ROOM_LEN

func room_center(r: int) -> Vector3:
	return Vector3(0, 0, (room_z0(r) + room_z1(r)) * 0.5)

func room_of(p: Vector3) -> int:
	for r in range(1, ROOMS + 1):
		if p.z <= room_z0(r) + 2.0 and p.z > room_z1(r):
			return r
	return 0

func get_player_spawn() -> Vector3:
	return Vector3(0, 1.0, Z_START - 3.0)

func get_mate_spawn() -> Vector3:
	return Vector3(-2.2, 0.05, Z_START - 2.0)

func water_y() -> float:
	return 0.04

func in_water(p: Vector3) -> bool:
	if p.y > 0.6:
		return false
	for pool in _pools:
		if Vector2(p.x - pool[0].x, p.z - pool[0].z).length() < pool[1]:
			return true
	return false

func exit_point() -> Vector3:
	return Vector3(0, 0, room_z1(ROOMS) + 1.2)

# Bombies pour in from the far end, the broken windows and behind the machines of the
# room you are fighting in.
func random_spawn_point(min_dist_to: Vector3, min_dist: float) -> Vector3:
	var r := maxi(current_room, 1)
	var z0 := room_z0(r)
	var z1 := room_z1(r)
	var cands: Array[Vector3] = [
		Vector3(-6, 0.1, z1 + 1.5), Vector3(6, 0.1, z1 + 1.5), Vector3(0, 0.1, z1 + 1.5),
		Vector3(-8.2, 0.1, lerpf(z0, z1, 0.55)), Vector3(8.2, 0.1, lerpf(z0, z1, 0.55)),
		Vector3(-8.2, 0.1, lerpf(z0, z1, 0.8)), Vector3(8.2, 0.1, lerpf(z0, z1, 0.8)),
	]
	var ok: Array[Vector3] = []
	for c in cands:
		if c.distance_to(min_dist_to) >= min_dist:
			ok.append(c)
	if ok.is_empty():
		return cands[randi() % 3]
	return ok[randi() % ok.size()]

func boss_spawn_point(_away_from: Vector3) -> Vector3:
	return Vector3(0, 0.1, room_z1(ROOMS) + 2.5)

func open_door(i: int) -> void:
	if i < 1 or i >= ROOMS or _doors[i] == null:
		return
	var tw := create_tween()
	tw.tween_property(_doors[i], "position:y", HALL_H - 1.2, 2.2).set_trans(Tween.TRANS_SINE)
	_door_lights[i].light_color = Color(0.2, 1.0, 0.35)

func seal_door(i: int) -> void:
	if i < 1 or i >= ROOMS or _doors[i] == null:
		return
	var tw := create_tween()
	tw.tween_property(_doors[i], "position:y", 2.4, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_door_lights[i].light_color = Color(1.0, 0.1, 0.06)

# --- building -------------------------------------------------------------------
func _build_hall() -> void:
	var z_far := room_z1(ROOMS) - 1.0
	var length := Z_START - z_far
	var zc := (Z_START + z_far) * 0.5
	_add_box(Vector3(HALL_W + 2.0, 1.0, length + 2.0), Vector3(0, -0.5, zc), _concrete)
	# side walls with a high band of broken windows
	for sx: float in [-1.0, 1.0]:
		var x: float = sx * (HALL_W * 0.5 + 0.5)
		_add_box(Vector3(1.0, 4.0, length), Vector3(x, 2.0, zc), _dark)
		_add_box(Vector3(1.0, 1.8, length), Vector3(x, HALL_H - 0.9, zc), _dark)
		var z := Z_START - 3.0
		var k := 0
		while z > z_far + 2.0:
			_window(Vector3(x - sx * 0.45, 5.6, z), sx, k)
			# window pillars
			_add_box(Vector3(1.0, 3.2, 0.8), Vector3(x, 5.6, z - 2.2), _dark)
			z -= 4.4
			k += 1
	_add_box(Vector3(HALL_W + 2.0, HALL_H, 1.0), Vector3(0, HALL_H * 0.5, Z_START + 0.5), _dark)
	_add_box(Vector3(HALL_W + 2.0, HALL_H, 1.0), Vector3(0, HALL_H * 0.5, z_far - 0.5), _dark)
	# sealed stairwell door behind you
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.15, 0.16, 0.15)
	door_mat.metallic = 0.5
	door_mat.roughness = 0.5
	_add_box(Vector3(2.4, 3.4, 0.3), Vector3(0, 1.7, Z_START - 0.1), door_mat)
	# roof: dark slab high above, steel trusses across, some collapsed
	_add_box(Vector3(HALL_W + 2.0, 0.6, length), Vector3(0, HALL_H + 0.3, zc), _dark, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var z2 := Z_START - 4.0
	while z2 > z_far + 2.0:
		var truss := _add_box(Vector3(HALL_W, 0.45, 0.35), Vector3(0, HALL_H - 0.6, z2), _metal, false)
		truss.rotation.z = rng.randf_range(-0.03, 0.03)
		z2 -= 3.3
	# lengthwise girders
	for gx in [-4.5, 4.5]:
		_add_box(Vector3(0.35, 0.5, length), Vector3(gx, HALL_H - 1.0, zc), _metal, false)
	# hanging cables
	for i in 26:
		var cx := rng.randf_range(-8, 8)
		var cz := rng.randf_range(z_far + 2, Z_START - 3)
		var ch := rng.randf_range(1.5, 4.5)
		var cable := _add_mesh(_cyl(0.02, ch), Vector3(cx, HALL_H - 0.8 - ch * 0.5, cz), _metal)
		cable.rotation.z = rng.randf_range(-0.15, 0.15)

func _window(pos: Vector3, sx: float, k: int) -> void:
	# A tall pane of dim blue-grey night outside, some panes smashed through.
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.16, 0.2)
	glass.emission_enabled = true
	glass.emission = Color(0.25, 0.32, 0.42)
	glass.emission_energy_multiplier = 0.55 if k % 3 != 1 else 0.25
	var pane := BoxMesh.new()
	pane.size = Vector3(0.05, 3.0, 3.4)
	_add_mesh(pane, pos, glass)
	# mullions
	for dy in [-0.75, 0.75]:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.08, 0.06, 3.4)
		_add_mesh(bar, pos + Vector3(-sx * 0.02, dy, 0), _metal)
	for dz in [-0.85, 0.85]:
		var bar2 := BoxMesh.new()
		bar2.size = Vector3(0.08, 3.0, 0.06)
		_add_mesh(bar2, pos + Vector3(-sx * 0.02, 0, dz), _metal)
	if k % 2 == 0:
		var spill := OmniLight3D.new()
		spill.light_color = Color(0.45, 0.55, 0.75)
		spill.light_energy = 0.45
		spill.omni_range = 7.0
		spill.position = pos + Vector3(-sx * 1.5, -1.5, 0)
		add_child(spill)

func _build_room(r: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + r
	var z0 := room_z0(r)
	var z1 := room_z1(r)
	# Machinery rows along both walls, a clear but cluttered lane down the middle.
	for sx: float in [-1.0, 1.0]:
		var z := z0 - 2.0
		while z > z1 + 2.5:
			var kind := rng.randi() % 4
			var x: float = sx * rng.randf_range(5.6, 6.6)
			match kind:
				0:
					_lathe(Vector3(x, 0, z), rng.randf_range(-0.1, 0.1))
					z -= 4.6
				1:
					_press(Vector3(x, 0, z))
					z -= 3.4
				2:
					_cabinet(Vector3(sx * 7.8, 0, z), sx)
					_add_box(Vector3(1.2, 0.9, 1.2), Vector3(x - sx * 0.4, 0.45, z - 1.2), _green)
					z -= 3.0
				_:
					_conveyor(Vector3(x, 0, z - 1.5))
					z -= 4.4
	# debris + barrels + crates in the lane (cover)
	for i in 7:
		var p := Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(z1 + 3, z0 - 3))
		match i % 3:
			0:
				var b := _add_box(Vector3(0.6, 0.9, 0.6), p + Vector3(0, 0.45, 0), _rust, true, rng.randf_range(0, TAU))
				b.get_child(0).mesh = _cyl(0.32, 0.9)
			1:
				_add_box(Vector3(1.0, 0.8, 1.0), p + Vector3(0, 0.4, 0), _rust, true, rng.randf_range(0, TAU))
			_:
				var slab := _add_box(Vector3(rng.randf_range(1.5, 2.6), 0.25, 1.0), p + Vector3(0, 0.12, 0), _dark, true, rng.randf_range(0, TAU))
				slab.rotation.z = rng.randf_range(-0.12, 0.12)
	# a collapsed roof beam slanting down into the room
	var beam := _add_box(Vector3(0.45, 0.5, 12.0), Vector3(rng.randf_range(-3.0, 3.0), 4.6, (z0 + z1) * 0.5), _metal, false)
	beam.rotation = Vector3(0.62 if r % 2 == 1 else -0.62, rng.randf_range(-0.4, 0.4), 0)
	# lights: hanging fluorescent tubes (one flickers) + caged red emergency lamps
	var t1 := _tube_light(Vector3(-2.5, HALL_H - 2.2, z0 - 6.0), Color(0.82, 0.92, 1.0), 1.8)
	var t2 := _tube_light(Vector3(2.5, HALL_H - 2.2, z0 - 15.0), Color(0.82, 0.92, 1.0), 1.6)
	t1.omni_range = 14.0
	t2.omni_range = 14.0
	_flickers.append([t2, 1.6, rng.randf() * 10.0])
	_emergency_lamp(Vector3(-HALL_W * 0.5 + 0.2, 4.2, z0 - 10.0 - rng.randf_range(0, 4)))
	_emergency_lamp(Vector3(HALL_W * 0.5 - 0.2, 4.2, z0 - 4.0 - rng.randf_range(0, 4)))
	if r == ROOMS:
		# furnace glow along the last hall
		var furnace := OmniLight3D.new()
		furnace.light_color = Color(1.0, 0.45, 0.15)
		furnace.light_energy = 2.0
		furnace.omni_range = 12.0
		furnace.position = Vector3(-7.0, 1.5, z1 + 6.0)
		add_child(furnace)
		var mouth := BoxMesh.new()
		mouth.size = Vector3(0.2, 1.4, 2.4)
		_add_mesh(mouth, Vector3(-HALL_W * 0.5 + 0.05, 1.0, z1 + 6.0), Fx.glow_mat(Color(1.0, 0.4, 0.1), 3.0))

func _lathe(p: Vector3, rot: float) -> void:
	var b := _add_box(Vector3(1.3, 1.0, 3.4), p + Vector3(0, 0.5, 0), _green, true, rot)
	var head := _add_mesh(_box(Vector3(1.1, 0.7, 0.9)), Vector3(0, 0.85, -1.1), _green)
	head.reparent(b, false)
	var chuck := _add_mesh(_cyl(0.28, 0.4), Vector3(0, 0.85, -0.45), _metal)
	chuck.rotation.x = PI / 2.0
	chuck.reparent(b, false)
	var bed := _add_mesh(_box(Vector3(0.5, 0.15, 2.0)), Vector3(0, 0.58, 0.6), _metal)
	bed.reparent(b, false)

func _press(p: Vector3) -> void:
	_add_box(Vector3(1.6, 2.6, 1.6), p + Vector3(0, 1.3, 0), _green)
	_add_mesh(_box(Vector3(1.9, 0.5, 1.9)), p + Vector3(0, 2.85, 0), _rust)
	_add_mesh(_cyl(0.18, 1.2), p + Vector3(0, 3.6, 0), _metal)
	var lamp := _add_mesh(_box(Vector3(0.14, 0.1, 0.03)), p + Vector3(0, 1.8, 0.82 * (1.0 if p.x < 0 else -1.0)), Fx.glow_mat(Color(1.0, 0.5, 0.1), 2.0))
	lamp.rotation.y = PI / 2.0 if p.x < 0 else -PI / 2.0

func _cabinet(p: Vector3, sx: float) -> void:
	_add_box(Vector3(0.8, 2.0, 1.4), p + Vector3(0, 1.0, 0), _green)
	for i in 3:
		var c := Color(0.2, 1.0, 0.3) if i == 0 else (Color(1.0, 0.55, 0.1) if i == 1 else Color(1.0, 0.1, 0.05))
		_add_mesh(_box(Vector3(0.03, 0.08, 0.12)), p + Vector3(-sx * 0.42, 1.55 - i * 0.15, 0.3), Fx.glow_mat(c, 2.5))

func _conveyor(p: Vector3) -> void:
	_add_box(Vector3(1.4, 0.9, 4.0), p + Vector3(0, 0.45, 0), _metal)
	for i in 6:
		var roller := _add_mesh(_cyl(0.08, 1.3), p + Vector3(0, 0.96, -1.6 + i * 0.64), _rust)
		roller.rotation.z = PI / 2.0
	_add_mesh(_box(Vector3(1.0, 0.6, 0.9)), p + Vector3(0, 1.3, 0.7), _green)

func _build_divider(i: int) -> void:
	var z := room_z1(i)
	var gap := 4.4
	var side := (HALL_W - gap) * 0.5
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(side, HALL_H, 1.2), Vector3(sx * (gap * 0.5 + side * 0.5), HALL_H * 0.5, z), _dark)
	_add_box(Vector3(gap, HALL_H - 4.6, 1.2), Vector3(0, 4.6 + (HALL_H - 4.6) * 0.5, z), _dark)
	# hazard frame around the doorway
	for sx: float in [-1.0, 1.0]:
		_add_mesh(_box(Vector3(0.3, 4.6, 1.3)), Vector3(sx * (gap * 0.5 + 0.1), 2.3, z), _hazard_mat())
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.2, 0.2, 0.19)
	door_mat.metallic = 0.6
	door_mat.roughness = 0.5
	var door := _add_box(Vector3(gap + 0.2, 4.8, 0.5), Vector3(0, HALL_H - 1.2, z - 0.1), door_mat)   # starts raised
	_add_mesh(_box(Vector3(gap, 0.4, 0.06)), Vector3(0, -2.2, -0.3), _hazard_mat()).reparent(door, false)
	_doors[i] = door
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.1, 0.06)
	l.light_energy = 2.0
	l.omni_range = 6.0
	l.position = Vector3(0, 5.0, z + 0.9)
	add_child(l)
	_door_lights[i] = l
	var lamp := _add_mesh(_box(Vector3(0.5, 0.3, 0.2)), Vector3(0, 5.0, z + 0.65), Fx.glow_mat(Color(1.0, 0.3, 0.1), 3.0))
	lamp.name = "DoorLamp%d" % i
	# doors start closed (you have to clear room 1 first)
	door.position.y = 2.4

func _build_exit_end() -> void:
	var z := room_z1(ROOMS) - 0.2
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.12, 0.14, 0.12)
	door_mat.roughness = 0.6
	door_mat.metallic = 0.4
	_exit_door = _add_box(Vector3(2.4, 3.4, 0.4), Vector3(0, 1.7, z), door_mat)
	_exit_sign_mat = StandardMaterial3D.new()
	_exit_sign_mat.albedo_color = Color(0.05, 0.2, 0.08)
	_exit_sign_mat.emission_enabled = true
	_exit_sign_mat.emission = Color(0.1, 0.6, 0.2)
	_exit_sign_mat.emission_energy_multiplier = 1.5
	_add_mesh(_box(Vector3(1.6, 0.5, 0.1)), Vector3(0, 3.9, z + 0.25), _exit_sign_mat)
	_exit_light = OmniLight3D.new()
	_exit_light.position = Vector3(0, 3.4, z + 1.6)
	_exit_light.light_color = Color(0.2, 1.0, 0.35)
	_exit_light.light_energy = 1.0
	_exit_light.omni_range = 9.0
	add_child(_exit_light)
	_flicker_light = OmniLight3D.new()     # Garage._process flickers this one
	_flicker_light.light_color = Color(1.0, 0.12, 0.08)
	_flicker_light.omni_range = 9.0
	_flicker_light.position = Vector3(6.0, 4.0, z + 4.0)
	add_child(_flicker_light)

func _build_pools() -> void:
	# Shallow water + glowing acid on the factory floor (green pools in the concept).
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for r in range(1, ROOMS + 1):
		for i in 4:
			var c := Vector3(rng.randf_range(-3.5, 3.5), 0.0, rng.randf_range(room_z1(r) + 3.0, room_z0(r) - 3.0))
			var rad := rng.randf_range(1.6, 3.2)
			var is_acid := i == 0
			var mi := MeshInstance3D.new()
			mi.mesh = Fx.puddle_mesh(rad * 1.1)
			if is_acid:
				mi.material_override = Fx.puddle_mat(Color(0.3, 0.7, 0.1), 0.32, 0.8, rng.randf() * 10.0)
			else:
				mi.material_override = Fx.puddle_mat(Color(0.25, 0.32, 0.3), 0.0, 0.9, rng.randf() * 10.0)
			mi.position = c + Vector3(0, 0.02, 0)
			mi.rotation.y = rng.randf() * TAU
			mi.scale = Vector3(1.0, 1.0, rng.randf_range(0.6, 1.0))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_pools.append([c, rad * 0.9, is_acid])
			if is_acid:
				var l := OmniLight3D.new()
				l.light_color = Color(0.35, 1.0, 0.15)
				l.light_energy = 0.6
				l.omni_range = 4.0
				l.position = c + Vector3(0, 0.6, 0)
				add_child(l)

func _process(delta: float) -> void:
	super._process(delta)
	for f in _flickers:
		f[2] += delta
		var t: float = f[2]
		var n := sin(t * 11.0) * sin(t * 5.3 + 0.7)
		(f[0] as OmniLight3D).light_energy = f[1] * (0.1 if n > 0.8 else 1.0)

func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b

func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 12
	return c
