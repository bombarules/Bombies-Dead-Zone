class_name PowerStation
extends Garage

# The power station (concept board: power-station.png). A cavernous turbine hall in the
# dark: four huge drum turbines in the corners, a raised steel control platform in the
# middle with grated ramps, live cables arcing at the back wall, red emergency lamps.
# Three of the turbines can be restarted: stand at a turbine's control panel and hold
# USE (E) while the horde keeps coming. Each one you bring back lights up its corner of
# the hall; all three and the main lights come on, then the Brute, then the lift out.

const HX := 21.0
const HZ := 17.0
const H := 10.0
const PLAT_Y := 1.2
const WORK_TIME := 6.0

# turbine centre, facing (panel side) direction
const TURBINES := [[Vector3(-14, 0, -10.5), 1.0], [Vector3(14, 0, -10.5), 1.0], [Vector3(-14, 0, 10.5), -1.0], [Vector3(14, 0, 10.5), -1.0]]

var gens: Array = []          # [{pos, panel, progress, done, lamp, lights:[OmniLight3D], shaft_top}]
var _main_lights: Array[OmniLight3D] = []
var _arc_light: OmniLight3D
var _arc_mesh: MeshInstance3D
var _arc_t := 0.0
var _concrete: Material
var _dark: Material
var _metal: StandardMaterial3D
var _grate: StandardMaterial3D
var _paint: StandardMaterial3D

func _ready() -> void:
	_concrete = _make_material(_concrete_texture(), 0.15, 0.6, 0.05)
	_dark = _make_material(_concrete_texture(true), 0.15, 0.7, 0.0)
	var rust := _make_material(_rust_texture(), 0.2, 0.8, 0.2)
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.22, 0.23, 0.22)
	_metal.metallic = 0.75
	_metal.roughness = 0.4
	_grate = StandardMaterial3D.new()
	_grate.albedo_color = Color(0.16, 0.16, 0.15)
	_grate.metallic = 0.8
	_grate.roughness = 0.35
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color(0.34, 0.36, 0.31)    # worn grey-green turbine casing
	_paint.roughness = 0.65
	_paint.metallic = 0.25
	# shell
	_add_box(Vector3(HX * 2.0, 1.0, HZ * 2.0), Vector3(0, -0.5, 0), _concrete)
	_add_box(Vector3(HX * 2.0, 0.6, HZ * 2.0), Vector3(0, H + 0.3, 0), _dark, false)
	for sz: float in [-1.0, 1.0]:
		_add_box(Vector3(HX * 2.0 + 1.0, H, 1.0), Vector3(0, H * 0.5, sz * (HZ + 0.5)), _dark)
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(1.0, H, HZ * 2.0 + 1.0), Vector3(sx * (HX + 0.5), H * 0.5, 0), _dark)
	# roof trusses
	for x in range(-18, 19, 6):
		_add_box(Vector3(0.4, 0.8, HZ * 2.0), Vector3(x, H - 0.6, 0), rust, false)
	for i in TURBINES.size():
		_build_turbine(i, TURBINES[i][0], TURBINES[i][1], rust)
	_build_platform(rust)
	_build_arc()
	# lights: only the emergency lamps at first
	for p: Vector3 in [Vector3(-HX + 0.4, 4.0, -4), Vector3(HX - 0.4, 4.0, 4), Vector3(-6, 4.0, HZ - 0.4), Vector3(6, 4.0, -HZ + 0.4)]:
		_emergency_lamp(p)
	# cold moonlight through the high windows (keeps the hall from going all red)
	for x: float in [-12.0, 0.0, 12.0]:
		var win := BoxMesh.new()
		win.size = Vector3(5.0, 1.6, 0.1)
		_add_mesh(win, Vector3(x, H - 1.6, -HZ + 0.02), Fx.glow_mat(Color(0.45, 0.55, 0.7), 0.9))
		var ml := OmniLight3D.new()
		ml.light_color = Color(0.55, 0.65, 0.85)
		ml.light_energy = 0.9
		ml.omni_range = 14.0
		ml.position = Vector3(x, H - 2.5, -HZ + 3.0)
		add_child(ml)
		Atmos.shaft(self, Vector3(x, H - 1.6, -HZ + 0.6), Color(0.5, 0.6, 0.8), 8.0, 3.0, 0.07)
	_build_pipes(rust)
	_flicker_base = 1.8
	_flicker_light = _tube_light(Vector3(0, H - 1.6, 9.0), Color(1.0, 0.18, 0.1), _flicker_base)
	for p: Vector3 in [Vector3(-7, H - 1.2, 0), Vector3(7, H - 1.2, 0), Vector3(0, H - 1.2, -8), Vector3(0, H - 1.2, 8)]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.9, 0.95, 1.0)
		l.light_energy = 0.0
		l.omni_range = 18.0
		l.position = p
		add_child(l)
		_main_lights.append(l)
	_make_exit(Vector3(8.0, 0, -HZ + 0.4), 0.0)
	_build_barrels([Vector3(-19.5, 0, 0.5), Vector3(-19.4, 0, 1.3), Vector3(19.4, 0, -1.0), Vector3(-3.0, 0, 14.5), Vector3(4.0, 0, -14.8)])
	# debris + oil stains
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	for i in 10:
		_add_box(Vector3(rng.randf_range(0.5, 1.4), rng.randf_range(0.3, 0.8), rng.randf_range(0.5, 1.4)),
			Vector3(rng.randf_range(-18, 18), 0.25, rng.randf_range(-14, 14)), rust, true, rng.randf() * TAU)
	Atmos.haze(self, Vector3(0, 2.5, 0), Vector3(HX * 2.0 - 4.0, 4.0, HZ * 2.0 - 4.0), Color(0.42, 0.42, 0.4), 26, 0.06)
	spawn_points = [Vector3(-HX + 1.5, 0, 0), Vector3(HX - 1.5, 0, 0), Vector3(0, 0, HZ - 1.5), Vector3(-8, 0, -HZ + 1.5),
		Vector3(-HX + 1.5, 0, -HZ + 1.5), Vector3(HX - 1.5, 0, HZ - 1.5), Vector3(-HX + 1.5, 0, HZ - 1.5), Vector3(HX - 1.5, 0, -6)]

