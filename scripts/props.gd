class_name Props
extends RefCounted

# Shared set dressing for every location, so streets, wrecks and fires look like the
# concept boards instead of boxes:
#   car()          a wrecked car: shaped body (hood, cabin, trunk), dark glass, wheels, damage
#   facade_mat()   building fronts: stained concrete with a window grid, some windows lit
#   asphalt_mat()  cracked, oil-stained road surface
#   fire()/smoke() soft particle flames and drifting smoke (no hard-edged cones or squares)
# Textures are generated once at runtime and cached.

static var _cache := {}

# --------------------------------------------------------------------- textures
static func _noise_img(w: int, h: int, freq: float, seed: int, octaves := 4) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	return n.get_seamless_image(w, h)

static func soft_tex() -> Texture2D:
	if _cache.has("soft"):
		return _cache["soft"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_cache["soft"] = t
	return t

static func asphalt_mat() -> StandardMaterial3D:
	if _cache.has("asphalt"):
		return _cache["asphalt"]
	var S := 512
	var base := _noise_img(S, S, 0.02, 11)
	var fine := _noise_img(S, S, 0.25, 12, 2)
	var stain := _noise_img(S, S, 0.008, 13, 3)
	var crack := _noise_img(S, S, 0.012, 14, 5)
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var rough := Image.create(S, S, false, Image.FORMAT_L8)
	for y in S:
		for x in S:
			var v := 0.16 + 0.06 * base.get_pixel(x, y).r + 0.05 * fine.get_pixel(x, y).r
			var st := clampf((stain.get_pixel(x, y).r - 0.55) * 3.0, 0.0, 1.0)
			v *= 1.0 - 0.45 * st                                   # oil / water stains
			var cr := absf(crack.get_pixel(x, y).r - 0.5)
			if cr < 0.012:
				v *= 0.35                                          # cracks
			img.set_pixel(x, y, Color(v, v * 0.98, v * 0.96))
			rough.set_pixel(x, y, Color(0.9 - 0.6 * st, 0, 0))     # wet stains are glossy
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness_texture = ImageTexture.create_from_image(rough)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.12, 0.12, 0.12)
	m.metallic = 0.1
	_cache["asphalt"] = m
	return m

static func facade_mat(lit_chance := 0.12, tint := Color(0.42, 0.4, 0.38)) -> StandardMaterial3D:
	var key := "facade_%.2f_%s" % [lit_chance, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var S := 512
	var cells := 4                 # 4x4 windows per tile; one tile = 12 m
	var grime := _noise_img(S, S, 0.01, 21, 4)
	var fine := _noise_img(S, S, 0.2, 22, 2)
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var emit := Image.create(S, S, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lit_chance * 1000.0) + 7
	var lit := []
	var broken := []
	for i in cells * cells:
		lit.append(rng.randf() < lit_chance)
		broken.append(rng.randf() < 0.2)
	var c := S / cells
	for y in S:
		for x in S:
			var g := grime.get_pixel(x, y).r
			var f := fine.get_pixel(x, y).r
			var col := tint * (0.75 + 0.35 * g + 0.1 * f)
			# streaks running down from each window
			var cx := x % c
			var cy := y % c
			var in_win := cx > c * 0.25 and cx < c * 0.75 and cy > c * 0.22 and cy < c * 0.62
			var e := Color(0, 0, 0)
			if in_win:
				var idx := (y / c) * cells + (x / c)
				if lit[idx]:
					col = Color(0.95, 0.65, 0.3)
					e = Color(1.0, 0.62, 0.28) * (0.7 + 0.3 * f)
				elif broken[idx]:
					col = Color(0.02, 0.02, 0.02)
				else:
					col = Color(0.06, 0.07, 0.08) * (0.8 + 0.5 * f)    # dark glass
			elif cx > c * 0.22 and cx < c * 0.78 and cy >= c * 0.62 and cy < c * 0.68:
				col *= 0.55                                           # sill shadow
			elif cx > c * 0.3 and cx < c * 0.7 and cy >= c * 0.68:
				col *= 0.85 - 0.25 * g                                 # dirt streak below
			img.set_pixel(x, y, col)
			emit.set_pixel(x, y, e)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.emission_enabled = true
	m.emission_texture = ImageTexture.create_from_image(emit)
	m.emission_energy_multiplier = 1.6
	m.roughness = 0.85
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(1.0 / 12.0, 1.0 / 12.0, 1.0 / 12.0)
	_cache[key] = m
	return m

static func _car_paint(kind: String) -> StandardMaterial3D:
	if _cache.has("car_" + kind):
		return _cache["car_" + kind]
	var S := 256
	var base_c: Color = {"burnt": Color(0.09, 0.08, 0.07), "red": Color(0.42, 0.08, 0.06), "blue": Color(0.12, 0.18, 0.26),
		"white": Color(0.55, 0.55, 0.52), "grey": Color(0.3, 0.3, 0.3)}.get(kind, Color(0.3, 0.3, 0.3))
	var rust := _noise_img(S, S, 0.03, 31, 4)
	var soot := _noise_img(S, S, 0.02, 32, 3)
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var r := clampf((rust.get_pixel(x, y).r - 0.6) * 4.0, 0.0, 1.0)
			var s := clampf((soot.get_pixel(x, y).r - 0.5) * 2.5, 0.0, 1.0)
			var col := base_c.lerp(Color(0.33, 0.15, 0.07), r * (1.0 if kind != "burnt" else 0.6))
			col = col.lerp(Color(0.03, 0.03, 0.03), s * 0.5)
			img.set_pixel(x, y, col)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.metallic = 0.5 if kind != "burnt" else 0.2
	m.roughness = 0.45 if kind != "burnt" else 0.9
	_cache["car_" + kind] = m
	return m

# --------------------------------------------------------------------- props
static func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, pos, mat, rot)

