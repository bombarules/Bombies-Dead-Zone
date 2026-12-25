class_name Bombie
extends CharacterBody3D

# A mutating Bombie. Types:
#   shambler / runner / tank  - the horde
#   spitter   (special) keeps its distance and lobs acid that leaves burning puddles
#   screamer  (special) shrieks and sends every Bombie near it into a frenzy
#   boss      (the Brute) charges, slams the ground, ends a location
# Mutation is visible and happens mid-fight: the Bombie convulses, its arms lengthen,
# bone spikes split out of its back, its jaw drops open and its veins start to glow.
# Bombies hunt the nearest squad member who is still standing, and every step they
# take through flood water throws a ripple, so flanking routes show up in the dark.

signal died(b: Bombie)

const GRAVITY := 20.0

var btype: String = "shambler"
var max_hp: float = 60.0
var hp: float = 60.0
var speed: float = 1.6
var attack_damage: float = 8.0
var attack_range: float = 1.9
var attack_cooldown: float = 1.5
var mutated: bool = false
var slow_timer: float = 0.0
var frenzy_timer: float = 0.0
var burn_timer: float = 0.0
var level: Node = null
var sfx: Sfx = null

var _attack_timer: float = 0.0
var _walk_phase: float = 0.0
var _dead: bool = false
var _pos_last: Vector3 = Vector3.ZERO
var _stuck_timer: float = 0.0
var _sidestep_timer: float = 0.0
var _sidestep_sign: float = 1.0
var _target: Node3D = null
var _retarget: float = 0.0
var _ripple_t: float = 0.0
var _splash_t: float = 0.0
var _special_t: float = 3.0
var _windup: float = 0.0
var _charge_t: float = 0.0
var _charge_dir := Vector3.ZERO
var _charge_hit: bool = false
var _slam_t: float = 5.0
var _convulse: float = 0.0
var _base_skin := Color(0.17, 0.14, 0.12)
var rig: BombieRig
static var relocations := 0
var _flank := randf() * TAU          # which side this one tries to come at you from
var _path := PackedVector3Array()
var _path_i := 0
var _path_t := 0.0
var _prog_t := 8.0
var _prog_dist := 1e9
var _climb := -1.0           # >= 0 while hauling itself out of the water / over a railing
var _climb_time := 1.0
var _climb_pts: Array = []
var stagger: float = 0.0      # hit reaction: brief slow-down + lean back
var _knock := Vector3.ZERO

func setup(p_type: String, round_num: int, p_level: Node, p_sfx: Sfx = null) -> void:
	btype = p_type
	level = p_level
	sfx = p_sfx
	var hp_scale := 1.0 + 0.15 * float(round_num - 1)
	var speed_scale := 1.0 + 0.08 * float(round_num - 1)
	match p_type:
		"runner":
			max_hp = 40.0 * hp_scale
			speed = 3.9 * speed_scale
			attack_damage = 6.0
			scale = Vector3(0.92, 0.95, 0.92)
		"tank":
			max_hp = 260.0 * hp_scale
			speed = 1.15 * speed_scale
			attack_damage = 16.0
			attack_range = 2.2
			scale = Vector3(1.32, 1.32, 1.32)
		"spitter":
			max_hp = 70.0 * hp_scale
			speed = 2.0
			attack_damage = 5.0
			_base_skin = Color(0.2, 0.24, 0.12)
			scale = Vector3.ONE
		"screamer":
			max_hp = 85.0 * hp_scale
			speed = 1.7
			attack_damage = 6.0
			_base_skin = Color(0.42, 0.4, 0.37)
			scale = Vector3(1.05, 1.05, 1.05)
			_special_t = 4.0
		"boss":
			max_hp = 3000.0 * hp_scale
			speed = 1.35
			attack_damage = 28.0
			attack_range = 3.0
			attack_cooldown = 1.8
			_base_skin = Color(0.2, 0.08, 0.06)
			scale = Vector3(2.15, 2.15, 2.15)
			_special_t = 5.0
		_:
			max_hp = 60.0 * hp_scale
			speed = 1.6 * speed_scale
			attack_damage = 8.0
	hp = max_hp

func is_special() -> bool:
	return btype == "spitter" or btype == "screamer"

func _ready() -> void:
	add_to_group("bombie")
	if btype == "boss":
		add_to_group("boss")
	collision_layer = 2
	collision_mask = 1
	_build_body()

