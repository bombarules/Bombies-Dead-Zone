extends SceneTree
# Close-ups of each Bombie type (front three-quarter), for comparing with the concept art.
#   xvfb-run -a godot --rendering-driver opengl3 --script tests/bombie_closeups.gd
const TYPES := ["shambler", "runner", "tank", "spitter", "screamer", "boss"]
var rig: BombieRig
var cam: Camera3D
var i := 0
var t := 0.0
var mutated := false

func _initialize() -> void:
	mutated = OS.has_environment("MUT")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.09, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.5)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var key := DirectionalLight3D.new(); key.light_energy = 1.3; key.rotation_degrees = Vector3(-30, -140, 0); key.shadow_enabled = true; root.add_child(key)
	var rim := OmniLight3D.new(); rim.light_color = Color(1.0, 0.6, 0.3); rim.light_energy = 3.0; rim.omni_range = 6; rim.position = Vector3(-1.5, 2.2, -1.8); root.add_child(rim)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); fl.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.12, 0.12, 0.12); fl.material_override = fm; root.add_child(fl)
	cam = Camera3D.new(); cam.fov = 35; root.add_child(cam); cam.current = true
	_load()

func _load() -> void:
	if rig != null:
		rig.queue_free()
	rig = BombieRig.new().setup(TYPES[i])
	root.add_child(rig)
	if mutated:
		rig.set_mutated(true)
	var s: float = {"boss": 2.15, "tank": 1.32}.get(TYPES[i], 1.0)
	rig.scale = Vector3.ONE * s
	cam.position = Vector3(1.4, 1.35, 2.6) * s
	cam.look_at(Vector3(0, 1.05 * s, 0), Vector3.UP)
	t = 0.0

var _first := true
func _process(delta: float) -> bool:
	if _first:
		_first = false
		_load()
	t += delta
	rig.convulse = 0.0
	rig.pose(0.0 if TYPES[i] != "runner" else 0.6, delta)
	if t > 1.6 and Engine.get_process_frames() > 3:
		root.get_texture().get_image().save_png("/tmp/bc_%s%s.png" % [TYPES[i], "_m" if mutated else ""])
		i += 1
		if i >= TYPES.size():
			quit()
			return false
		_load()
	return false
