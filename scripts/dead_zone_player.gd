class_name DeadZonePlayer
extends PlayerController

# The squad member you are controlling. Two classes share this body:
#   engineer - the rogue hazmat engineer: sprayer rifle, toxic grenades, proximity mines, acid traps
#   veteran  - the scarred military veteran: pump shotgun, frag grenades, more armour, no traps
# DeadZone.swap() trades state with the SquadMate. V cycles first/third person/front views;
# right mouse aims down sights.

# Each member carries two weapons (X / mouse wheel / WPN to switch). kind: "gun" (hitscan,
# pellets > 1 = shotgun), "stream" (short-range acid cone: slows and melts), "melee" (machete).
const MEMBERS := {
	"engineer": {"name": "HAZMAT ENGINEER", "max_hp": 100.0, "speed": 1.0, "grenade": "toxic", "grenades": 3, "mines": 4, "traps": 3,
		"scene": "res://assets/hero/hero.glb", "glow": Color(0.55, 1.0, 0.45),
		"ai_range": 22.0, "ai_interval": 0.32, "ai_damage": 17.0, "ai_sound": "shot",
		"weapons": [
			{"name": "SPRAYER RIFLE", "kind": "gun", "style": "rifle", "mag": 30, "fire": 0.13, "dmg": 34.0, "reload": 1.4,
				"pellets": 1, "spread": 0.0, "kick": 0.35, "sound": "shot", "fps": "res://assets/hero/hero_fps.glb"},
			{"name": "ACID SPRAYER", "kind": "stream", "style": "rifle", "mag": 80, "fire": 0.07, "dmg": 11.0, "reload": 2.2,
				"range": 8.5, "cone": 0.22, "kick": 0.08, "sound": "spray", "fps": "res://assets/hero/hero_fps2.glb",
				"foregrip": Vector3(0.0, -0.085, -0.24), "muzzle": Vector3(0.0, 0.0, -0.62)},
		]},
	"veteran": {"name": "VETERAN", "max_hp": 140.0, "speed": 0.95, "grenade": "frag", "grenades": 3, "mines": 0, "traps": 0,
		"scene": "res://assets/hero/veteran.glb", "glow": Color(1.0, 0.55, 0.2),
		"ai_range": 15.0, "ai_interval": 0.9, "ai_damage": 60.0, "ai_sound": "shotgun",
		"weapons": [
			{"name": "PUMP SHOTGUN", "kind": "gun", "style": "rifle", "mag": 8, "fire": 0.72, "dmg": 16.0, "reload": 2.0,
				"pellets": 9, "spread": 0.06, "kick": 1.0, "sound": "shotgun", "fps": "res://assets/hero/veteran_fps.glb",
				"foregrip": Vector3(-0.002, -0.085, -0.29)},
			{"name": "BATTLE RIFLE", "kind": "gun", "style": "rifle", "mag": 20, "fire": 0.17, "dmg": 46.0, "reload": 1.8,
				"pellets": 1, "spread": 0.0, "kick": 0.55, "sound": "rifle", "fps": "res://assets/hero/veteran_fps2.glb",
				"foregrip": Vector3(-0.002, -0.06, -0.3)},
		]},
	"survivor": {"name": "STREET SURVIVOR", "max_hp": 90.0, "speed": 1.15, "grenade": "frag", "grenades": 2, "mines": 0, "traps": 0,
		"scene": "res://assets/hero/survivor.glb", "glow": Color(1.0, 0.85, 0.5),
		"ai_range": 18.0, "ai_interval": 0.45, "ai_damage": 24.0, "ai_sound": "pistol",
		"weapons": [
			{"name": "SIDEARM", "kind": "gun", "style": "pistol", "mag": 15, "fire": 0.2, "dmg": 42.0, "reload": 1.1,
				"pellets": 1, "spread": 0.0, "kick": 0.5, "sound": "pistol", "fps": "res://assets/hero/survivor_fps.glb",
				"foregrip": Vector3(-0.03, -0.1, -0.02), "muzzle": Vector3(0.0, 0.03, -0.2)},
			{"name": "MACHETE", "kind": "melee", "style": "melee", "mag": 0, "fire": 0.5, "dmg": 85.0, "reload": 0.0,
				"range": 2.4, "cone": 0.75, "kick": 0.0, "sound": "slash", "fps": "res://assets/hero/survivor_fps2.glb",
				"foregrip": Vector3.ZERO, "muzzle": Vector3(0.0, 0.0, -0.45)},
		]},
}

var member: String = "engineer"

var max_hp: float = 100.0
var hp: float = 100.0
var alive: bool = true

