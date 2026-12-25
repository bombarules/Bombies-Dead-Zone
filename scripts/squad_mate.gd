class_name SquadMate
extends CharacterBody3D

# The squad member you are NOT controlling. Holds position during a fight and shoots
# the nearest Bombie it can see; follows you between fights; can be downed.
# Swapping (DeadZone.swap) trades state with the player body, so whoever you leave
# behind keeps their own health, ammo and kit.

const GRAVITY := 20.0

var member: String = "veteran"
var state := {}            # same shape as DeadZonePlayer.export_state()
var alive: bool = true
var follow_target: Node3D = null
var follow_slot: int = 0     # 0 = left of the leader, 1 = right
var following: bool = false
var sfx: Sfx = null

var _rig: HeroRig
var _fire_t := 0.0
var _walk_phase := 0.0
var _raise := 0.0
var _since_shot := 9.0
var _aim_target: Node3D = null
var _retarget := 0.0
var _light: OmniLight3D

func _ready() -> void:
	add_to_group("squad")
	collision_layer = 8      # its own layer: the player's shots pass through it
	collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)
	_build_rig()

func _build_rig() -> void:
	if _rig != null:
		_rig.queue_free()
	_rig = HeroRig.new()
	_rig.scene_path = DeadZonePlayer.MEMBERS[member]["scene"]
	_rig.weapons = DeadZonePlayer.rig_weapons(member)
	_rig.weapon = 0          # AI teammates fight with their primary
	_rig.name = "Body"
	add_child(_rig)
	if _light == null:
		_light = OmniLight3D.new()
		_light.light_energy = 0.7
		_light.omni_range = 2.4
		_light.position = Vector3(0, 1.4, -0.6)
		_light.shadow_enabled = false
		add_child(_light)
	_light.light_color = DeadZonePlayer.MEMBERS[member]["glow"]
	if not alive:
		_lie_down(true)

func import_state(s: Dictionary) -> void:
	var changed: bool = s["member"] != member or _rig == null
	state = s.duplicate()
	member = s["member"]
	alive = s["alive"]
	if changed:
		_build_rig()
	_rig.rotation = Vector3.ZERO
	_rig.position = Vector3.ZERO
	if not alive:
		_lie_down(true)

func export_state() -> Dictionary:
	var s := state.duplicate()
	s["alive"] = alive
	return s

func refill() -> void:
	var w: Array = DeadZonePlayer.MEMBERS[member]["weapons"]
	state["ammo"] = [w[0]["mag"], w[1]["mag"]]

func feet_position() -> Vector3:
	return global_position

func display_name() -> String:
	return DeadZonePlayer.MEMBERS[member]["name"]

func take_damage(amount: float) -> void:
	if not alive:
		return
	state["hp"] = maxf(0.0, float(state["hp"]) - amount * 0.75)     # teammates are a little tougher than you
	if state["hp"] <= 0.0:
		alive = false
		state["alive"] = false
		_lie_down(false)
		var g := get_tree().get_first_node_in_group("game")
		if g != null:
			g.on_mate_down(self)

func revive(hp: float) -> void:
	alive = true
	state["alive"] = true
	state["hp"] = hp
	_rig.rotation = Vector3.ZERO
	_rig.position = Vector3.ZERO

func _lie_down(instant: bool) -> void:
	if _rig == null:
		return
	if instant:
		_rig.rotation.x = PI / 2.0
		_rig.position.y = 0.25
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_rig, "rotation:x", PI / 2.0, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_rig, "position:y", 0.25, 0.6)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	if not alive:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	var hv := Vector3.ZERO
	# Follow between fights; hold the line during one.
	if following and follow_target != null and is_instance_valid(follow_target):
		# each teammate keeps its own slot behind the leader's shoulder
		var lb := follow_target.global_transform.basis
		var side := (-1.0 if follow_slot == 0 else 1.0) * 1.9
		var goal: Vector3 = follow_target.global_position + lb.x * side + lb.z * 0.3
		var to: Vector3 = goal - global_position
		to.y = 0.0
		if to.length() > 1.4:
			hv = to.normalized() * minf(5.8, to.length() * 1.8)
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	# Shooting.
	_retarget -= delta
	if _retarget <= 0.0:
		_retarget = 0.3
		_aim_target = _find_target()
	_fire_t -= delta
	_since_shot += delta
	var face_dir := Vector3.ZERO
	if _aim_target != null and is_instance_valid(_aim_target) and not _aim_target._dead:
		face_dir = _aim_target.global_position - global_position
		if _fire_t <= 0.0:
			_shoot(_aim_target)
	elif hv.length() > 0.2:
		face_dir = hv
	if face_dir.length() > 0.05:
		face_dir.y = 0.0
		rotation.y = lerp_angle(rotation.y, atan2(-face_dir.x, -face_dir.z), clampf(delta * 10.0, 0.0, 1.0))
	var planar := hv.length()
	_walk_phase += planar * delta * 1.9
	_raise = move_toward(_raise, 1.0 if _since_shot < 1.4 else 0.0, delta * 5.0)
	_rig.kick = move_toward(_rig.kick, 0.0, delta * 6.0)
	_rig.set_pose(_walk_phase, clampf(planar / 4.5, 0.0, 1.0), _raise, 0.0, delta)
	# Ripples where they wade.
	var g := get_tree().get_first_node_in_group("game")
	if planar > 1.0 and g != null and g.level != null and g.level.in_water(global_position):
		if int(_walk_phase * 1.5) != int((_walk_phase - planar * delta * 1.9) * 1.5):
			Fx.ripple(get_parent(), Vector3(global_position.x, g.level.water_y(), global_position.z), 0.7, 1.0, 0.9)

func _find_target() -> Node3D:
	var reach: float = DeadZonePlayer.MEMBERS[member]["ai_range"]
	var best: Node3D = null
	var bd := reach
	for b in get_tree().get_nodes_in_group("bombie"):
		if b._dead:
			continue
		var d: float = b.global_position.distance_to(global_position)
		if d < bd and _los(b):
			bd = d
			best = b
	return best

func _los(b: Node3D) -> bool:
	var from := global_position + Vector3(0, 1.45, 0)
	var to := b.global_position + Vector3(0, 1.1 * b.scale.y, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 3, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == b

func _shoot(b: Node3D) -> void:
	var m: Dictionary = DeadZonePlayer.MEMBERS[member]
	_fire_t = m["ai_interval"]
	_since_shot = 0.0
	var d: float = b.global_position.distance_to(global_position)
	var dmg: float = m["ai_damage"] * (1.0 if member != "veteran" else clampf(1.4 - d / 14.0, 0.35, 1.2))
	b.take_damage(dmg)
	if member == "veteran":
		b.knockback((b.global_position - global_position).normalized() * 1.5)
	_rig.kick = 0.6
	if sfx != null:
		sfx.play(m["ai_sound"], -14.0)
	var muzzle := _rig.muzzle_global()
	var end: Vector3 = b.global_position + Vector3(0, 1.1 * b.scale.y, 0)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var dist := muzzle.distance_to(end)
	if dist < 0.3:
		return
	box.size = Vector3(0.02, 0.02, dist)
	mi.mesh = box
	mi.material_override = Fx.glow_mat(Color(1.0, 0.8, 0.3), 4.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = (muzzle + end) * 0.5
	mi.look_at(end, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.07)
	tw.tween_callback(mi.queue_free)
