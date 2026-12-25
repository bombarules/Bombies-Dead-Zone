class_name BarricadeLevel
extends Garage

# Hold the barricade (concept board: hold-the-barricade.png) - the final stand. A night
# street between dead apartment blocks; the squad has walled off a square of road with
# concrete barriers and wrecks. Four gaps are plugged with plank-and-sheet-metal barricades.
# The horde comes from every street and claws at the barricades; when one breaks they pour
# through. Between waves, stand at a damaged barricade and hold USE (E) to repair it.
# Four waves and a final Brute: survive it and the squad is out.

const FORT := 8.0               # half-size of the walled square
const STREET := 34.0

var walls: Array = []           # BarricadeWall nodes
var _concrete: Material
var _dark: Material
var _rust: Material
var _fires: Array = []
var _police: Array[OmniLight3D] = []
var _police_t := 0.0

class BarricadeWall extends StaticBody3D:
	var hp := 320.0
	var max_hp := 320.0
	var alive := true            # always a valid target for the horde
	var along := Vector3.RIGHT   # direction the gap runs
	var planks: Array[MeshInstance3D] = []
	var _col: CollisionShape3D
	var broken := false

	func _ready() -> void:
		add_to_group("barricade")
		collision_layer = 1
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.32, 0.22, 0.14)
		wood.roughness = 0.85
		var sheet := StandardMaterial3D.new()
		sheet.albedo_color = Color(0.3, 0.3, 0.28)
		sheet.metallic = 0.6
		sheet.roughness = 0.5
		for k in 6:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3.0, 0.22, 0.08) if k < 4 else Vector3(1.4, 1.2, 0.04)
			mi.mesh = bm
			mi.material_override = wood if k < 4 else sheet
			mi.position = Vector3(0, 0.25 + k * 0.3, 0.06 * (k % 2)) if k < 4 else Vector3(-0.7 + (k - 4) * 1.4, 0.8, -0.06)
			mi.rotation.z = randf_range(-0.12, 0.12)
			add_child(mi)
			planks.append(mi)
		_col = CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(3.0, 2.2, 0.5)
		_col.shape = bs
		_col.position.y = 1.1
		add_child(_col)

	func take_damage(amount: float, _headshot: bool = false) -> void:
		if broken:
			return
		hp = maxf(0.0, hp - amount)
		Fx.burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color(0.35, 0.25, 0.15), 4, 2.0, 0.04, 0.4)
		_refresh()
		if hp <= 0.0:
			broken = true
			_col.set_deferred("disabled", true)
			Destructibles.snd(get_tree(), "crack", 0.0)
			var g := get_tree().get_first_node_in_group("game")
			if g != null and g.hud != null:
				g.hud.show_message("A BARRICADE IS DOWN — they're coming through", 3.0)

	func repair(amount: float) -> void:
		hp = minf(max_hp, hp + amount)
		if broken and hp > max_hp * 0.25:
			broken = false
			_col.set_deferred("disabled", false)
		_refresh()

	func _refresh() -> void:
		var show := ceili(hp / max_hp * planks.size())
		for k in planks.size():
			planks[k].visible = k < show

func _ready() -> void:
	_concrete = _make_material(_concrete_texture(), 0.15, 0.8, 0.0)
	_dark = _make_material(_concrete_texture(true), 0.15, 0.85, 0.0)
	_rust = _make_material(_rust_texture(), 0.25, 0.8, 0.15)
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.09, 0.09, 0.1)
	asphalt.roughness = 0.18          # wet street: lamps and fires reflect in it
	asphalt.metallic = 0.2
	_add_box(Vector3(STREET * 2.0 + 20.0, 1.0, STREET * 2.0 + 20.0), Vector3(0, -0.5, 0), asphalt)
	_build_blocks()
	_build_fort()
	_build_street_props()
	_build_defences()
	_flicker_base = 1.4
	_flicker_light = OmniLight3D.new()
	_flicker_light.light_color = Color(1.0, 0.7, 0.4)
	_flicker_light.omni_range = 14.0
	_flicker_light.position = Vector3(-14, 6.0, -12)
	add_child(_flicker_light)
	Atmos.haze(self, Vector3(0, 1.6, 0), Vector3(STREET * 1.6, 2.6, STREET * 1.6), Color(0.3, 0.32, 0.38), 24, 0.07)
	spawn_points.clear()
	for k in 16:
		var a := TAU * k / 16.0
		spawn_points.append(Vector3(cos(a), 0, sin(a)) * 27.0)