# --- level interface -------------------------------------------------------------
func level_name() -> String:
	return "power"

func mode() -> String:
	return "generators"

func waves() -> int:
	return 99

func intro_text() -> String:
	return "THE POWER STATION — restart the turbines while the horde comes"

func intro_art() -> String:
	return "res://assets/ui/locations/power-station.jpg"

func get_player_spawn() -> Vector3:
	return Vector3(0, 1.0, 13.0)

func get_mate_spawn() -> Vector3:
	return Vector3(-2.6, 0.05, 14.0)

func water_y() -> float:
	return -10.0

func in_water(_p: Vector3) -> bool:
	return false

func env_settings() -> Dictionary:
	var lit := float(gens_done()) / 3.0
	return {"bg": Color(0.01, 0.012, 0.015), "ambient": Color(0.42, 0.42, 0.45), "ambient_energy": 0.36 + 0.6 * lit,
		"fog": Color(0.08, 0.08, 0.085), "fog_density": 0.02, "sun": Color(0.6, 0.65, 0.7), "sun_energy": 0.1}

func exit_point() -> Vector3:
	return Vector3(8.0, 0, -HZ + 1.8)

func boss_spawn_point(away_from: Vector3) -> Vector3:
	var best: Vector3 = spawn_points[0]
	for p in spawn_points:
		if p.distance_to(away_from) > best.distance_to(away_from):
			best = p
	return best

func gens_done() -> int:
	var n := 0
	for g in gens:
		if g["done"]:
			n += 1
	return n

