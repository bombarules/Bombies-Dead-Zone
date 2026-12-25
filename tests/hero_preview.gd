extends SceneTree
# Studio turnaround of the hero for checking against the reference sheets.
#   xvfb-run -a godot --path . --script tests/hero_preview.gd
# Each view: [name, camera pos, look-at, raise, walk_phase, speed, fov]
var rig: HeroRig
var cam: Camera3D
var key: DirectionalLight3D
var step := 0
var t := 0.0
var out := "/tmp/heroshots"
var views := [
	["front", Vector3(0, 1.0, -4.3), Vector3(0, .95, 0), 0.0, 0.0, 0.0, 32.0],
	["threeq", Vector3(2.4, 1.0, -3.5), Vector3(0, .95, 0), 0.0, 0.0, 0.0, 32.0],
	["side", Vector3(4.3, 1.0, 0.0), Vector3(0, .95, 0), 0.0, 0.0, 0.0, 32.0],
	["back", Vector3(0, 1.0, 4.3), Vector3(0, .95, 0), 0.0, 0.0, 0.0, 32.0],
	["face", Vector3(0, 1.66, -1.05), Vector3(0, 1.63, 0), 0.0, 0.0, 0.0, 32.0],
	["hood34", Vector3(-.75, 1.7, -.8), Vector3(0, 1.62, 0), 0.0, 0.0, 0.0, 32.0],
	["tank34", Vector3(1.0, 1.45, 1.1), Vector3(0, 1.3, 0), 0.0, 0.0, 0.0, 32.0],
	["gun", Vector3(-.2, .95, -1.5), Vector3(.12, .95, 0), 0.0, 0.0, 0.0, 32.0],
	["legs", Vector3(0, .5, -2.2), Vector3(0, .5, 0), 0.0, 0.0, 0.0, 32.0],
	["raised", Vector3(-1.5, 1.35, -2.2), Vector3(0, 1.15, -.15), 1.0, 0.0, 0.0, 32.0],
	["run_a", Vector3(4.3, 1.0, 0.0), Vector3(0, .95, 0), 0.0, 0.5, 1.0, 32.0],
	["run_b", Vector3(4.3, 1.0, 0.0), Vector3(0, .95, 0), 0.0, 2.6, 1.0, 32.0],
	["run_c", Vector3(4.3, 1.0, 0.0), Vector3(0, .95, 0), 0.0, 4.2, 1.0, 32.0],
	["run_front", Vector3(-2.0, 1.1, -3.8), Vector3(0, .95, 0), 0.0, 1.2, 1.0, 32.0],
]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.1, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	key = DirectionalLight3D.new(); key.light_energy = 1.0; key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true; root.add_child(key)
	var floor_mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(14, 14); floor_mi.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.13, 0.13, 0.13); floor_mi.material_override = fm; root.add_child(floor_mi)
	var wall := MeshInstance3D.new(); var wm := SphereMesh.new(); wm.radius = 9.0; wm.height = 18.0; wm.flip_faces = true; wall.mesh = wm
	var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color(0.16, 0.16, 0.16); wall.material_override = wmat; root.add_child(wall)
	rig = HeroRig.new()
	if OS.has_environment("HERO_SCENE"):
		rig.scene_path = OS.get_environment("HERO_SCENE")
		out = "/tmp/" + rig.scene_path.get_file().get_basename() + "shots"
		DirAccess.make_dir_recursive_absolute(out)
	if OS.has_environment("HERO_WEAPON"):
		rig.weapon = int(OS.get_environment("HERO_WEAPON"))
		rig.weapons = [{"style": "pistol", "foregrip": Vector3(-.03, -.1, -.02), "muzzle": Vector3(0, .035, -.2)},
			{"style": "melee", "foregrip": Vector3.ZERO, "muzzle": Vector3(0, .03, -.5)}]
	root.add_child(rig)
	cam = Camera3D.new(); root.add_child(cam); cam.current = true

func _process(delta: float) -> bool:
	t += delta
	if t < 0.5:
		return false
	if step >= views.size():
		quit(); return true
	var v: Array = views[step]
	cam.position = v[1]
	cam.fov = v[6]
	cam.look_at(v[2], Vector3.UP)
	# soft studio key: above and to the camera's left, always lighting what the camera sees
	var kp: Vector3 = cam.position + cam.global_transform.basis.x * -1.6 + Vector3(0, 2.2, 0)
	key.look_at_from_position(kp, v[2], Vector3.UP)
	rig.set_pose(v[4], v[5], v[3], 0.0, delta)
	if t > 0.5 + 0.4 * (step + 1):
		root.get_texture().get_image().save_png("%s/%s.png" % [out, v[0]])
		step += 1
	return false