func _build_body() -> void:
	rig = BombieRig.new().setup(btype)
	add_child(rig)
	if btype == "spitter" and not Perf.low:
		var gl := OmniLight3D.new()
		gl.light_color = Color(0.4, 1.0, 0.2)
		gl.light_energy = 0.8
		gl.omni_range = 3.0
		gl.position = Vector3(0, 1.3, 0.3)
		add_child(gl)
	if btype == "screamer":
		rig.jaw = 0.45      # mouth always half split
	# Collision capsule.
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.75
	col.shape = shape
	col.position = Vector3(0, 0.875, 0.1)
	add_child(col)

func take_damage(amount: float, headshot: bool = false) -> void:
	if _dead:
		return
	hp -= amount
	rig.hit_flash()
	# Hit reaction: heavier hits make it stumble (bosses barely notice).
	var weight := 6.0 if btype == "boss" else (2.5 if btype == "tank" else 1.0)
	stagger = maxf(stagger, clampf(amount / (35.0 * weight), 0.05, 0.45) * (1.6 if headshot else 1.0))
	if hp <= 0.0:
		die()

# Shotgun blasts and explosions shove Bombies back (the Brute barely moves).
func knockback(push: Vector3) -> void:
	if _dead:
		return
	var weight := 8.0 if btype == "boss" else (2.5 if btype == "tank" else 1.0)
	push.y = 0.0
	_knock += push / weight
	stagger = maxf(stagger, minf(0.45, push.length() / (12.0 * weight)))

func ignite(seconds: float) -> void:
	burn_timer = maxf(burn_timer, seconds)

func frenzy(seconds: float) -> void:
	if btype == "boss":
		return
	frenzy_timer = maxf(frenzy_timer, seconds)

# --- Visible mid-fight mutation ------------------------------------------------
func mutate() -> void:
	if _dead or mutated or btype == "boss":
		return
	mutated = true
	speed *= 1.25
	max_hp += 30.0
	hp += 30.0
	_convulse = 0.9
	# On the model itself: arms stretch into hooks, spikes split out of the spine,
	# the jaw splits open, the veins light up and the skin goes raw.
	rig.set_mutated(true)
	Fx.burst(get_parent(), global_position + Vector3(0, 1.3, 0), Color(0.8, 0.08, 0.04), 30, 4.5, 0.06)

func die() -> void:
	if _dead:
		return
	_dead = true
	died.emit(self)
	rig.jaw = 1.0
	rig.attack = 0.0
	Fx.burst(get_parent(), global_position + Vector3(0, 1.0, 0) * scale.y, Color(0.35, 0.05, 0.03), 14, 3.0, 0.05)
	# Fall flat and sink after a moment.
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", -PI / 2.0, 0.35)
	tw.tween_property(self, "position:y", -0.4 * scale.y, 2.5).set_delay(1.2)
	tw.tween_callback(queue_free).set_delay(0.5)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)

# --- Targeting -----------------------------------------------------------------
func _pick_target() -> void:
	var best: Node3D = null
	var bd := 1e9
	# A wailing car alarm pulls every Bombie in earshot (the Brute ignores it).
	if btype != "boss":
		for l in get_tree().get_nodes_in_group("lure"):
			var dl := (l as Node3D).global_position.distance_to(global_position)
			if dl < 26.0 and dl < bd:
				bd = dl
				best = l as Node3D
		if best != null:
			_target = best
			return
	for m in get_tree().get_nodes_in_group("squad"):
		if not m.get("alive"):
			continue
		var d := (m as Node3D).global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = m as Node3D
	# Behind a barricade? Then the barricade is what's in the way.
	if best != null and level != null and level.has_method("bombie_target"):
		var bt: Node3D = level.bombie_target(global_position, best.global_position)
		if bt != null:
			best = bt
	_target = best

func _target_feet() -> Vector3:
	var p := _target.global_position
	if _target.has_method("feet_position"):
		p = _target.feet_position()
	return p

# Arrive by climbing: from -> (via) -> to, ignoring physics until it's on its feet.
func start_climb(c: Dictionary) -> void:
	_climb_pts = [c["from"]]
	if c.has("via"):
		_climb_pts.append(c["via"])
	_climb_pts.append(c["to"])
	_climb_time = c.get("time", 1.4)
	_climb = 0.0
	global_position = c["from"]      # still shootable on the way up