# index of an unfinished turbine panel within reach of p, or -1
func gen_in_reach(p: Vector3) -> int:
	for i in gens.size():
		var g: Dictionary = gens[i]
		if not g["done"] and Vector2(p.x - g["panel"].x, p.z - g["panel"].z).length() < 2.8:
			return i
	return -1

func next_gen_point(p: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := 1e9
	for g in gens:
		if not g["done"]:
			var d: float = (g["panel"] as Vector3).distance_to(p)
			if d < bd:
				bd = d
				best = g["panel"]
	return best

func gen_progress(i: int) -> float:
	return gens[i]["progress"]

# returns true when this turbine comes back online
func work_gen(i: int, delta: float) -> bool:
	var g: Dictionary = gens[i]
	if g["done"]:
		return false
	g["progress"] = minf(1.0, g["progress"] + delta / WORK_TIME)
	(g["lamp"] as StandardMaterial3D).emission = Color(1.0, 0.6, 0.1).lerp(Color(0.2, 1.0, 0.3), g["progress"])
	if randf() < delta * 6.0:
		Fx.burst(self, (g["panel"] as Vector3) + Vector3(0, 1.3, 0), Color(0.6, 0.8, 1.0), 5, 2.5, 0.03, 0.3)
	if g["progress"] >= 1.0:
		g["done"] = true
		_power_up(g)
		return true
	return false

func _power_up(g: Dictionary) -> void:
	for l: OmniLight3D in g["lights"]:
		var tw := create_tween()
		tw.tween_property(l, "light_energy", 5.0, 1.2).set_trans(Tween.TRANS_EXPO)
	Atmos.shaft(self, g["shaft_top"], Color(0.9, 0.95, 1.0), H - 1.6, 3.2, 0.12)
	var spin: Node3D = g["rotor"]
	var tw2 := spin.create_tween().set_loops()
	tw2.tween_property(spin, "rotation:x", TAU, 1.2).from(0.0)
	if gens_done() >= 3:
		for l in _main_lights:
			var tw := create_tween()
			tw.tween_property(l, "light_energy", 4.0, 2.0).set_delay(0.6)

func _process(delta: float) -> void:
	super._process(delta)
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = randf_range(0.05, 0.6)
		var on := randf() < 0.55
		_arc_light.light_energy = randf_range(3.0, 7.0) if on else 0.0
		_arc_mesh.visible = on
		_arc_mesh.rotation.z = randf_range(-0.3, 0.3)
		_arc_mesh.scale = Vector3(randf_range(0.7, 1.3), 1, 1)

# --- building --------------------------------------------------------------------
func _build_turbine(i: int, c: Vector3, face: float, rust: Material) -> void:
	# plinth + horizontal drum casing with ribs + an exhaust housing, a control panel in front
	_add_box(Vector3(8.0, 0.8, 6.4), c + Vector3(0, 0.4, 0), _dark)
	var drum := CylinderMesh.new()
	drum.top_radius = 2.9
	drum.bottom_radius = 2.9
	drum.height = 6.0
	drum.radial_segments = 28
	var body := StaticBody3D.new()
	body.position = c + Vector3(0, 3.6, 0)
	add_child(body)
	var dmi := MeshInstance3D.new()
	dmi.mesh = drum
	dmi.material_override = _paint
	dmi.rotation.z = PI * 0.5
	body.add_child(dmi)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 2.9
	cs.height = 6.0
	col.shape = cs
	col.rotation.z = PI * 0.5
	body.add_child(col)
	for k in 5:
		var rib := CylinderMesh.new()
		rib.top_radius = 3.0
		rib.bottom_radius = 3.0
		rib.height = 0.18
		rib.radial_segments = 28
		var rmi := MeshInstance3D.new()
		rmi.mesh = rib
		rmi.material_override = rust
		rmi.rotation.z = PI * 0.5
		rmi.position = Vector3(-2.6 + k * 1.3, 0, 0)
		body.add_child(rmi)
	# fan face at the end with a rotor that spins once restarted
	var side := -1.0 if c.x < 0 else 1.0
	var face_disc := CylinderMesh.new()
	face_disc.top_radius = 2.5
	face_disc.bottom_radius = 2.5
	face_disc.height = 0.1
	var fmi := MeshInstance3D.new()
	fmi.mesh = face_disc
	var dark_m := StandardMaterial3D.new()
	dark_m.albedo_color = Color(0.05, 0.05, 0.05)
	fmi.material_override = dark_m
	fmi.rotation.z = PI * 0.5
	fmi.position = Vector3(-side * 3.02, 0, 0)
	body.add_child(fmi)
	var rotor := Node3D.new()
	rotor.position = Vector3(-side * 3.08, 0, 0)
	body.add_child(rotor)
	for k in 6:
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 2.3, 0.4)
		blade.mesh = bm
		blade.material_override = _metal
		blade.position = Vector3(0, cos(k * TAU / 6.0) * 1.15, sin(k * TAU / 6.0) * 1.15)
		blade.rotation.x = k * TAU / 6.0
		rotor.add_child(blade)
	# railing walkway around it
	_add_box(Vector3(8.4, 0.08, 0.08), c + Vector3(0, 1.8, face * 3.4), rust, false)
	if i == 3:
		# the fourth is wrecked: blown open, no panel
		_add_box(Vector3(2.0, 1.2, 1.6), c + Vector3(1.5, 6.3, 0.6), rust, false, 0.7)
		Fx.burst(self, c + Vector3(0, 6.5, 0), Color(0.3, 0.3, 0.3), 1, 0.1)
		return
	var panel := c + Vector3(0, 0, face * 4.6)
	_add_box(Vector3(1.8, 1.4, 0.5), panel + Vector3(0, 0.7, 0), _metal)
	var lamp_mat := Fx.glow_mat(Color(1.0, 0.6, 0.1), 3.0)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(1.2, 0.18, 0.06)
	_add_mesh(lamp, panel + Vector3(0, 1.25, face * 0.27), lamp_mat)
	var screen := BoxMesh.new()
	screen.size = Vector3(0.9, 0.5, 0.05)
	_add_mesh(screen, panel + Vector3(0, 0.75, face * 0.27), Fx.glow_mat(Color(0.25, 0.5, 0.35), 0.8))
	var lights: Array[OmniLight3D] = []
	for off: Vector3 in [Vector3(-3, 0, 0), Vector3(3, 0, 0)]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.95, 0.97, 1.0)
		l.light_energy = 0.0
		l.omni_range = 18.0
		l.position = c + off + Vector3(0, H - 1.5, face * 3.0)
		add_child(l)
		lights.append(l)
	gens.append({"pos": c, "panel": panel, "progress": 0.0, "done": false, "lamp": lamp_mat, "lights": lights,
		"shaft_top": c + Vector3(0, H - 1.2, face * 3.0), "rotor": rotor})

