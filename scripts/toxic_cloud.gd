class_name ToxicCloud
extends Area3D

# Lingering acid cloud: damages + slows Bombies that stand in it.
# Combos (the engineer's trap grid as a live puzzle):
#  - Released over flood water, the acid spreads: the cloud keeps growing and lasts longer.
#  - A mine or frag going off inside it ignites the whole cloud into a fireball.

const DPS := 16.0
const DURATION := 6.0
const WATER_DURATION := 9.5
const RADIUS := 3.0
const WATER_RADIUS := 5.0

static var _spread_hint_shown := false

var level: Node = null
var radius: float = RADIUS
var _duration: float = DURATION
var _spreading := false
var _age: float = 0.0
var _tick: float = 0.0
var _visual: MeshInstance3D
var _shape: CylinderShape3D
var _mat: StandardMaterial3D
var _light: OmniLight3D

func _ready() -> void:
	add_to_group("toxic_cloud")
	collision_layer = 0
	collision_mask = 2 # only Bombies
	monitoring = true
	monitorable = false
	var shape := CollisionShape3D.new()
	_shape = CylinderShape3D.new()
	_shape.radius = RADIUS
	_shape.height = 2.5
	shape.shape = _shape
	shape.position = Vector3(0, 1.0, 0)
	add_child(shape)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.25, 0.85, 0.2, 0.2)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.emission_enabled = true
	_mat.emission = Color(0.15, 0.7, 0.1)
	_mat.emission_energy_multiplier = 0.8
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 2.2
	_visual = MeshInstance3D.new()
	_visual.mesh = mesh
	_visual.material_override = _mat
	_visual.position = Vector3(0, 1.1, 0)
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visual)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.3, 1.0, 0.2)
	_light.light_energy = 0.8
	_light.omni_range = 6.0
	_light.position = Vector3(0, 1.2, 0)
	add_child(_light)
	call_deferred("_check_water")

func _check_water() -> void:
	if level == null:
		var g := get_tree().get_first_node_in_group("game")
		if g != null:
			level = g.get("level")
	if level != null and level.has_method("in_water") and level.in_water(global_position):
		_spreading = true
		_duration = WATER_DURATION
		_mat.albedo_color = Color(0.3, 0.95, 0.2, 0.24)
		if not _spread_hint_shown:
			_spread_hint_shown = true
			var g := get_tree().get_first_node_in_group("game")
			if g != null and g.get("hud") != null:
				g.hud.show_message("Acid spreads through the water", 2.5)

func _process(delta: float) -> void:
	_age += delta
	_tick += delta
	if _spreading:
		radius = lerpf(RADIUS, WATER_RADIUS, clampf(_age / 4.0, 0.0, 1.0))
		_shape.radius = radius
		# The spreading film shows on the water as slow green rings.
		if int(_age * 2.0) != int((_age - delta) * 2.0) and level != null:
			Fx.ripple(get_parent(), Vector3(global_position.x, level.water_y(), global_position.z), radius * 0.9, 1.4, 0.7)
	if _tick >= 0.5:
		_tick = 0.0
		for body in get_overlapping_bodies():
			if body is Bombie:
				body.take_damage(DPS * 0.5)
				body.slow_timer = 1.0
	if _visual != null:
		var s := 1.0 + sin(_age * 3.0) * 0.04
		_visual.scale = Vector3(radius * s, 1.0, radius * s)
	var fade := clampf((_duration - _age) / 1.0, 0.0, 1.0)
	_light.light_energy = 0.8 * fade
	if _age >= _duration:
		queue_free()

func contains(p: Vector3) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() <= radius + 0.6

# Fireball: everything in the cloud burns. Called by mines and frag grenades.
func ignite(sfx: Sfx = null) -> void:
	if is_queued_for_deletion():
		return
	var r := radius + 1.0
	Fx.flash(get_parent(), global_position + Vector3(0, 1.0, 0), Color(1.0, 0.5, 0.12), r * 1.3, 9.0, 0.7)
	Fx.burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(1.0, 0.55, 0.15), 50, 7.0, 0.09, 0.9)
	if sfx != null:
		sfx.play("boom", 0.0)
	for b in get_tree().get_nodes_in_group("bombie"):
		if b is Bombie and not b._dead:
			var d: float = Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
			if d <= r:
				b.take_damage(200.0 * (1.0 - 0.5 * d / r))
				b.ignite(3.0)
	var g := get_tree().get_first_node_in_group("game")
	if g != null and g.get("hud") != null:
		g.hud.show_message("IGNITION", 1.8)
	queue_free()

static func ignite_at(tree: SceneTree, p: Vector3, sfx: Sfx = null) -> bool:
	var lit := false
	for c in tree.get_nodes_in_group("toxic_cloud"):
		if c.contains(p):
			c.ignite(sfx)
			lit = true
	return lit