func _climb_tick(delta: float) -> void:
	_climb += delta / _climb_time
	var t := clampf(_climb, 0.0, 1.0)
	var p: Vector3
	if _climb_pts.size() == 3:
		var a: Vector3 = _climb_pts[0]
		var b: Vector3 = _climb_pts[1]
		var c: Vector3 = _climb_pts[2]
		p = a.lerp(b, t).lerp(b.lerp(c, t), t)
	else:
		var e := 1.0 - pow(1.0 - t, 2.0)
		p = (_climb_pts[0] as Vector3).lerp(_climb_pts[1], e)
	global_position = p
	rig.windup = 1.0 - t        # arms up, hauling
	rig.pose(0.3, delta)
	if t >= 1.0:
		_climb = -1.0
		rig.windup = 0.0
		velocity = Vector3.ZERO
		var wy: float = level.water_y() if level != null and level.has_method("water_y") else -100.0
		if absf(global_position.y - wy) < 1.0:
			Fx.ripple(get_parent(), Vector3(global_position.x, wy, global_position.z), 1.6, 1.2, 1.5)

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _climb >= 0.0:
		_climb_tick(delta)
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	_retarget -= delta
	if _retarget <= 0.0 or _target == null or not is_instance_valid(_target) or not _target.get("alive"):
		_retarget = 0.5
		_pick_target()
	if burn_timer > 0.0:
		burn_timer -= delta
		take_damage(22.0 * delta)
		if _dead:
			return
		if randf() < delta * 10.0:
			Fx.burst(get_parent(), global_position + Vector3(0, 1.2 * scale.y, 0), Color(1.0, 0.45, 0.1), 3, 2.0, 0.05, 0.4)
	if _convulse > 0.0:
		# Mutation spasm: rooted, shaking.
		_convulse -= delta
		rig.convulse = _convulse
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		rig.pose(0.0, delta)
		return
	if _target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate(delta)
		return
	var to_t: Vector3 = _target_feet() - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	var dir := to_t.normalized() if dist > 0.01 else Vector3.ZERO
	# Wedged somewhere it can't path out of (behind machinery, in a corner)? After a while
	# of no progress it gives up and comes back in from a spawn point near the squad.
	_prog_t -= delta
	if _prog_t <= 0.0:
		_prog_t = 8.0
		var keeps_distance := btype in ["spitter", "screamer"]
		if dist > attack_range * 1.5 and dist > _prog_dist - 1.5 and not keeps_distance and btype != "boss" and level != null:
			relocations += 1
			var p2: Vector3 = level.random_spawn_point(_target_feet(), 8.0)
			global_position = p2 + Vector3(0, 0.1, 0)
			velocity = Vector3.ZERO
			if level.has_method("spawn_climb"):
				var c: Dictionary = level.spawn_climb(p2)
				if not c.is_empty():
					start_climb(c)
			_prog_dist = 1e9
			return
		_prog_dist = dist
	# Path round obstacles on the level's nav mesh; straight at you once it's close and clear.
	if dist > attack_range * 1.4 and dist > 3.0:
		_path_t -= delta
		if _path_t <= 0.0 or _path_i >= _path.size():
			_path_t = randf_range(0.35, 0.6)
			# inside ~9 m they fan out round the target instead of queueing behind each other
			var goal := _target_feet()
			if dist < 9.0 and _target.is_in_group("squad"):
				goal += Vector3(sin(_flank), 0, cos(_flank)) * clampf(dist * 0.35, 1.0, 2.6)
			_path = Nav.next_point(get_world_3d(), global_position, goal)
			_path_i = 1
		while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 0.6:
			_path_i += 1
		if _path_i < _path.size():
			var to_w: Vector3 = _path[_path_i] - global_position
			to_w.y = 0.0
			if to_w.length() > 0.05:
				dir = to_w.normalized()
		elif level != null and level.has_method("nav_waypoint"):
			var wp: Vector3 = level.nav_waypoint(global_position, _target_feet())
			var to_w2 := wp - global_position
			to_w2.y = 0.0
			if to_w2.length() > 0.3:
				dir = to_w2.normalized()
	if dist > 0.05 and _charge_t <= 0.0:
		rotation.y = atan2(dir.x, dir.z)
	var eff_speed := speed
	if stagger > 0.0:
		eff_speed *= clampf(1.0 - stagger * 1.8, 0.1, 1.0)
		stagger = maxf(0.0, stagger - delta * 1.4)
	if slow_timer > 0.0:
		eff_speed *= 0.55
		slow_timer -= delta
	if frenzy_timer > 0.0:
		eff_speed *= 1.55
		frenzy_timer -= delta
	var in_water: bool = level != null and level.has_method("in_water") and level.in_water(global_position)
	# Water: runners keep full speed through it, everyone else wades.
	if in_water and btype != "runner":
		eff_speed *= 0.85
	_attack_timer -= delta
	var move_dir := dir
	# --- type behaviour
	# A special that is one of the last two left stops keeping its distance and rushes in.
	var last_stand := false
	if is_special():
		var living := 0
		for o in get_tree().get_nodes_in_group("bombie"):
			if not o._dead:
				living += 1
		last_stand = living <= 2
	match btype:
		"spitter":
			_special_t -= delta
			if last_stand:
				pass
			elif dist < 7.0:
				move_dir = -dir           # back off to throwing range
			elif dist < 11.0:
				move_dir = Vector3(-dir.z, 0, dir.x) * 0.5   # circle
			if _special_t <= 0.0 and dist < 16.0 and _has_los():
				_special_t = randf_range(3.2, 4.2)
				_spit()
		"screamer":
			_special_t -= delta
			if dist < 6.0 and not last_stand:
				move_dir = -dir
			if _special_t <= 0.0 and dist < 20.0:
				_special_t = randf_range(7.0, 9.0)
				_scream()
		"boss":
			if _boss_tick(delta, dist, dir):
				return
	if dist <= attack_range and _attack_timer <= 0.0 and _charge_t <= 0.0:
		_attack_timer = attack_cooldown
		if _target.has_method("take_damage") and not _target.is_in_group("lure"):
			_target.take_damage(attack_damage)
		rig.attack = 1.0
	# Separation from other bombies.
	var push := Vector3.ZERO
	for other in get_tree().get_nodes_in_group("bombie"):
		if other == self or not (other is Bombie) or other._dead:
			continue
		var d: Vector3 = global_position - other.global_position
		d.y = 0.0
		var l := d.length()
		if l > 0.01 and l < 1.3:
			push += d.normalized() * (1.3 - l)
	# Unstick: barely moving while trying to reach the target -> sidestep around the obstacle.
	var moved := global_position.distance_to(_pos_last)
	var expected := eff_speed * delta
	if dist > attack_range and expected > 0.001 and moved < expected * 0.4:
		_stuck_timer += delta
	else:
		_stuck_timer = 0.0
	if _stuck_timer > 1.5:
		_stuck_timer = 0.0
		_sidestep_timer = 1.2
		_sidestep_sign = -_sidestep_sign
	if dist <= attack_range * 0.8 and btype != "spitter" and btype != "screamer":
		move_dir = Vector3.ZERO
	velocity.x = (move_dir.x * eff_speed) + push.x * 2.0
	velocity.z = (move_dir.z * eff_speed) + push.z * 2.0
	if _sidestep_timer > 0.0:
		_sidestep_timer -= delta
		var perp := Vector3(-dir.z, 0.0, dir.x) * _sidestep_sign
		velocity.x += perp.x * eff_speed * 0.9
		velocity.z += perp.z * eff_speed * 0.9
	if _knock.length_squared() > 0.01:
		velocity.x += _knock.x
		velocity.z += _knock.z
		_knock = _knock.move_toward(Vector3.ZERO, delta * 22.0)
	move_and_slide()
	_pos_last = global_position
	_water_fx(delta, in_water)
	_animate(delta)