func _build_platform(rust: Material) -> void:
	# raised control deck with a console; grated ramps north and south
	_add_box(Vector3(10.0, PLAT_Y, 8.0), Vector3(0, PLAT_Y * 0.5, 0), _grate)
	for sz: float in [-1.0, 1.0]:
		var ramp_len := sqrt(3.0 * 3.0 + PLAT_Y * PLAT_Y)
		var r := _add_box(Vector3(3.2, 0.2, ramp_len), Vector3(0, PLAT_Y * 0.5 - 0.05, sz * (4.0 + 1.5)), _grate)
		r.rotation.x = sz * atan2(PLAT_Y, 3.0)
	# railings
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(0.08, 1.0, 8.0), Vector3(sx * 5.0, PLAT_Y + 0.5, 0), rust)
	for sz: float in [-1.0, 1.0]:
		for sx: float in [-1.0, 1.0]:
			_add_box(Vector3(3.3, 1.0, 0.08), Vector3(sx * 3.35, PLAT_Y + 0.5, sz * 4.0), rust)
	_add_box(Vector3(3.4, 1.2, 1.2), Vector3(0, PLAT_Y + 0.6, -1.5), _metal)
	var scr := BoxMesh.new()
	scr.size = Vector3(3.0, 0.7, 0.06)
	var sm := _add_mesh(scr, Vector3(0, PLAT_Y + 1.5, -1.0), Fx.glow_mat(Color(1.0, 0.55, 0.2), 1.4))
	sm.rotation.x = -0.4
	var pl := OmniLight3D.new()
	pl.light_color = Color(1.0, 0.6, 0.3)
	pl.light_energy = 1.0
	pl.omni_range = 6.0
	pl.position = Vector3(0, PLAT_Y + 2.0, -0.4)
	add_child(pl)
	# cable runs from the platform to each turbine
	for t in TURBINES:
		var c: Vector3 = t[0]
		var mid := (c + Vector3.ZERO) * 0.5
		_add_box(Vector3(0.25, 0.12, c.length() - 4.0), Vector3(mid.x, 0.06, mid.z), _grate, false, atan2(c.x, c.z))