var mag_size: int = 30
var ammo_in_mag: int = 30
var reload_time: float = 1.4
var fire_interval: float = 0.13
var weapon_damage: float = 34.0

var grenades: int = 3
var mines: int = 4
var toxic_traps: int = 3
var trap_selected: String = "mine"

var weapon: int = 0          # 0 primary, 1 secondary
var ammo := [0, 0]           # rounds in each weapon's magazine
var _swing_t: float = -1.0
var _kick: float = 0.0
var _cam_kick: float = 0.0

# Cover (C / COVER): snap against the nearest wall, pillar or car; crouched you take far
# less damage, and aiming or firing pops you up over it.
var in_cover: bool = false
var interacting: bool = false     # holding USE (E / touch USE): turbines, barricade repairs
var use_held: bool = false        # set by the touch USE button / autopilot
var crouch: float = 0.0
var _cover_normal := Vector3.ZERO
var _head_base_y: float = 0.0

var view_mode: String = "fps" # "fps" | "tps"
var aiming: bool = false

var _fire_timer: float = 0.0
var _reload_timer: float = 0.0
var _grenade_timer: float = 0.0
var _trap_timer: float = 0.0
var _splash_timer: float = 0.0
var _walk_phase: float = 0.0
var _base_walk_speed: float = 5.0
var _base_sprint_speed: float = 8.0

var _hero: Node3D
var _hero_rig: HeroRig
var _raise: float = 0.0
var _since_shot: float = 99.0
var _gun_view: Node3D
var _muzzle: Node3D
var _muzzle_flash: OmniLight3D
var _tps_cam_offset := Vector3(0.85, 0.6, 3.4)
var _flashlight: SpotLight3D
var _firing: bool = false

var hud: DeadZoneHUD = null
var sfx: Sfx = null
var game: DeadZone = null

func _ready() -> void:
	super._ready()
	add_to_group("player")
	add_to_group("squad")
	_base_walk_speed = walk_speed
	_base_sprint_speed = sprint_speed
	_head_base_y = head.position.y
	ammo = (fresh_state(member)["ammo"] as Array).duplicate()
	_load_weapon()
	_build_hero()
	_build_gun_view()
	_flashlight = SpotLight3D.new()
	_flashlight.light_color = Color(1.0, 0.9, 0.7)
	_flashlight.light_energy = 2.5
	_flashlight.spot_range = 18.0
	_flashlight.spot_angle = 32.0
	head.add_child(_flashlight)
	_flashlight.position = Vector3(0, 0.1, 0)
	_muzzle_flash = OmniLight3D.new()
	_muzzle_flash.light_color = Color(1.0, 0.75, 0.3)
	_muzzle_flash.light_energy = 0.0
	_muzzle_flash.omni_range = 5.0
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0.15, -0.16, -1.38)
	camera.add_child(_muzzle)
	_muzzle.add_child(_muzzle_flash)
	_set_view("fps")

func _build_hero() -> void:
	# One-piece skinned hazmat hero (assets/hero/hero.glb): a single mesh with a single
	# material/atlas, posed by HeroRig. The player's origin is the capsule centre, so the
	# model's feet sit 0.9 m below it, on the floor.
	if _hero_rig != null:
		_hero_rig.queue_free()
	_hero_rig = HeroRig.new()
	_hero_rig.scene_path = MEMBERS[member]["scene"]
	_hero_rig.weapons = rig_weapons(member)
	_hero_rig.weapon = weapon
	_hero_rig.name = "HeroBody"
	_hero_rig.position = Vector3(0, -0.9, 0)
	add_child(_hero_rig)
	_hero = _hero_rig
	# Light on the suit so the detail reads in the dark garage: a soft warm fill on the
	# chest and the visor / goggle glow on the face (third-person views only).
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.82, 0.6)
	fill.light_energy = 0.55
	fill.omni_range = 2.3
	fill.position = Vector3(0.0, 1.35, -0.75)
	_hero_rig.add_child(fill)
	var glow := OmniLight3D.new()
	glow.light_color = MEMBERS[member]["glow"]
	glow.light_energy = 0.7
	glow.omni_range = 0.9
	glow.position = Vector3(0.0, 1.7, -0.32)
	_hero_rig.add_child(glow)
	if _gun_view != null:
		_hero.visible = (view_mode != "fps")