# --- level interface -------------------------------------------------------------
func level_name() -> String:
	return "barricade"

func mode() -> String:
	return "barricade"

func waves() -> int:
	return 4

func intro_text() -> String:
	return "HOLD THE BARRICADE — the last stand. Repair between waves (E)"

func intro_art() -> String:
	return "res://assets/ui/locations/hold-the-barricade.jpg"

func get_player_spawn() -> Vector3:
	return Vector3(0, 1.0, 2.0)

func get_mate_spawn() -> Vector3:
	return Vector3(-3.0, 0.05, -2.0)

func water_y() -> float:
	return 0.02

func in_water(_p: Vector3) -> bool:
	return false

func env_settings() -> Dictionary:
	return {"bg": Color(0.05, 0.06, 0.1), "ambient": Color(0.45, 0.5, 0.66), "ambient_energy": 0.62,
		"fog": Color(0.07, 0.08, 0.12), "fog_density": 0.024, "sun": Color(0.55, 0.62, 0.85), "sun_energy": 0.45}

func exit_point() -> Vector3:
	return Vector3(0, 0, 0)

func boss_spawn_point(away_from: Vector3) -> Vector3:
	var best: Vector3 = spawn_points[0]
	for p in spawn_points:
		if p.distance_to(away_from) > best.distance_to(away_from):
			best = p
	return best

func inside(p: Vector3) -> bool:
	return absf(p.x) < FORT + 0.3 and absf(p.z) < FORT + 0.3

# The horde goes for the barricades while the squad is behind them.
func bombie_target(from: Vector3, squad_pos: Vector3) -> Node3D:
	if inside(from) or not inside(squad_pos):
		return null
	var best: BarricadeWall = null
	var bd := 1e9
	for w: BarricadeWall in walls:
		var d := w.global_position.distance_to(from)
		if w.broken and d < 3.2:
			return null       # at a broken gap: straight through to the squad
		if d < bd:
			bd = d
			best = w
	return best

func damaged_wall(p: Vector3) -> BarricadeWall:
	for w: BarricadeWall in walls:
		if w.hp < w.max_hp and Vector2(p.x - w.global_position.x, p.z - w.global_position.z).length() < 2.8:
			return w
	return null

func most_damaged() -> BarricadeWall:
	var best: BarricadeWall = null
	for w: BarricadeWall in walls:
		if w.hp < w.max_hp - 1.0 and (best == null or w.hp < best.hp):
			best = w
	return best

func walls_hp() -> float:
	var t := 0.0
	for w: BarricadeWall in walls:
		t += w.hp / w.max_hp
	return t / maxf(1.0, walls.size())

func _process(delta: float) -> void:
	super._process(delta)
	var ms := Time.get_ticks_msec()
	for f in _fires:
		(f[0] as OmniLight3D).light_energy = f[1] * (0.75 + 0.25 * sin(ms * 0.012 + f[2]) * sin(ms * 0.0071 + f[2] * 2.0))
	_police_t += delta
	var phase := int(_police_t * 4.0) % 2
	if _police.size() == 2:
		_police[0].light_energy = 3.0 if phase == 0 else 0.0
		_police[1].light_energy = 3.0 if phase == 1 else 0.0

# --- building --------------------------------------------------------------------
func _build_fort() -> void:
	# jersey barriers around the square, a gap in the middle of each side
	for side: int in 4:
		var a := side * PI * 0.5
		var n := Vector3(sin(a), 0, cos(a))
		var t := Vector3(n.z, 0, -n.x)
		for k: float in [-1.0, 1.0]:
			var seg_len := FORT - 1.6
			var c := n * FORT + t * k * (1.6 + seg_len * 0.5)
			_add_box(Vector3(0.7, 1.15, seg_len) if absf(n.x) > 0.5 else Vector3(seg_len, 1.15, 0.7), c + Vector3(0, 0.575, 0), _concrete)
		var w := BarricadeWall.new()
		w.position = n * FORT
		w.rotation.y = a
		add_child(w)
		walls.append(w)
	# wrecks at two corners, a pickup truck nosed into a third
	_add_box(Vector3(2.0, 1.5, 4.4), Vector3(FORT - 0.4, 0.75, FORT - 0.4), _rust, true, 0.78)
	_add_box(Vector3(2.0, 1.5, 4.4), Vector3(-FORT + 0.4, 0.75, -FORT + 0.4), _rust, true, -0.78)
	_add_box(Vector3(2.1, 1.7, 5.2), Vector3(-FORT + 0.3, 0.85, FORT - 0.3), _rust, true, -0.78)
	# sandbags, crates and ammo inside
	_add_box(Vector3(1.2, 0.8, 1.2), Vector3(3.5, 0.4, -3.5), _rust)
	_add_box(Vector3(2.0, 0.6, 0.6), Vector3(-3.0, 0.3, 3.8), _concrete)
	var lamp_m := Fx.glow_mat(Color(1.0, 0.8, 0.5), 3.0)
	var lm := BoxMesh.new()
	lm.size = Vector3(0.3, 0.3, 0.3)
	_add_mesh(lm, Vector3(3.5, 1.0, -3.5), lamp_m)
	var work := OmniLight3D.new()
	work.light_color = Color(1.0, 0.8, 0.55)
	work.light_energy = 1.6
	work.omni_range = 10.0
	work.position = Vector3(3.5, 1.6, -3.5)
	add_child(work)

