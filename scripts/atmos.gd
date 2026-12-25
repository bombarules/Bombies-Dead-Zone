class_name Atmos
extends RefCounted

# Faked volumetrics for the Compatibility renderer (no volumetric fog on GLES3 / phones):
#   shaft() - a soft additive cone of light hanging under a lamp, brightest at the top,
#             fading out at the edges (view-angle fresnel) and toward the floor, with slow
#             dust motes drifting through it.
#   haze()  - large camera-facing cards of soft drifting noise, spread through a volume:
#             reads as the murky air of the key art. Fades near the camera and near walls.
# On low-end devices (Perf.low) the haze is thinned out and the motes are dropped.

static var _shaft_shader: Shader
static var _haze_shader: Shader

static func _shaft_mat(color: Color, strength: float) -> ShaderMaterial:
	if _shaft_shader == null:
		_shaft_shader = Shader.new()
		_shaft_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.4, 1.0);
uniform float strength = 0.12;
varying float h;
void vertex() { h = UV.y; }
void fragment() {
	// UV.y: 0 at the top of the cone, 1 at the floor
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float fall = pow(1.0 - h, 1.7);
	float shimmer = 0.85 + 0.15 * sin(TIME * 0.7 + h * 9.0 + UV.x * 25.0);
	ALBEDO = tint.rgb * strength * edge * fall * shimmer;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shaft_shader
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	return m

static func _haze_mat(color: Color, density: float) -> ShaderMaterial:
	if _haze_shader == null:
		_haze_shader = Shader.new()
		_haze_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float density = 0.06;
uniform float seed = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void vertex() {
	// billboard around the card's own centre
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = 1.0 - smoothstep(0.35, 1.0, length(uv));
	vec2 q = UV * 2.3 + vec2(TIME * 0.018 + seed, TIME * 0.007);
	float n = noise(q) * 0.6 + noise(q * 2.7 + seed) * 0.4;
	// soft particles: fade where the card cuts into geometry, and right in front of the camera
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -vp.z / vp.w;
	float soft = clamp((scene_z - (-VERTEX.z)) / 1.5, 0.0, 1.0);
	float near = clamp((-VERTEX.z - 1.0) / 4.0, 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = density * r * (0.45 + n) * soft * near;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _haze_shader
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("density", density)
	m.set_shader_parameter("seed", randf() * 50.0)
	return m

static func shaft(parent: Node3D, top: Vector3, color: Color, length: float, radius: float, strength: float = 0.13) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 16 if not Perf.low else 10
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = _shaft_mat(color, strength * (0.8 if Perf.low else 1.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = top - Vector3(0, length * 0.5, 0)
	parent.add_child(mi)
	if Perf.low:
		return
	# dust motes drifting in the beam
	var p := CPUParticles3D.new()
	p.amount = 12
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(radius * 0.55, length * 0.4, radius * 0.55)
	p.direction = Vector3(0.2, -1, 0.1)
	p.spread = 60.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.12
	p.gravity = Vector3.ZERO
	var qm := QuadMesh.new()
	qm.size = Vector2(0.016, 0.016)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.albedo_color = Color(color.r, color.g, color.b, 0.55)
	qm.material = dm
	p.mesh = qm
	p.position = top - Vector3(0, length * 0.5, 0)
	parent.add_child(p)

static func haze(parent: Node3D, center: Vector3, extent: Vector3, color: Color, count: int, density: float = 0.07) -> void:
	var n := count / 2 if Perf.low else count
	var rng := RandomNumberGenerator.new()
	rng.seed = int(center.x * 13.0 + center.z * 7.0) + count
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = _haze_mat(color, density)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s := rng.randf_range(5.0, 9.0)
		mi.scale = Vector3(s * 1.6, s * 0.7, 1.0)
		mi.position = center + Vector3(rng.randf_range(-0.5, 0.5) * extent.x, rng.randf_range(-0.5, 0.5) * extent.y, rng.randf_range(-0.5, 0.5) * extent.z)
		mi.extra_cull_margin = s
		parent.add_child(mi)
