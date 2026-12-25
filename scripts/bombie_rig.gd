class_name BombieRig
extends Node3D

# Loads a Bombie model (assets/bombies/<type>.glb) and poses it procedurally.
# Skeleton: the squad's 18 bones, with "gun" = the jaw (child of head) and "gun2" = the spine
# spikes (collapsed until mutation). Gait styles: "shamble" (limping lurch), "sprint" (runner),
# "heavy" (tank / Brute), "stalk" (specials). Mutation is on the model itself: arms stretch,
# spikes grow out of the back, the jaw hangs open, the veins light up, skin goes raw red.

var btype: String = "shambler"
var skeleton: Skeleton3D
var mesh_inst: MeshInstance3D
var mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var _ids := {}
var _rest := {}
var _phase := 0.0
var _speed := 0.0
var _t := 0.0
var jaw: float = 0.0           # 0 closed .. 1 wide (scream / spit / roar)
var attack: float = 0.0        # 0..1 swipe progress, decays in _process
var mutation: float = 0.0      # eased 0..1
var _mut_target := 0.0
var convulse: float = 0.0      # seconds left
var windup: float = 0.0        # Brute charge / slam wind-up (0..1)
var _flash := 0.0
var _base_albedo := Color.WHITE
var _skin_tint := Color.WHITE

const MUT_TINT := Color(1.18, 0.82, 0.78)

func setup(t: String) -> BombieRig:
	btype = t
	return self

func _ready() -> void:
	var path := Perf.model("res://assets/bombies/%s.glb" % btype)
	var packed: PackedScene = load(path)
	var inst: Node3D = packed.instantiate()
	inst.rotation.y = PI          # models face -Z; Bombie bodies treat +Z as forward
	add_child(inst)
	skeleton = _find(inst, "Skeleton3D")
	mesh_inst = _find(inst, "MeshInstance3D")
	for i in skeleton.get_bone_count():
		_ids[skeleton.get_bone_name(i)] = i
		_rest[skeleton.get_bone_name(i)] = skeleton.get_bone_rest(i).origin
	var m: Material = mesh_inst.mesh.surface_get_material(0)
	if m is StandardMaterial3D:
		mat = (m as StandardMaterial3D).duplicate()
		mat.emission_energy_multiplier = 0.0
		_base_albedo = mat.albedo_color
		mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not Perf.low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.extra_cull_margin = 1.0
	# Glowing eyes ride the head bone.
	eye_mat = Fx.glow_mat(Color(1.0, 0.08, 0.05) if btype != "boss" else Color(1.0, 0.4, 0.05), 7.0)
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	skeleton.add_child(att)
	var em := SphereMesh.new()
	em.radius = 0.018
	em.height = 0.036
	em.radial_segments = 8
	em.rings = 4
	var hs := 0.94 if btype == "screamer" else 1.0
	for ex in [-0.04, 0.04]:
		var e := MeshInstance3D.new()
		e.mesh = em
		e.material_override = eye_mat
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.position = Vector3(ex * hs, 1.7 - 1.55, -0.108)
		att.add_child(e)
	if btype == "spitter":
		var sac := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		sac.mesh = sm
		sac.material_override = Fx.glow_mat(Color(0.45, 1.0, 0.15), 2.2, 0.85)
		var ca := BoneAttachment3D.new()
		ca.bone_name = "chest"
		skeleton.add_child(ca)
		ca.add_child(sac)
		sac.position = Vector3(0, 1.47 - 1.2, -0.1)
	skeleton.set_bone_pose_scale(_ids["gun2"], Vector3.ONE * 0.02)
	pose(0.0, 0.0)

func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null