# A wrecked car built onto `body` (a StaticBody3D, or an AlarmCar). kind: burnt/red/blue/white/grey.
static func dress_car(body: StaticBody3D, kind := "grey", rng_seed := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var paint := _car_paint(kind)
	var glass: StandardMaterial3D = _cache.get("glass")
	if glass == null:
		glass = StandardMaterial3D.new()
		glass.albedo_color = Color(0.03, 0.04, 0.05)
		glass.metallic = 0.6
		glass.roughness = 0.1
		_cache["glass"] = glass
	var tyre: StandardMaterial3D = _cache.get("tyre")
	if tyre == null:
		tyre = StandardMaterial3D.new()
		tyre.albedo_color = Color(0.04, 0.04, 0.04)
		tyre.roughness = 0.95
		_cache["tyre"] = tyre
	var dark := _cache.get("cardark") as StandardMaterial3D
	if dark == null:
		dark = StandardMaterial3D.new()
		dark.albedo_color = Color(0.06, 0.06, 0.06)
		dark.roughness = 0.7
		_cache["cardark"] = dark
	var sag := rng.randf_range(-0.06, 0.06)      # flat tyre lean
	# lower body, sloped hood and trunk, cabin with pillars and dark glass
	_box(body, Vector3(1.86, 0.5, 4.3), Vector3(0, 0.55, 0), paint, Vector3(0, 0, sag))
	_box(body, Vector3(1.8, 0.16, 1.25), Vector3(0, 0.84, -1.45), paint, Vector3(0.12, 0, sag))   # hood
	_box(body, Vector3(1.8, 0.14, 0.9), Vector3(0, 0.86, 1.65), paint, Vector3(-0.08, 0, sag))    # trunk
	var cabin := _box(body, Vector3(1.62, 0.52, 2.0), Vector3(0, 1.08, 0.15), paint, Vector3(0, 0, sag))
	cabin.scale = Vector3(1, 1, 1)
	_box(body, Vector3(1.64, 0.4, 0.06), Vector3(0, 1.06, -0.86), glass, Vector3(-0.5, 0, sag))   # windscreen
	_box(body, Vector3(1.64, 0.36, 0.06), Vector3(0, 1.06, 1.16), glass, Vector3(0.45, 0, sag))   # rear screen
	for sx: float in [-1.0, 1.0]:
		_box(body, Vector3(0.04, 0.32, 1.7), Vector3(sx * 0.82, 1.1, 0.15), glass, Vector3(0, 0, sag))  # side windows
		_box(body, Vector3(0.03, 0.08, 4.0), Vector3(sx * 0.94, 0.5, 0), dark)                         # rubbing strip
	_box(body, Vector3(1.9, 0.22, 0.12), Vector3(0, 0.42, -2.18), dark)       # bumpers
	_box(body, Vector3(1.9, 0.22, 0.12), Vector3(0, 0.42, 2.18), dark)
	# lights: dead headlights, red tail lights
	for sx: float in [-0.6, 0.6]:
		_box(body, Vector3(0.36, 0.12, 0.04), Vector3(sx, 0.68, -2.16), Fx.glow_mat(Color(0.8, 0.8, 0.7), 0.0) if kind != "burnt" else dark)
		_box(body, Vector3(0.36, 0.12, 0.04), Vector3(sx, 0.7, 2.16), Fx.glow_mat(Color(0.6, 0.05, 0.03), 0.3) if kind != "burnt" else dark)
	# wheels
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.33
	wheel.bottom_radius = 0.33
	wheel.height = 0.24
	wheel.radial_segments = 14
	for sx: float in [-0.86, 0.86]:
		for sz: float in [-1.35, 1.35]:
			var flat := 0.06 if rng.randf() < 0.3 else 0.0
			_mesh(body, wheel, Vector3(sx, 0.33 - flat, sz), tyre, Vector3(0, 0, PI * 0.5))
	# damage: a crumpled panel or missing door on some
	if rng.randf() < 0.5:
		_box(body, Vector3(0.05, 0.5, 1.0), Vector3(0.96, 0.62, -0.3), dark, Vector3(0, rng.randf_range(-0.4, 0.4), 0.2))
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.95, 1.4, 4.4)
	col.shape = bs
	col.position = Vector3(0, 0.7, 0)
	body.add_child(col)

