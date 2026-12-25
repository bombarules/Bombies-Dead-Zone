extends SceneTree
# Line-up of every Bombie type, normal and mutated, for checking the models.
#   xvfb-run -a godot --path . --script tests/bombie_preview.gd
var rigs: Array = []
var cam: Camera3D
var t := 0.0
var shots := 0
const TYPES := ["shambler", "runner", "tank", "spitter", "screamer", "boss"]

func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.1, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var key := DirectionalLight3D.new(); key.light_energy = 1.2; key.rotation_degrees = Vector3(-35, -150, 0); key.shadow_enabled = true; root.add_child(key)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(30, 30); fl.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.14, 0.14, 0.14); fl.material_override = fm; root.add_child(fl)
	var x := -6.5
	for ty in TYPES:
		var sc: float = {"tank": 1.35, "boss": 2.15, "runner": 0.92}.get(ty, 1.0)
		for mutated in [false, true]:
			if ty == "boss" and mutated:
				continue
			var r := BombieRig.new().setup(ty)
			r.scale = Vector3.ONE * sc
			r.position = Vector3(x, 0, 0)
			root.add_child(r)
			rigs.append([r, mutated])
			x += 1.2 * sc
	cam = Camera3D.new(); cam.fov = 40; root.add_child(cam); cam.current = true

func _process(delta: float) -> bool:
	t += delta
	for e in rigs:
		var r: BombieRig = e[0]
		if t > 0.3 and e[1] and r.mutation == 0.0:
			r.set_mutated(true)
			r.convulse = 0.0
		r.pose(0.5 if t < 3.0 else 1.0, delta)
	if t > 2.5 and shots == 0:
		cam.position = Vector3(0.0, 1.3, 11.0); cam.look_at(Vector3(0.0, 1.1, 0), Vector3.UP)
		root.get_texture().get_image().save_png("/tmp/bombies_lineup.png"); shots = 1
	elif t > 3.2 and shots == 1:
		cam.position = Vector3(-5.9, 1.4, 2.6); cam.look_at(Vector3(-5.9, 1.2, 0), Vector3.UP)
		root.get_texture().get_image().save_png("/tmp/bombies_close.png"); shots = 2
	elif t > 3.9 and shots == 2:
		cam.position = Vector3(6.4, 2.0, 5.0); cam.look_at(Vector3(6.1, 1.8, 0), Vector3.UP)
		root.get_texture().get_image().save_png("/tmp/bombies_boss.png"); shots = 3
	elif shots == 3:
		quit()
	return false