func _mk(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_gun_view() -> void:
	# First-person viewmodel: the hero's multi-barrel rifle + gloved hands, same atlas material.
	if _gun_view == null:
		_gun_view = Node3D.new()
		_gun_view.position = Vector3(0.15, -0.2, -0.7)
		camera.add_child(_gun_view)
	for c in _gun_view.get_children():
		c.queue_free()
	var packed: PackedScene = load(Perf.model(wpn()["fps"]))
	var inst: Node = packed.instantiate()
	_gun_view.add_child(inst)
	var mat: Material = _hero_rig.hero_material()
	_apply_material(inst, mat)

func _apply_material(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_apply_material(c, mat)

func _set_view(mode: String) -> void:
	view_mode = mode
	_hero.visible = (mode != "fps")
	_gun_view.visible = (mode == "fps")
	if mode == "fps":
		camera.position = Vector3.ZERO
		camera.rotation = Vector3.ZERO
	if hud != null:
		match mode:
			"tps":
				hud.show_message("Third-person view")
			"front":
				hud.show_message("Hero view (front)")
			_:
				hud.show_message("First-person view")

# --- Squad: class data, swapping ---------------------------------------------
func feet_position() -> Vector3:
	return global_position - Vector3(0, 0.9, 0)

func display_name() -> String:
	return MEMBERS[member]["name"]

static func rig_weapons(m: String) -> Array:
	var out: Array = []
	for w in MEMBERS[m]["weapons"]:
		out.append({"style": w["style"], "foregrip": w.get("foregrip", HeroRig.FOREGRIP), "muzzle": w.get("muzzle", HeroRig.MUZZLE)})
	return out

func wpn() -> Dictionary:
	return MEMBERS[member]["weapons"][weapon]

func fresh_state(m: String) -> Dictionary:
	var d: Dictionary = MEMBERS[m]
	return {"member": m, "hp": d["max_hp"], "alive": true, "weapon": 0,
		"ammo": [d["weapons"][0]["mag"], d["weapons"][1]["mag"]], "grenades": d["grenades"],
		"mines": d["mines"], "traps": d["traps"]}

func export_state() -> Dictionary:
	var a2 := ammo.duplicate()
	a2[weapon] = ammo_in_mag
	return {"member": member, "hp": hp, "alive": alive, "weapon": weapon, "ammo": a2, "grenades": grenades,
		"mines": mines, "traps": toxic_traps}

func import_state(st: Dictionary) -> void:
	var changed: bool = st["member"] != member
	member = st["member"]
	var d: Dictionary = MEMBERS[member]
	max_hp = d["max_hp"]
	hp = st["hp"]
	alive = st["alive"]
	ammo = (st["ammo"] as Array).duplicate()
	grenades = st["grenades"]
	mines = st["mines"]
	toxic_traps = st["traps"]
	_base_walk_speed = 5.0 * float(d["speed"])
	_base_sprint_speed = 8.0 * float(d["speed"])
	var w_changed: bool = int(st.get("weapon", 0)) != weapon
	weapon = int(st.get("weapon", 0))
	_load_weapon()
	_reload_timer = 0.0
	_firing = false
	if changed:
		_build_hero()
		_build_gun_view()
		_set_view(view_mode)
	elif w_changed:
		_build_gun_view()
		_hero_rig.weapon = weapon
	if hud != null:
		hud.set_hp(hp, max_hp)
		_hud_ammo()

func _load_weapon() -> void:
	var w := wpn()
	mag_size = w["mag"]
	fire_interval = w["fire"]
	weapon_damage = w["dmg"]
	reload_time = w["reload"]
	ammo_in_mag = ammo[weapon]

func refill_all() -> void:
	for i in 2:
		ammo[i] = MEMBERS[member]["weapons"][i]["mag"]
	ammo_in_mag = ammo[weapon]
	_hud_ammo()

func _hud_ammo() -> void:
	if hud == null:
		return
	hud.set_ammo(ammo_in_mag, mag_size, grenades, mines, toxic_traps)
	hud.set_weapon(wpn()["name"], wpn()["kind"] == "melee")

func toggle_cover() -> void:
	if not alive:
		return
	if in_cover:
		_leave_cover()
		return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, -0.35, 0)     # waist height
	var best := {}
	var best_d := 2.0
	for i in 16:
		var a := TAU * i / 16.0
		var to := from + Vector3(sin(a), 0, cos(a)) * 2.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) > 0.5:
			continue
		var d := from.distance_to(hit["position"])
		if d < best_d:
			best_d = d
			best = hit
	if best.is_empty():
		if hud != null:
			hud.show_message("No cover in reach")
		return
	in_cover = true
	_cover_normal = Vector3((best["normal"] as Vector3).x, 0, (best["normal"] as Vector3).z).normalized()
	var p: Vector3 = best["position"] + _cover_normal * 0.48
	var tw := create_tween()
	tw.tween_property(self, "global_position", Vector3(p.x, global_position.y, p.z), 0.16).set_ease(Tween.EASE_OUT)
	rotation.y = atan2(_cover_normal.x, _cover_normal.z)     # face the cover, shoot over it
	if sfx != null:
		sfx.play("splash" if game != null and game.level != null and game.level.in_water(feet_position()) else "reload", -10.0)
	if hud != null:
		hud.show_message("IN COVER — aim to pop up", 1.4)