func _build_defences() -> void:
	# sandbag walls behind the barriers, a burnt-out car still burning, rubble and debris
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.36, 0.32, 0.24)
	sand.roughness = 0.95
	var bag := CapsuleMesh.new()
	bag.radius = 0.2
	bag.height = 0.75
	for side: int in 4:
		var a := side * PI * 0.5
		var n := Vector3(sin(a), 0, cos(a))
		var t := Vector3(n.z, 0, -n.x)
		for k: float in [-1.0, 1.0]:
			for i in 6:
				for row in 2:
					var p := n * (FORT - 0.75) + t * k * (2.2 + i * 0.8 + row * 0.4) + Vector3(0, 0.2 + row * 0.36, 0)
					var mi := _add_mesh(bag, p, sand)
					mi.rotation = Vector3(0, a + PI * 0.5, PI * 0.5)
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = Color(0.07, 0.06, 0.05)
	burnt.roughness = 0.9
	_add_box(Vector3(2.0, 1.3, 4.4), Vector3(-15.0, 0.65, 2.0), burnt, true, 1.2)
	_street_fire(Vector3(-15.0, 1.4, 2.0), 1.4)
	_street_fire(Vector3(11.0, 0.3, 17.0), 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in 26:
		var d := rng.randf_range(10.0, 28.0)
		var ang := rng.randf() * TAU
		_add_box(Vector3(rng.randf_range(0.3, 1.1), rng.randf_range(0.1, 0.4), rng.randf_range(0.3, 1.1)),
			Vector3(cos(ang) * d, 0.1, sin(ang) * d), _concrete if i % 2 == 0 else _rust, false, rng.randf() * TAU)

func _street_fire(p: Vector3, size: float) -> void:
	var flame := Fx.glow_mat(Color(1.0, 0.45, 0.1), 5.0, 0.9)
	for k in 3:
		var fm := CylinderMesh.new()
		fm.top_radius = 0.0
		fm.bottom_radius = 0.4 * size
		fm.height = 1.2 * size
		_add_mesh(fm, p + Vector3(randf_range(-0.5, 0.5), 0.5 * size, randf_range(-0.6, 0.6)), flame)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.2)
	l.light_energy = 3.0 * size
	l.omni_range = 9.0 * size
	l.position = p + Vector3(0, 1.2, 0)
	add_child(l)
	_fires.append([l, 3.0 * size, randf() * 9.0])

func _build_blocks() -> void:
	var bld := StandardMaterial3D.new()
	bld.albedo_color = Color(0.27, 0.25, 0.24)
	bld.roughness = 0.9
	var win_dark := StandardMaterial3D.new()
	win_dark.albedo_color = Color(0.03, 0.03, 0.04)
	win_dark.roughness = 0.2
	var win_lit := Fx.glow_mat(Color(1.0, 0.7, 0.35), 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	# a ring of apartment blocks with streets between them
	for side: int in 4:
		var a := side * PI * 0.5
		var n := Vector3(sin(a), 0, cos(a))
		var t := Vector3(n.z, 0, -n.x)
		for k: float in [-1.0, 1.0]:
			var h := rng.randf_range(14.0, 24.0)
			var c := n * (STREET + 6.0) + t * k * 20.0
			var sz := Vector3(12.0, h, 28.0) if absf(n.x) > 0.5 else Vector3(28.0, h, 12.0)
			_add_box(sz, c + Vector3(0, h * 0.5, 0), bld)
			# windows on the street face
			for row in int(h / 3.2):
				for col in 6:
					var wpos := c - n * (6.05) + t * (-10.0 + col * 4.0) + Vector3(0, 2.0 + row * 3.2, 0)
					var wm := BoxMesh.new()
					wm.size = Vector3(0.1, 1.4, 1.6) if absf(n.x) > 0.5 else Vector3(1.6, 1.4, 0.1)
					_add_mesh(wm, wpos, win_lit if rng.randf() < 0.08 else win_dark)
	# invisible bounds so nobody wanders off into the void between blocks
	for side: int in 4:
		var a := side * PI * 0.5
		var n := Vector3(sin(a), 0, cos(a))
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0, 8.0, STREET * 2.4) if absf(n.x) > 0.5 else Vector3(STREET * 2.4, 8.0, 2.0)
		cs.shape = bs
		b.add_child(cs)
		b.position = n * (STREET + 1.0) + Vector3(0, 4.0, 0)
		add_child(b)