static func car(parent: Node3D, pos: Vector3, rot_y: float, kind := "grey", seed := 0, alarm := false) -> StaticBody3D:
	var body: StaticBody3D = Destructibles.AlarmCar.new() if alarm else StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	parent.add_child(body)
	dress_car(body, kind, seed)
	return body

# Soft flames with flicker + a light; optional smoke column above.
static func fire(parent: Node3D, pos: Vector3, size := 1.0, with_smoke := true, light := true) -> OmniLight3D:
	var p := CPUParticles3D.new()
	p.amount = 18 if not Perf.low else 10
	p.lifetime = 0.8
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35 * size
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3(0, 1.5, 0)
	p.initial_velocity_min = 0.4 * size
	p.initial_velocity_max = 1.0 * size
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.1))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	grad.set_color(1, Color(0.8, 0.12, 0.02, 0.0))
	grad.add_point(0.5, Color(1.0, 0.45, 0.1, 0.8))
	p.color_ramp = grad
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 1.2) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_tex()
	qm.material = m
	p.mesh = qm
	p.position = pos
	parent.add_child(p)
	if with_smoke and not Perf.low:
		smoke(parent, pos + Vector3(0, 1.2 * size, 0), size)
	if not light:
		return null
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.18)
	l.light_energy = 2.5 * size
	l.omni_range = 7.0 * size
	l.position = pos + Vector3(0, 0.8 * size, 0)
	parent.add_child(l)
	return l

static func smoke(parent: Node3D, pos: Vector3, size := 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.direction = Vector3(0.25, 1, 0)
	p.spread = 10.0
	p.gravity = Vector3(0.5, 0.35, 0)
	p.initial_velocity_min = 0.8 * size
	p.initial_velocity_max = 1.5 * size
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.5))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.12, 0.11, 0.1, 0.0))
	grad.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	grad.add_point(0.15, Color(0.1, 0.1, 0.1, 0.5))
	p.color_ramp = grad
	var qm := QuadMesh.new()
	qm.size = Vector2(1.8, 1.8) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_tex()
	qm.material = m
	p.mesh = qm
	p.position = pos
	parent.add_child(p)
