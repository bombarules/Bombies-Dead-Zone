class_name HeroRig
extends Node3D

# A squad member: ONE skinned mesh with ONE material/atlas (hero / veteran / survivor .glb),
# driven by an 18-bone skeleton. Posed procedurally: walk/run cycle, crouch (cover), weapon
# low-ready / raised, recoil kick, machete swing, and two-bone IK so the hands stay on the weapon.
# Each model carries two weapons: the primary on the "gun" bone, the secondary on "gun2";
# the one not in use is collapsed to nothing (bone scale ~0).

const HERO_SCENE := "res://assets/hero/hero.glb"
const VETERAN_SCENE := "res://assets/hero/veteran.glb"
const UPPER := 0.27          # shoulder -> elbow
const FORE := 0.36           # elbow -> fist centre
const GUN_REST := Vector3(0.26, 1.0, -0.28)
const FOREGRIP := Vector3(0.0, -0.085, -0.25)   # gun-local
const MUZZLE := Vector3(0.0, 0.04, -0.68)       # gun-local

var skeleton: Skeleton3D
var mesh_inst: MeshInstance3D
var raise: float = 0.0            # 0 = low-ready, 1 = shouldered/aiming
var scene_path: String = HERO_SCENE   # set before adding to the tree
var weapon: int = 0                   # 0 = primary ("gun" bone), 1 = secondary ("gun2")
var crouch: float = 0.0               # 0..1, behind cover
var kick: float = 0.0                 # recoil, decays in the owner
var swing: float = -1.0               # machete swing progress 0..1, <0 when not swinging
# per weapon: style "rifle" | "pistol" | "melee", left-hand point and muzzle in gun-local space
var weapons: Array = [{"style": "rifle", "foregrip": FOREGRIP, "muzzle": MUZZLE}, {"style": "rifle", "foregrip": FOREGRIP, "muzzle": MUZZLE}]
var _drop: float = 0.0
var _ids := {}
var _rest := {}

func _ready() -> void:
	var packed: PackedScene = load(Perf.model(scene_path))
	var inst: Node = packed.instantiate()
	add_child(inst)
	skeleton = _find_skeleton(inst)
	mesh_inst = _find_mesh(inst)
	for i in skeleton.get_bone_count():
		_ids[skeleton.get_bone_name(i)] = i
		_rest[skeleton.get_bone_name(i)] = skeleton.get_bone_rest(i).origin
	if mesh_inst != null:
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh_inst.extra_cull_margin = 1.0
	set_pose(0.0, 0.0, 0.0, 0.0, 0.0)