func _build_pipes(rust: Material) -> void:
	# big pipe runs along the walls, an overhead crane beam, cable trays
	for sx: float in [-1.0, 1.0]:
		for k in 2:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.35 - k * 0.12
			cm.bottom_radius = cm.top_radius
			cm.height = HZ * 2.0
			cm.radial_segments = 14
			var mi := _add_mesh(cm, Vector3(sx * (HX - 0.6 - k * 0.6), 6.2 + k * 0.9, 0), _metal if k == 0 else rust)
			mi.rotation.x = PI * 0.5
		for z: float in [-12.0, -4.0, 4.0, 12.0]:
			_add_box(Vector3(0.9, 0.12, 0.3), Vector3(sx * (HX - 0.7), 5.8, z), rust, false)
	# crane gantry across the hall with a hook block
	_add_box(Vector3(HX * 2.0, 0.6, 0.8), Vector3(0, H - 2.2, 4.0), _paint, false)
	_add_box(Vector3(1.4, 0.9, 1.2), Vector3(-5.0, H - 2.9, 4.0), rust, false)
	var chain := CylinderMesh.new()
	chain.top_radius = 0.03
	chain.bottom_radius = 0.03
	chain.height = 3.0
	_add_mesh(chain, Vector3(-5.0, H - 4.9, 4.0), _metal)
	_add_box(Vector3(0.5, 0.6, 0.3), Vector3(-5.0, H - 6.6, 4.0), _metal, false)
	# hazard stripes painted round the platform
	var stripe := BoxMesh.new()
	stripe.size = Vector3(11.0, 0.01, 0.35)
	for sz: float in [-1.0, 1.0]:
		_add_mesh(stripe, Vector3(0, 0.012, sz * 7.4), _hazard_mat())

func _build_arc() -> void:
	# live cables arcing at the back wall
	var p := Vector3(0, 6.0, -HZ + 0.6)
	_add_box(Vector3(1.2, 2.0, 0.6), p + Vector3(-2.0, 0, 0), _metal, false)
	_add_box(Vector3(1.2, 2.0, 0.6), p + Vector3(2.0, 0, 0), _metal, false)
	var bm := BoxMesh.new()
	bm.size = Vector3(3.0, 0.05, 0.05)
	_arc_mesh = _add_mesh(bm, p, Fx.glow_mat(Color(0.75, 0.85, 1.0), 12.0))
	_arc_light = OmniLight3D.new()
	_arc_light.light_color = Color(0.7, 0.8, 1.0)
	_arc_light.omni_range = 14.0
	_arc_light.position = p + Vector3(0, 0, 1.0)
	add_child(_arc_light)
