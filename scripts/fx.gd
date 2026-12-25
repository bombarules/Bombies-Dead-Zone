class_name Fx
extends RefCounted

# Shared one-shot effects. Everything is procedural (no textures) and cheap:
# ripples share one mesh + one material and are capped, so a horde running
# through the flooded garage can't flood the scene with nodes.

const MAX_RIPPLES := 70
static var _ripple_mesh: QuadMesh
static var _ripple_mat: ShaderMaterial
static var _ripple_count: int = 0

# Expanding ring on the water surface: what makes flanking runners readable in the dark.
static func ripple(parent: Node, pos: Vector3, size: float = 1.0, life: float = 1.1, strength: float = 1.0) -> void:
	if parent == null or _ripple_count >= MAX_RIPPLES:
		return
	if _ripple_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
instance uniform float age = 0.0;
instance uniform float strength = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ring_r = mix(0.12, 0.92, sqrt(age));
	float w = mix(0.05, 0.14, age);
	float ring = smoothstep(w, 0.0, abs(r - ring_r));
	float ring2 = smoothstep(w * 0.7, 0.0, abs(r - ring_r * 0.62)) * 0.5;
	float fade = (1.0 - age) * (1.0 - age);
	ALBEDO = vec3(0.55, 0.68, 0.6) * (ring + ring2) * fade * strength;
}
"""
		_ripple_mat = ShaderMaterial.new()
		_ripple_mat.shader = sh
		_ripple_mesh = QuadMesh.new()
		_ripple_mesh.size = Vector2(2, 2)
		_ripple_mesh.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.mesh = _ripple_mesh
	mi.material_override = _ripple_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = Vector3(pos.x, pos.y + 0.02, pos.z)
	mi.scale = Vector3.ONE * size
	mi.set_instance_shader_parameter("strength", strength)
	_ripple_count += 1
	var tw := mi.create_tween()
	tw.tween_method(func(a: float) -> void: mi.set_instance_shader_parameter("age", a), 0.0, 1.0, life)
	tw.tween_callback(func() -> void:
		_ripple_count -= 1
		mi.queue_free())

static var _puddle_shader: Shader

# Liquid on the floor: irregular edge, dark translucent body, wet sheen, a slow glow
# pulse for acid. Put it on a horizontal QuadMesh.
static func puddle_mat(tint: Color, glow: float, alpha: float, seed: float = 0.0) -> ShaderMaterial:
	if _puddle_shader == null:
		_puddle_shader = Shader.new()
		_puddle_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.3, 0.9, 0.1);
uniform float glow = 0.6;
uniform float alpha = 0.8;
uniform float seed = 0.0;
instance uniform float fade = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	float edge = 0.86 + 0.07 * sin(a * 3.0 + seed) + 0.05 * sin(a * 7.0 + seed * 2.3) + 0.03 * sin(a * 13.0 + seed * 5.1);
	float mask = smoothstep(edge, edge - 0.12, r);
	float pulse = 0.65 + 0.35 * sin(TIME * 1.6 + r * 7.0 + seed);
	float rim = smoothstep(edge - 0.25, edge - 0.04, r) * mask;
	ALBEDO = tint * (0.18 + 0.25 * rim);
	EMISSION = tint * glow * (pulse * (0.35 + 0.65 * (1.0 - r)) + rim * 0.6);
	ROUGHNESS = 0.04;
	METALLIC = 0.35;
	SPECULAR = 0.8;
	ALPHA = mask * alpha * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _puddle_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("seed", seed)
	return m

static func puddle_mesh(radius: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	return q

static func glow_mat(c: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

# A short-lived coloured flash of light + expanding sphere (explosions, screams, ignitions).
static func flash(parent: Node, pos: Vector3, color: Color, radius: float, energy: float = 6.0, life: float = 0.45) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius * 2.2
	root.add_child(l)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	var m := glow_mat(color, 3.0, 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * radius * 0.25
	root.add_child(mi)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_property(l, "light_energy", 0.0, life * 1.3)
	tw.chain().tween_callback(root.queue_free)

# Burst of particles (blood/acid/sparks).
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 24, speed: float = 4.0, size: float = 0.07, life: float = 0.7) -> void:
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	p.mesh = bm
	p.material_override = glow_mat(color, 1.5)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var t := p.get_tree().create_timer(life + 0.3)
	t.timeout.connect(p.queue_free)

# Damage every alive squad member within radius (spitter acid, boss slam).
static func hurt_squad(tree: SceneTree, pos: Vector3, radius: float, dmg: float) -> void:
	for m in tree.get_nodes_in_group("squad"):
		if m.get("alive") and (m as Node3D).global_position.distance_to(pos) <= radius:
			m.take_damage(dmg)


# Spitter projectile: an acid glob lobbed in an arc, leaves an acid puddle.
# Acid sprayer droplet: a short glowing arc that splashes where it lands (pure visual; damage
# is dealt by the sprayer's cone test).
# A short vibration on phones (hits, blasts, shotgun kick).
static func buzz(ms: int) -> void:
	if Perf.low and (OS.get_name() == "Android" or OS.get_name() == "iOS"):
		Input.vibrate_handheld(ms)

class AcidDrop extends MeshInstance3D:
	var velocity := Vector3.ZERO
	var _age := 0.0
	static var _mesh: SphereMesh
	static var _mat: Material

	func _ready() -> void:
		if _mesh == null:
			_mesh = SphereMesh.new()
			_mesh.radius = 0.03
			_mesh.height = 0.06
			_mesh.radial_segments = 6
			_mesh.rings = 3
			_mat = Fx.glow_mat(Color(0.5, 1.0, 0.2), 2.2)
		mesh = _mesh
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _physics_process(delta: float) -> void:
		_age += delta
		velocity.y -= 9.0 * delta
		position += velocity * delta
		scale = Vector3.ONE * (1.0 + _age * 2.0)
		if _age > 0.55 or position.y < 0.05:
			queue_free()


class AcidGlob extends Node3D:
	var velocity := Vector3.ZERO
	var _age := 0.0
	var level: Node = null

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		mi.mesh = sm
		mi.material_override = Fx.glow_mat(Color(0.45, 1.0, 0.15), 3.0)
		add_child(mi)
		var l := OmniLight3D.new()
		l.light_color = Color(0.4, 1.0, 0.2)
		l.light_energy = 1.2
		l.omni_range = 3.0
		add_child(l)

	func _physics_process(delta: float) -> void:
		_age += delta
		velocity.y -= 14.0 * delta
		position += velocity * delta
		# Direct hit on a squad member, or the floor.
		for m in get_tree().get_nodes_in_group("squad"):
			if m.get("alive") and ((m as Node3D).global_position + Vector3(0, 0.0, 0)).distance_to(global_position + Vector3(0, -0.5, 0)) < 0.9:
				m.take_damage(9.0)
				_land()
				return
		if position.y <= 0.15 or _age > 4.0:
			_land()

	func _land() -> void:
		var p := AcidPuddle.new()
		get_parent().add_child(p)
		p.global_position = Vector3(global_position.x, 0.05, global_position.z)
		Fx.burst(get_parent(), global_position, Color(0.45, 1.0, 0.15), 18, 3.0)
		queue_free()


# Acid puddle: burns and slows any squad member standing in it.
class AcidPuddle extends Node3D:
	const RADIUS := 1.5
	const LIFE := 7.0
	var _age := 0.0
	var _tick := 0.0
	var _mi: MeshInstance3D

	func _ready() -> void:
		add_to_group("acid_puddle")
		_mi = MeshInstance3D.new()
		_mi.mesh = Fx.puddle_mesh(RADIUS * 1.1)
		_mi.material_override = Fx.puddle_mat(Color(0.3, 0.72, 0.1), 0.4, 0.78, randf() * 10.0)
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi.position.y = 0.02
		_mi.rotation.y = randf() * TAU
		add_child(_mi)
		var l := OmniLight3D.new()
		l.light_color = Color(0.35, 1.0, 0.15)
		l.light_energy = 0.9
		l.omni_range = 4.0
		l.position.y = 0.5
		add_child(l)

	func _process(delta: float) -> void:
		_age += delta
		_tick += delta
		if _tick >= 0.5:
			_tick = 0.0
			for m in get_tree().get_nodes_in_group("squad"):
				if m.get("alive"):
					var d := Vector2(m.global_position.x - global_position.x, m.global_position.z - global_position.z).length()
					if d <= RADIUS:
						m.take_damage(5.0)
		_mi.set_instance_shader_parameter("fade", clampf((LIFE - _age) / 1.5, 0.0, 1.0) * clampf(_age * 4.0, 0.0, 1.0))
		if _age >= LIFE:
			queue_free()