func _animate(delta: float) -> void:
	var planar := Vector2(velocity.x, velocity.z).length()
	rig.windup = clampf(_windup / 0.5, 0.0, 1.0) if _windup > 0.0 else 0.0
	rig.jaw = maxf(rig.jaw - delta * 1.5, 0.45 if btype == "screamer" else 0.0)
	if _windup > 0.0 and _charge_dir != Vector3.ZERO:
		rig.jaw = 1.0      # roaring before the charge
	rig.pose(planar / (1.6 * maxf(scale.y, 0.6)), delta)
	# stagger leans the whole body back for a moment
	rig.rotation.x = lerpf(rig.rotation.x, -stagger * 0.9, clampf(delta * 14.0, 0.0, 1.0))

func _water_fx(delta: float, in_water: bool) -> void:
	if not in_water:
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	if planar < 0.4:
		return
	_ripple_t -= delta
	if _ripple_t <= 0.0:
		_ripple_t = clampf(0.75 / planar, 0.12, 0.45)
		var foot := global_position + Vector3(sin(_walk_phase) * 0.2, 0, 0)
		var wy: float = level.water_y() if level.has_method("water_y") else 0.14
		Fx.ripple(get_parent(), Vector3(foot.x, wy, foot.z), 0.55 * scale.x + planar * 0.12, 1.0, 0.8 + planar * 0.12)
	# The wet slap of something fast coming through the water.
	if planar > 3.0 and sfx != null and _target != null:
		_splash_t -= delta
		if _splash_t <= 0.0:
			_splash_t = randf_range(0.3, 0.45)
			var d := global_position.distance_to(_target.global_position)
			if d < 22.0:
				sfx.play("splash", -8.0 - d * 0.6)