func _leave_cover() -> void:
	in_cover = false

func _update_cover(delta: float) -> void:
	if in_cover:
		# still against something? (crouch-walking along it is fine, stepping away breaks cover)
		var from := global_position + Vector3(0, -0.35, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from - _cover_normal * 1.0, 1, [get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty() or Input.is_action_pressed("sprint") or not is_on_floor():
			_leave_cover()
	var popped := aiming or _firing or _since_shot < 0.35
	var target := (0.25 if popped else 1.0) if in_cover else 0.0
	crouch = move_toward(crouch, target, delta * 6.0)
	head.position.y = _head_base_y - 0.55 * crouch
	_hero_rig.crouch = crouch
	_hero_rig.position.y = -0.9

func switch_weapon() -> void:
	if not alive:
		return
	ammo[weapon] = ammo_in_mag
	weapon = 1 - weapon
	_load_weapon()
	_reload_timer = 0.0
	_fire_timer = 0.25
	_swing_t = -1.0
	_hero_rig.weapon = weapon
	_build_gun_view()
	_gun_view.position.y = -0.5          # raise animation
	if sfx != null:
		sfx.play("swap", -10.0)
	_hud_ammo()
	if hud != null:
		hud.show_message(wpn()["name"], 1.2)

# --- Public actions (used by keyboard handlers and the touch controls) ---
func set_firing(on: bool) -> void:
	_firing = on and alive

func reload() -> void:
	if alive:
		_start_reload()

func throw_grenade() -> void:
	if alive:
		_throw_grenade()

func place_trap(kind: String) -> void:
	if alive:
		trap_selected = kind
		_place_trap()

func toggle_view() -> void:
	_set_view(_next_view())

func _next_view() -> String:
	# fps -> over-the-shoulder -> hero front view -> fps
	match view_mode:
		"fps":
			return "tps"
		"tps":
			return "front"
	return "fps"

func toggle_flashlight() -> void:
	_flashlight.visible = not _flashlight.visible

func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if not alive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_firing = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			aiming = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			switch_weapon()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		match k.keycode:
			KEY_R:
				_start_reload()
			KEY_G:
				_throw_grenade()
			KEY_1:
				trap_selected = "mine"
				_place_trap()
			KEY_2:
				trap_selected = "toxic"
				_place_trap()
			KEY_Q:
				_place_trap()
			KEY_V:
				_set_view(_next_view())
			KEY_F:
				_flashlight.visible = not _flashlight.visible
			KEY_TAB:
				if game != null:
					game.request_swap()
			KEY_X:
				switch_weapon()
			KEY_C:
				toggle_cover()

func _physics_process(delta: float) -> void:
	if not alive:
		return
	# Water wading: shallow water slows the player; Bombie runners don't care.
	# (Measured at the feet: the body's origin is the capsule centre, 0.9 m up.)
	var in_water: bool = game != null and game.level != null and game.level.in_water(feet_position())
	var wading: float = game.level.wade_factor(feet_position()) if (game != null and game.level != null and game.level.has_method("wade_factor")) else (0.8 if in_water else 1.0)
	interacting = use_held or Input.is_physical_key_pressed(KEY_E)
	if crouch > 0.5:
		wading *= 0.5
	walk_speed = _base_walk_speed * wading
	sprint_speed = _base_sprint_speed * wading
	super._physics_process(delta)
	_fire_timer -= delta
	_reload_timer -= delta
	_grenade_timer -= delta
	_trap_timer -= delta
	_update_cover(delta)
	_assist_pull(delta)
	if _jet != null and _jet.visible:
		_jet_t -= delta
		if _jet_t <= 0.0:
			_jet.visible = false
	var kind: String = wpn()["kind"]
	if _reload_timer <= 0.0 and _firing and (ammo_in_mag > 0 or kind == "melee"):
		match kind:
			"melee":
				_melee()
			"stream":
				_spray(delta)
			_:
				_shoot()
	if _swing_t >= 0.0:
		_swing_t += delta / 0.32
		if _swing_t > 1.0:
			_swing_t = -1.0
	_hero_rig.swing = _swing_t
	# recoil recovers; the camera kick climbs and settles
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	_hero_rig.kick = _kick
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 1.8)
		camera.h_offset = randf_range(-1, 1) * 0.08 * _shake
		camera.v_offset = randf_range(-1, 1) * 0.08 * _shake
	if _cam_kick > 0.0:
		var back := minf(_cam_kick, delta * 3.5)
		_cam_kick -= back
		head.rotation.x -= back
	if _reload_timer > 0.0 and ammo_in_mag == 0:
		pass
	# Walk cycle + weapon pose for the third-person hero + water splash sounds.
	var planar := Vector2(velocity.x, velocity.z).length()
	_walk_phase += planar * delta * 1.9
	_since_shot += delta
	var raise_target := 1.0 if (aiming or _firing or _since_shot < 1.6) else 0.0
	_raise = move_toward(_raise, raise_target, delta * 5.0)
	if _hero.visible:
		_hero_rig.set_pose(_walk_phase, clampf(planar / 4.5, 0.0, 1.0), _raise, head.rotation.x, delta)
	if in_water and planar > 1.0:
		_splash_timer -= delta
		if _splash_timer <= 0.0:
			_splash_timer = 0.55 * 4.5 / maxf(planar, 2.5)
			if sfx != null:
				sfx.play("splash", -12.0)
			var f := feet_position()
			Fx.ripple(get_parent(), Vector3(f.x, game.level.water_y(), f.z), 0.75, 1.1, 1.0)
	# ADS: narrow the FOV and steady the viewmodel.
	var target_fov := (50.0 if wpn()["style"] != "pistol" else 58.0) if (aiming and wpn()["kind"] != "melee") else 70.0
	if absf(camera.fov - target_fov) > 0.2:
		camera.fov = lerpf(camera.fov, target_fov, delta * 10.0)
	if view_mode == "fps":
		var ads: bool = aiming and wpn()["kind"] != "melee"
		var bob := sin(_walk_phase * 2.0) * 0.008 * clampf(planar / 5.0, 0.0, 1.0) * (0.3 if ads else 1.0)
		var target_x := (0.15 - 0.15) if ads else 0.15
		if wpn()["style"] == "pistol" and ads:
			target_x = 0.0
		var pistol: bool = wpn()["style"] == "pistol"
		_gun_view.position.x = lerpf(_gun_view.position.x, target_x - (0.02 if pistol else 0.0), delta * 12.0)
		_gun_view.position.y = lerpf(_gun_view.position.y, (-0.13 if ads else -0.2) + (0.06 if pistol else 0.0) + bob, delta * 12.0)
		_gun_view.position.z = lerpf(_gun_view.position.z, (-0.48 if pistol else -0.7) + 0.06 * _kick, delta * 20.0)
		if wpn()["kind"] == "melee":
			# blade held up and out to the right; the swing chops down and across
			var t := maxf(_swing_t, 0.0)
			var e := t * t * (3.0 - 2.0 * t) if _swing_t >= 0.0 else 0.0
			_gun_view.position = _gun_view.position.lerp(Vector3(0.32 - 0.5 * e, -0.28 - 0.12 * e + bob, -0.62), clampf(delta * 18.0, 0.0, 1.0))
			_gun_view.rotation = Vector3(0.55 - 1.9 * e, 0.35 + 0.5 * e, 0.55 - 1.2 * e)
		else:
			_gun_view.rotation = Vector3(0.12 * _kick, 0.0, 0.0)
	# Third-person camera: over-the-shoulder boom behind the player.
	if view_mode == "tps":
		_update_tps_camera(delta)
	elif view_mode == "front":
		_update_front_camera(delta)

func _feet_y() -> float:
	return global_position.y - 0.9

func _update_tps_camera(delta: float) -> void:
	# Camera sits behind + right of the hero, looking along the head pitch.
	var yaw := rotation.y
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var dist := 2.0 if aiming else _tps_cam_offset.z
	var off := 0.4 if aiming else _tps_cam_offset.x
	var base := Vector3(global_position.x, _feet_y() + 1.55 - 0.45 * crouch, global_position.z)
	var desired: Vector3 = base + back * dist + right * off + Vector3(0, 0.3, 0)
	desired.y = maxf(desired.y, 0.6)
	desired = _clip_camera(base, desired)
	camera.global_position = camera.global_position.lerp(desired, 1.0 - pow(0.0005, delta))
	var look_target: Vector3 = base - back * 9.0 + Vector3(0, 0.1, 0)
	var pitch := head.rotation.x
	look_target.y += sin(pitch) * 9.0
	camera.look_at(look_target, Vector3.UP)

func _update_front_camera(delta: float) -> void:
	# Hero showcase: camera in front of the hero, looking back at them.
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var feet := Vector3(global_position.x, _feet_y(), global_position.z)
	var focus0: Vector3 = feet + Vector3(0, 1.0, 0)
	var desired: Vector3 = feet + Vector3(0, 1.45, 0)
	var best_d := -1.0
	# Try in front of the hero first, then the sides and back, so a wall never hides the model.
	for off: float in [0.0, 0.5, -0.5, 1.5, -1.5, 3.14]:
		var dir := fwd.rotated(Vector3.UP, off)
		var cand: Vector3 = feet + dir * 3.0 + Vector3(0, 1.45, 0)
		var clipped := _clip_camera(focus0, cand)
		var d := clipped.distance_to(focus0)
		if d > best_d + 0.01:
			best_d = d
			desired = clipped
		if d >= 2.9:
			break
	var focus: Vector3 = feet + Vector3(0, 1.0, 0)
	camera.global_position = camera.global_position.lerp(desired, 1.0 - pow(0.0005, delta))
	camera.look_at(focus, Vector3.UP)

func _clip_camera(from: Vector3, to: Vector3) -> Vector3:
	# Pull the camera in front of any wall/pillar between the hero and the camera.
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	var pos: Vector3 = hit["position"]
	return pos + (from - pos).normalized() * 0.2

func _aim_from() -> Vector3:
	return head.global_position if view_mode == "front" else camera.global_position

func _aim_dir() -> Vector3:
	return -head.global_transform.basis.z if view_mode == "front" else -camera.global_transform.basis.z

func take_damage(amount: float) -> void:
	if not alive:
		return
	Fx.buzz(clampi(int(amount * 2.5), 30, 120))
	if in_cover and crouch > 0.6:
		amount *= 0.35
	hp = maxf(0.0, hp - amount)
	if sfx != null:
		sfx.play("hurt", -4.0)
	if hud != null:
		hud.set_hp(hp, max_hp)
		hud.damage_flash()
	if TouchControls.is_touch_device():
		Input.vibrate_handheld(40)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_firing = false
		if game != null:
			game.on_player_down()

func _start_reload() -> void:
	if _reload_timer > 0.0 or ammo_in_mag == mag_size:
		return
	_reload_timer = reload_time
	if wpn()["kind"] == "melee":
		return
	ammo_in_mag = mag_size
	if sfx != null:
		sfx.play("reload")
	_hud_ammo()

func _shoot() -> void:
	if _fire_timer > 0.0 or _reload_timer > 0.0:
		return
	_fire_timer = fire_interval
	ammo_in_mag -= 1
	var w := wpn()
	_recoil(float(w["kick"]))
	if sfx != null:
		sfx.play(w["sound"], -6.0)
	_muzzle_flash.light_energy = 4.0 if w["pellets"] == 1 else 7.0
	var clear := get_tree().create_timer(0.05)
	clear.timeout.connect(func() -> void: _muzzle_flash.light_energy = 0.0)
	_hud_ammo()
	# Hitscan ray(s) from the camera through the crosshair; the shotgun fires a spread of pellets.
	_since_shot = 0.0
	var from := _aim_from()
	var base_dir := _aim_dir()
	var pellets: int = w["pellets"]
	var spread: float = w["spread"] * (0.6 if aiming else 1.0)
	# hip fire wanders a little while moving; ADS is dead on
	var hip := 0.0 if aiming else clampf(Vector2(velocity.x, velocity.z).length() / 8.0, 0.0, 1.0) * 0.025
	if pellets == 1 and hip > 0.0:
		base_dir = (base_dir + Vector3(randf_range(-hip, hip), randf_range(-hip, hip), randf_range(-hip, hip))).normalized()
	var aim_basis := Basis.looking_at(base_dir, Vector3.UP)
	var space := get_world_3d().direct_space_state
	var ends: Array[Vector3] = []
	var hit_any := false
	var headshot_any := false
	for i in pellets:
		var dir := base_dir
		if pellets > 1:
			var a := randf() * TAU
			var r := sqrt(randf()) * spread
			dir = (aim_basis * Vector3(cos(a) * r, sin(a) * r, -1.0)).normalized()
		var to := from + dir * 80.0
		var query := PhysicsRayQueryParameters3D.create(from, to, 3, [get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		var end: Vector3 = to
		if not hit.is_empty():
			end = hit["position"]
			var collider: Object = hit["collider"]
			if collider is Bombie:
				var b := collider as Bombie
				var headshot: bool = (hit["position"] as Vector3).y > b.global_position.y + 1.32 * b.scale.y
				var dmg := weapon_damage * (2.0 if headshot else 1.0)
				if pellets > 1:
					dmg *= clampf(1.35 - from.distance_to(end) / 16.0, 0.25, 1.2)   # shotgun falloff
				b.take_damage(dmg, headshot)
				if pellets > 1:
					b.knockback(dir * 2.2)
				hit_any = true
				headshot_any = headshot_any or headshot
			elif collider != null and collider.has_method("take_damage") and collider.is_in_group("destructible"):
				collider.take_damage(weapon_damage * (0.5 if pellets > 1 else 1.0))
		ends.append(end)
	if hit_any and sfx != null:
		sfx.play("hit", -8.0)
	if hit_any and hud != null:
		hud.hitmarker(headshot_any)
	if headshot_any and hud != null and pellets == 1:
		hud.show_message("HEADSHOT")
	if pellets > 1 and sfx != null:
		sfx.play("shotgun_pump", -10.0)
	var muzzle_pos: Vector3 = _muzzle.global_position if view_mode == "fps" else _hero_rig.muzzle_global()
	for e in ends:
		_spawn_tracer(muzzle_pos, e)
	if ammo_in_mag <= 0:
		_start_reload()

var _shake := 0.0
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

# Touch aim assist: how close is the nearest live Bombie to the crosshair (radians), and where.
func _assist_target() -> Array:
	var cam := camera
	var fwd := -cam.global_transform.basis.z
	var best_a := 1e9
	var best_p := Vector3.ZERO
	for b in get_tree().get_nodes_in_group("bombie"):
		if b._dead:
			continue
		var p: Vector3 = b.global_position + Vector3(0, 1.15 * b.scale.y, 0)
		var to := p - cam.global_position
		var d := to.length()
		if d > 30.0 or d < 0.5:
			continue
		var a := fwd.angle_to(to / d)
		if a < best_a:
			best_a = a
			best_p = p
	return [best_a, best_p]

# Scales a touch-look drag: slows over a Bombie ("sticky" aim), nudges toward it while firing.
func assisted_look(rel: Vector2, delta_hint: float = 0.016) -> Vector2:
	if not Settings.aim_assist:
		return rel
	var t := _assist_target()
	var a: float = t[0]
	if a < 0.07:
		rel *= 0.55
	elif a < 0.14:
		rel *= 0.8
	return rel

func _assist_pull(delta: float) -> void:
	if not (Settings.aim_assist and Perf.low and _firing):
		return
	var t := _assist_target()
	var a: float = t[0]
	if a > 0.12 or a < 0.004:
		return
	var p: Vector3 = t[1]
	var to := (p - camera.global_position).normalized()
	var local := camera.global_transform.basis.inverse() * to
	var yaw := atan2(-local.x, -local.z)
	var pitch := atan2(local.y, Vector2(local.x, local.z).length())
	var k := clampf(delta * 3.0, 0.0, 0.2)
	rotate_y(yaw * k)
	head.rotate_x(pitch * k)
	head.rotation.x = clamp(head.rotation.x, pitch_min, pitch_max)

func _recoil(k: float) -> void:
	if k >= 0.9:
		Fx.buzz(25)
	_kick = minf(1.0, _kick + k)
	var climb := k * (0.012 if aiming else 0.02)
	head.rotation.x += climb
	_cam_kick += climb * 0.7
	rotation.y += randf_range(-1.0, 1.0) * climb * 0.4

func _melee() -> void:
	if _fire_timer > 0.0:
		return
	var w := wpn()
	_fire_timer = w["fire"]
	_swing_t = 0.0
	_since_shot = 0.0
	if sfx != null:
		sfx.play("slash", -4.0)
	var from := _aim_from()
	var fwd := _aim_dir()
	var hit_any := false
	for b in get_tree().get_nodes_in_group("bombie"):
		if b._dead:
			continue
		var to: Vector3 = b.global_position + Vector3(0, 1.0 * b.scale.y, 0) - from
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > float(w["range"]) + 0.3 * b.scale.x:
			continue
		if flat.normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) < 1.0 - float(w["cone"]):
			continue
		b.take_damage(float(w["dmg"]), false)
		b.knockback(flat.normalized() * 6.0)
		Fx.burst(get_parent(), b.global_position + Vector3(0, 1.2 * b.scale.y, 0), Color(0.35, 0.04, 0.03), Perf.particles(10), 3.0, 0.05)
		hit_any = true
	if hit_any:
		if sfx != null:
			sfx.play("hit", -4.0)
		if hud != null:
			hud.hitmarker(false)
		_cam_kick += 0.01
		head.rotation.x += 0.01

var _spray_fx_t := 0.0
func _spray(delta: float) -> void:
	if _fire_timer > 0.0:
		return
	var w := wpn()
	_fire_timer = w["fire"]
	ammo_in_mag -= 1
	_since_shot = 0.0
	_kick = minf(0.3, _kick + float(w["kick"]))
	var from := _aim_from()
	var fwd := _aim_dir()
	var space := get_world_3d().direct_space_state
	var hit_any := false
	for b in get_tree().get_nodes_in_group("bombie"):
		if b._dead:
			continue
		var tgt: Vector3 = b.global_position + Vector3(0, 1.0 * b.scale.y, 0)
		var to: Vector3 = tgt - from
		if to.length() > float(w["range"]) or to.normalized().dot(fwd) < 1.0 - float(w["cone"]):
			continue
		var q := PhysicsRayQueryParameters3D.create(from, tgt, 1, [get_rid()])
		if not space.intersect_ray(q).is_empty():
			continue
		b.take_damage(float(w["dmg"]), false)
		b.slow_timer = maxf(b.slow_timer, 1.2)
		hit_any = true
	if hit_any and hud != null:
		hud.hitmarker(false)
	_spray_fx_t -= w["fire"]
	if _spray_fx_t <= 0.0:
		_spray_fx_t = 0.14
		if sfx != null:
			sfx.play("spray", -12.0)
	# the stream: a glowing jet plus droplets arcing out of the nozzle
	var muzzle_pos: Vector3 = _muzzle.global_position if view_mode == "fps" else _hero_rig.muzzle_global()
	_show_jet(muzzle_pos, fwd)
	for i in (3 if Perf.low else 6):
		var g := Fx.AcidDrop.new()
		get_parent().add_child(g)
		g.global_position = muzzle_pos
		var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.06
		g.velocity = (fwd + jitter).normalized() * randf_range(13.0, 17.0) + velocity * 0.5
	_hud_ammo()
	if ammo_in_mag <= 0:
		_start_reload()

var _jet: MeshInstance3D
var _jet_t := 0.0
func _show_jet(from: Vector3, dir: Vector3) -> void:
	if _jet == null:
		_jet = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.55        # +Y end is the far end of the jet
		cm.bottom_radius = 0.03
		cm.height = 1.0
		cm.radial_segments = 10
		cm.cap_top = false
		cm.cap_bottom = false
		_jet.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0.35, 1.0, 0.2, 0.22)
		_jet.material_override = m
		_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(_jet)
	var length := float(wpn().get("range", 8.0)) * 0.9
	_jet.visible = true
	_jet_t = 0.12
	var basis := Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, -PI * 0.5)
	_jet.global_transform = Transform3D(basis * Basis.from_scale(Vector3(1.0 + randf() * 0.15, length, 1.0 + randf() * 0.15)), from + dir * length * 0.5)