func _build_street_props() -> void:
	# street lights, fire barrels, abandoned cars, distant police lights
	for p: Vector3 in [Vector3(-14, 0, -14), Vector3(14, 0, 14), Vector3(14, 0, -14), Vector3(-14, 0, 14)]:
		_add_box(Vector3(0.16, 6.0, 0.16), p + Vector3(0, 3.0, 0), _rust, false)
		_add_box(Vector3(1.6, 0.12, 0.3), p + Vector3(0.8, 6.0, 0), _rust, false)
		var sl := OmniLight3D.new()
		sl.light_color = Color(1.0, 0.72, 0.4)
		sl.light_energy = 2.2
		sl.omni_range = 13.0
		sl.position = p + Vector3(1.2, 5.6, 0)
		add_child(sl)
		_light_spots.append([p + Vector3(1.2, 5.8, 0), Color(1.0, 0.72, 0.4)])
		Atmos.shaft(self, p + Vector3(1.4, 5.85, 0), Color(1.0, 0.72, 0.4), 5.8, 2.4, 0.1)
	for p: Vector3 in [Vector3(-11, 0, 4), Vector3(10, 0, -6), Vector3(4, 0, 12), Vector3(-5, 0, -12)]:
		var drum := CylinderMesh.new()
		drum.top_radius = 0.32
		drum.bottom_radius = 0.32
		drum.height = 0.9
		_add_mesh(drum, p + Vector3(0, 0.45, 0), _rust)
		var flame := Fx.glow_mat(Color(1.0, 0.45, 0.1), 5.0, 0.9)
		var fm := CylinderMesh.new()
		fm.top_radius = 0.0
		fm.bottom_radius = 0.28
		fm.height = 0.7
		_add_mesh(fm, p + Vector3(0, 1.2, 0), flame)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.5, 0.2)
		l.light_energy = 2.2
		l.omni_range = 8.0
		l.position = p + Vector3(0, 1.6, 0)
		add_child(l)
		_fires.append([l, 2.2, randf() * 9.0])
	var spots := [[Vector3(-20, 0, 9), 0.4], [Vector3(19, 0, -18), 1.2], [Vector3(-8, 0, 22), 1.5], [Vector3(16, 0, 20), -0.3]]
	for i in spots.size():
		var sp: Array = spots[i]
		var car: StaticBody3D = Destructibles.AlarmCar.new() if i % 2 == 0 else StaticBody3D.new()
		car.position = sp[0]
		car.rotation.y = sp[1]
		var bm := BoxMesh.new()
		bm.size = Vector3(1.9, 0.7, 4.4)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = _rust
		mi.position = Vector3(0, 0.55, 0)
		car.add_child(mi)
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(1.7, 0.55, 2.2)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = bm2
		mi2.material_override = _rust
		mi2.position = Vector3(0, 1.15, -0.2)
		car.add_child(mi2)
		var col := CollisionShape3D.new()
		var cs := BoxShape3D.new()
		cs.size = Vector3(2.0, 1.5, 4.5)
		col.shape = cs
		col.position = Vector3(0, 0.75, 0)
		car.add_child(col)
		add_child(car)
	_build_barrels([Vector3(-12, 0, -3), Vector3(-12.6, 0, -3.4), Vector3(12, 0, 6), Vector3(3, 0, -18), Vector3(-17, 0, 17)])
	for c: Color in [Color(0.15, 0.3, 1.0), Color(1.0, 0.1, 0.1)]:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = 16.0
		l.position = Vector3(26.0 + _police.size() * 1.5, 1.4, -24.0)
		add_child(l)
		_police.append(l)