func _has_los() -> bool:
	if _target == null:
		return false
	var from := global_position + Vector3(0, 1.4 * scale.y, 0)
	var to := _target.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == _target

func _spit() -> void:
	var g := Fx.AcidGlob.new()
	get_parent().add_child(g)
	var from := global_position + Vector3(0, 1.45 * scale.y, 0) + global_transform.basis.z * 0.5
	g.global_position = from
	var tgt := _target_feet()
	var flat := Vector3(tgt.x - from.x, 0, tgt.z - from.z)
	var t := clampf(flat.length() / 11.0, 0.5, 1.4)
	var vy := ((tgt.y + 0.1 - from.y) + 0.5 * 14.0 * t * t) / t
	g.velocity = flat / t + Vector3(0, vy, 0)
	rig.jaw = 1.0
	rig.attack = 0.6
	if sfx != null:
		sfx.play("spit", -6.0)

func _scream() -> void:
	if sfx != null:
		sfx.play("scream", -2.0)
	Fx.flash(get_parent(), global_position + Vector3(0, 1.5 * scale.y, 0), Color(0.9, 0.85, 0.75), 9.0, 3.0, 0.7)
	var wy: float = level.water_y() if level != null and level.has_method("water_y") else 0.14
	Fx.ripple(get_parent(), Vector3(global_position.x, wy, global_position.z), 7.0, 1.2, 2.0)
	for b in get_tree().get_nodes_in_group("bombie"):
		if b != self and not b._dead and b.global_position.distance_to(global_position) < 13.0:
			b.frenzy(5.0)
	_convulse = 0.35
	rig.jaw = 1.0

# Boss behaviour: wind-up -> charge, and a ground slam up close. Returns true when it
# has fully handled movement this frame.
func _boss_tick(delta: float, dist: float, dir: Vector3) -> bool:
	_special_t -= delta
	_slam_t -= delta
	if _windup > 0.0:
		_windup -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if _windup <= 0.0:
			rig.attack = 1.0
			if _charge_dir != Vector3.ZERO:
				_charge_t = 1.25
				_charge_hit = false
			else:
				_slam()
		_animate(delta)
		return true
	if _charge_t > 0.0:
		_charge_t -= delta
		velocity.x = _charge_dir.x * 12.0
		velocity.z = _charge_dir.z * 12.0
		move_and_slide()
		if not _charge_hit:
			for m in get_tree().get_nodes_in_group("squad"):
				if m.get("alive") and (m as Node3D).global_position.distance_to(global_position + Vector3(0, 0.9, 0)) < 2.4:
					m.take_damage(32.0)
					if m.has_method("add_external_velocity"):
						m.add_external_velocity(_charge_dir * 14.0 + Vector3(0, 4, 0))
					_charge_hit = true
		if get_slide_collision_count() > 0 and _charge_t < 1.0:
			_charge_t = 0.0   # slammed into a wall or car
			Fx.flash(get_parent(), global_position + Vector3(0, 1.0, 0), Color(1.0, 0.6, 0.3), 3.0, 3.0, 0.3)
		var in_water: bool = level != null and level.has_method("in_water") and level.in_water(global_position)
		_water_fx(delta, in_water)
		_animate(delta)
		return true
	if _special_t <= 0.0 and dist > 6.0 and dist < 20.0:
		_special_t = randf_range(7.0, 10.0)
		_windup = 0.85
		_charge_dir = dir
		if sfx != null:
			sfx.play("roar", 0.0)
		return true
	if _slam_t <= 0.0 and dist < 4.5:
		_slam_t = randf_range(5.0, 7.0)
		_windup = 0.65
		_charge_dir = Vector3.ZERO
		return true
	return false

func _slam() -> void:
	if sfx != null:
		sfx.play("boom", -2.0)
	var p := global_position + global_transform.basis.z * 1.5
	Fx.flash(get_parent(), p + Vector3(0, 0.5, 0), Color(1.0, 0.55, 0.25), 5.0, 4.0, 0.4)
	var wy: float = level.water_y() if level != null and level.has_method("water_y") else 0.14
	Fx.ripple(get_parent(), Vector3(p.x, wy, p.z), 6.0, 1.0, 2.5)
	Fx.hurt_squad(get_tree(), p, 5.0, 24.0)