func hero_material() -> Material:
	if mesh_inst != null and mesh_inst.mesh != null:
		return mesh_inst.mesh.surface_get_material(0)
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _rot(bone: String, q: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(_ids[bone], q)

func _pos(bone: String, p: Vector3) -> void:
	skeleton.set_bone_pose_position(_ids[bone], _rest[bone] + p)

static func _down_basis(dir: Vector3) -> Basis:
	# Basis whose local -Y axis points along dir (rest pose = identity).
	var y := -dir.normalized()
	var x := y.cross(Vector3(0, 0, 1))
	if x.length() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

func _arm_ik(side: String, target: Vector3, chest_q: Quaternion = Quaternion.IDENTITY) -> void:
	var sx := -1.0 if side == "l" else 1.0
	# shoulder follows the chest lean / twist
	var chest_o := Vector3(0, 1.2, 0)   # chest joint, model space
	var shoulder := chest_o + chest_q * (Vector3(sx * 0.215, 1.45, 0.0) - chest_o) - Vector3(0, _drop, 0)
	var to := target - shoulder
	var d := clampf(to.length(), 0.08, UPPER + FORE - 0.003)
	var dir := to.normalized()
	var x := (d * d + UPPER * UPPER - FORE * FORE) / (2.0 * d)
	var h := sqrt(maxf(UPPER * UPPER - x * x, 0.0))
	var hint := Vector3(sx * 0.3, -0.8, 0.75)   # elbows point back and down, not out
	hint = (hint - dir * hint.dot(dir)).normalized()
	var elbow := shoulder + dir * x + hint * h
	var b1 := _down_basis(elbow - shoulder)
	var b2 := _down_basis(shoulder + dir * d - elbow)
	_rot("up_" + side, chest_q.inverse() * b1.get_rotation_quaternion())
	_rot("fore_" + side, (b1.inverse() * b2).get_rotation_quaternion())

func _bone_name() -> String:
	return "gun" if weapon == 0 else "gun2"

func muzzle_global() -> Vector3:
	var gi: int = _ids[_bone_name()]
	var t: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(gi)
	return t * (weapons[weapon]["muzzle"] as Vector3)

func set_pose(walk_phase: float, speed01: float, raise_v: float, pitch: float, delta: float) -> void:
	raise = raise_v
	var r := clampf(raise_v, 0.0, 1.0)
	var c := clampf(crouch, 0.0, 1.0)
	speed01 *= (1.0 - 0.5 * c)
	# --- legs: stride, knee flex through the swing, heel strike / toe-off; crouch folds them
	var amp := 0.62 * speed01
	for s in ["l", "r"]:
		var ph := walk_phase + (0.0 if s == "l" else PI)
		var swing_l := sin(ph) * amp + 0.06 * speed01
		var lift := maxf(0.0, cos(ph + 1.0))
		var bend := -(lift * 1.2 + 0.14) * speed01 - 0.04
		var sd := -1.0 if s == "l" else 1.0
		var splay := sd * (0.1 - 0.05 * speed01 + 0.06 * c)
		var toe := -sd * (0.3 - 0.2 * speed01)
		var thigh := swing_l + 1.15 * c
		bend += -2.05 * c
		var foot := clampf(-(swing_l + bend) * 0.55 + sin(ph) * 0.22 * speed01, -0.55, 0.45) + 0.85 * c
		_rot("thigh_" + s, Quaternion(Vector3.BACK, splay) * Quaternion(Vector3.RIGHT, thigh))
		_rot("shin_" + s, Quaternion(Vector3.RIGHT, bend))
		_rot("foot_" + s, Quaternion(Vector3.BACK, -splay) * Quaternion(Vector3.UP, toe) * Quaternion(Vector3.RIGHT, foot))
	_drop = 0.36 * c
	var bob := absf(sin(walk_phase)) * 0.035 * speed01 + 0.02 * speed01
	_pos("hips", Vector3(0, -bob - _drop, 0.06 * c))
	_rot("hips", Quaternion(Vector3.UP, -sin(walk_phase) * 0.07 * speed01))
	# --- torso leans into the run and counter-twists against the hips
	var lean := 0.22 * speed01 * (1.0 - 0.5 * r) + 0.25 * c * (1.0 - r)
	var chest_q := Quaternion(Vector3.UP, sin(walk_phase) * 0.13 * speed01) * Quaternion(Vector3.RIGHT, -lean)
	_rot("chest", chest_q)
	_rot("head", Quaternion(Vector3.RIGHT, clampf(pitch, -0.8, 0.8) * 0.8 + lean * 0.7))
	# --- weapon pose by style
	var w: Dictionary = weapons[weapon]
	var style: String = w["style"]
	var gp: Vector3
	var gq: Quaternion
	var two_hand := true
	match style:
		"pistol":
			var low_p := Vector3(0.3, 0.9, -0.06 - 0.06 * speed01)
			var up_p := Vector3(0.06, 1.36, -0.46)
			gp = low_p.lerp(up_p, r)
			gq = Quaternion(Vector3.RIGHT, lerpf(-1.35 + 0.3 * speed01, clampf(pitch, -0.9, 0.9), r))
			two_hand = r > 0.5
		"melee":
			two_hand = false
			if swing >= 0.0:
				# diagonal chop: high right -> low left, blade leading
				var t := clampf(swing, 0.0, 1.0)
				var e := t * t * (3.0 - 2.0 * t)
				gp = Vector3(0.32, 1.5, -0.12).lerp(Vector3(-0.12, 0.98, -0.5), e)
				gq = Quaternion(Vector3.UP, lerpf(-0.3, 0.9, e)) * Quaternion(Vector3.RIGHT, lerpf(1.3, -1.2, e))
			else:
				var low_m := Vector3(0.3, 0.92, -0.08 - 0.06 * speed01)
				var up_m := Vector3(0.28, 1.34, -0.2)
				gp = low_m.lerp(up_m, r)
				gq = Quaternion(Vector3.RIGHT, lerpf(-1.1 + 0.3 * speed01, 0.9, r))
		_:
			var low_r := Vector3(0.34, 0.92, -0.1 - 0.08 * speed01)   # hangs outside the thigh
			var up_r := Vector3(0.09, 1.3, -0.26)
			gp = low_r.lerp(up_r, r)
			gq = Quaternion(Vector3.RIGHT, lerpf(-1.28 + 0.4 * speed01, clampf(pitch, -0.9, 0.9), r))
	gp += Vector3(0, absf(sin(walk_phase)) * 0.02 * speed01, -sin(walk_phase) * 0.05 * speed01 * (1.0 - r))
	gp.y -= _drop
	# recoil: weapon jumps back and the muzzle climbs
	var gb0 := Basis(gq)
	gp += gb0 * Vector3(0, 0.01, 0.07) * kick
	gq = gq * Quaternion(Vector3.RIGHT, 0.22 * kick)
	var active := _bone_name()
	var idle := "gun2" if weapon == 0 else "gun"
	skeleton.set_bone_pose_position(_ids[active], _rest[active] + (gp - GUN_REST))
	_rot(active, gq)
	skeleton.set_bone_pose_scale(_ids[active], Vector3.ONE)
	skeleton.set_bone_pose_position(_ids[idle], _rest[idle] + (gp - GUN_REST))
	skeleton.set_bone_pose_scale(_ids[idle], Vector3.ONE * 0.0005)
	var gb := Basis(gq)
	_arm_ik("r", gp, chest_q)
	var fg := gp + gb * (w["foregrip"] as Vector3)
	var sw := sin(walk_phase) * speed01
	var left_rest := Vector3(-0.35, 0.9 + 0.03 * speed01 + maxf(-sw, 0.0) * 0.1, -0.03 - 0.08 * speed01 + sw * 0.24) - Vector3(0, _drop, 0)
	if style == "melee":
		left_rest = Vector3(-0.3, 1.0 + 0.2 * r, -0.2 * r - 0.04 + sw * 0.2) - Vector3(0, _drop, 0)   # guard hand
	_arm_ik("l", left_rest.lerp(fg, r) if two_hand else left_rest, chest_q)