func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var dist := from.distance_to(to)
	if dist < 0.5:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.02, dist)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.3)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.07)
	tw.tween_callback(mi.queue_free)

func _throw_grenade() -> void:
	if _grenade_timer > 0.0 or grenades <= 0:
		return
	_grenade_timer = 1.0
	grenades -= 1
	var g := Grenade.new()
	g.kind = MEMBERS[member]["grenade"]
	get_parent().add_child(g)
	var dir := _aim_dir()
	g.global_position = _aim_from() + dir * 0.6 + Vector3(0, -0.1, 0)
	g.setup(dir * 13.0 + Vector3(0, 4.5, 0), sfx, g.kind)
	_hud_ammo()

func _place_trap() -> void:
	if _trap_timer > 0.0:
		return
	if member != "engineer":
		if hud != null:
			hud.show_message("Only the engineer carries traps — swap to them")
		return
	if trap_selected == "mine" and mines <= 0:
		if hud != null:
			hud.show_message("No mines left")
		return
	if trap_selected == "toxic" and toxic_traps <= 0:
		if hud != null:
			hud.show_message("No acid traps left")
		return
	_trap_timer = 0.6
	var dir := -transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var pos: Vector3 = global_position + dir * 2.0
	pos.y = feet_position().y + 0.15
	var trap := Trap.new()
	get_parent().add_child(trap)
	trap.global_position = pos
	trap.setup(trap_selected, sfx)
	if trap_selected == "mine":
		mines -= 1
	else:
		toxic_traps -= 1
	if sfx != null:
		sfx.play("beep", -6.0)
	_hud_ammo()
	if hud != null:
		hud.show_message("Mine placed" if trap_selected == "mine" else "Acid trap placed")