func _rot(b: String, q: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(_ids[b], q)

func set_mutated(on: bool) -> void:
	_mut_target = 1.0 if on else 0.0
	if on:
		convulse = 0.9

func hit_flash() -> void:
	_flash = 1.0

func gait() -> String:
	match btype:
		"runner":
			return "sprint"
		"tank", "boss":
			return "heavy"
		"spitter", "screamer":
			return "stalk"
	return "shamble"

func _process(delta: float) -> void:
	_t += delta
	attack = maxf(0.0, attack - delta * 2.6)
	mutation = move_toward(mutation, _mut_target, delta * 1.6)
	if convulse > 0.0:
		convulse -= delta
	if mat != null:
		mat.emission_energy_multiplier = 3.2 * mutation * (0.75 + 0.25 * sin(_t * 6.0))
		_flash = maxf(0.0, _flash - delta * 9.0)
		var tint := _base_albedo.lerp(_base_albedo * MUT_TINT, mutation)
		mat.albedo_color = tint.lerp(Color(1.6, 1.25, 1.1), _flash)
	# spikes split out of the spine, arms stretch
	skeleton.set_bone_pose_scale(_ids["gun2"], Vector3.ONE * maxf(0.02, mutation))
	var stretch := 1.0 + 0.28 * mutation
	for s in ["l", "r"]:
		skeleton.set_bone_pose_scale(_ids["up_" + s], Vector3(1, stretch, 1))

# speed01: planar speed / walk speed (0..~2.5)
func pose(speed01: float, delta: float) -> void:
	var g := gait()
	_speed = lerpf(_speed, speed01, clampf(delta * 8.0, 0.0, 1.0)) if delta > 0.0 else speed01
	var sp := clampf(_speed, 0.0, 2.5)
	var rate: float = {"shamble": 3.2, "sprint": 4.4, "heavy": 2.2, "stalk": 3.0}[g]
	_phase = fmod(_phase + delta * (1.5 + rate * sp), TAU)
	var ph := _phase
	var a := clampf(sp, 0.0, 1.4)
	# ---- legs
	var stride: float = {"shamble": 0.42, "sprint": 0.8, "heavy": 0.35, "stalk": 0.45}[g] * a
	for s in ["l", "r"]:
		var p2 := ph + (0.0 if s == "l" else PI)
		var swing := sin(p2) * stride
		var lift := maxf(0.0, cos(p2 + 1.0))
		var bend := -(lift * (1.4 if g == "sprint" else 0.9) + 0.25) * a - 0.12
		if g == "shamble" and s == "l":
			swing *= 0.55      # the dragged leg
			bend *= 0.5
		var sd := -1.0 if s == "l" else 1.0
		var splay := sd * (0.08 + (0.08 if g == "heavy" else 0.0))
		_rot("thigh_" + s, Quaternion(Vector3.BACK, splay) * Quaternion(Vector3.RIGHT, swing + 0.18))
		_rot("shin_" + s, Quaternion(Vector3.RIGHT, bend))
		_rot("foot_" + s, Quaternion(Vector3.RIGHT, -(swing + bend) * 0.5))
	# ---- spine: the hunch
	var hunch: float = {"shamble": 0.55, "sprint": 0.85, "heavy": 0.45, "stalk": 0.35}[g]
	var sway := sin(ph) * (0.12 if g != "sprint" else 0.06) * a
	var limp := (sin(ph * 2.0) * 0.06 if g == "shamble" else 0.0)
	var bob := absf(sin(ph)) * 0.05 * a
	skeleton.set_bone_pose_position(_ids["hips"], _rest["hips"] + Vector3(0, -bob - 0.07, 0))
	_rot("hips", Quaternion(Vector3.FORWARD, sway * 0.5 + limp) * Quaternion(Vector3.UP, -sin(ph) * 0.1 * a))
	var jit := Vector3.ZERO
	if convulse > 0.0:
		jit = Vector3(sin(_t * 61.0), sin(_t * 47.0 + 1.0), sin(_t * 53.0 + 2.0)) * 0.25 * clampf(convulse, 0.0, 1.0)
	var lean := hunch + windup * 0.35 + 0.2 * attack
	# (+X rotation tips a bone's top backwards on these -Z-facing models, so the hunch is negative)
	_rot("chest", Quaternion(Vector3.RIGHT, -lean + jit.x) * Quaternion(Vector3.FORWARD, -sway + jit.z) * Quaternion(Vector3.UP, jit.y))
	# head tips back up to look forward over the hunch; screams throw it back further
	_rot("head", Quaternion(Vector3.RIGHT, lean * 0.75 + 0.35 * jaw + jit.y * 0.5) * Quaternion(Vector3.FORWARD, sin(_t * 1.7) * 0.12))
	# ---- jaw
	var jopen := maxf(jaw, 0.35 * mutation) + (0.15 + 0.1 * sin(_t * 9.0)) * clampf(convulse, 0.0, 1.0)
	_rot("gun", Quaternion(Vector3.RIGHT, 0.75 * clampf(jopen, 0.0, 1.0)))
	# ---- arms: reaching forward and clawing, or swinging in the run
	for s in ["l", "r"]:
		var sd2 := -1.0 if s == "l" else 1.0
		var p3 := ph + (PI if s == "l" else 0.0)
		var up_pitch: float
		var fore_bend: float
		match g:
			"sprint":
				up_pitch = -sin(p3) * 0.9 * a + 0.3
				fore_bend = 1.1
			"heavy":
				up_pitch = 0.35 + sin(p3) * 0.25 * a
				fore_bend = 0.5
			_:
				# long arms hang and swing, claws curled (key art); stalkers reach out
				if g == "stalk":
					up_pitch = 0.9 + sin(p3 + _t) * 0.12
				else:
					up_pitch = 0.25 + sin(p3) * 0.35 * a + sin(_t * 1.3 + sd2) * 0.06
				fore_bend = 0.4 + 0.15 * sin(_t * 2.3 + sd2)
		# swipe: arms go up, then rake down across
		if attack > 0.0:
			var k := 1.0 - attack
			up_pitch = lerpf(2.4, 0.2, clampf(k * 1.6, 0.0, 1.0)) if (s == "r" or g != "heavy") else up_pitch
			fore_bend = 0.4
		if windup > 0.0:
			up_pitch = lerpf(up_pitch, 2.6, windup)
		up_pitch += lean * 0.85     # cancel the chest's forward tip so the arms still hang
		_rot("up_" + s, Quaternion(Vector3.BACK, sd2 * (0.18 + 0.1 * mutation)) * Quaternion(Vector3.RIGHT, up_pitch + jit.x))
		_rot("fore_" + s, Quaternion(Vector3.RIGHT, fore_bend))
		_rot("hand_" + s, Quaternion(Vector3.RIGHT, 0.3) * Quaternion(Vector3.FORWARD, sd2 * 0.2))
