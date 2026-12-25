class_name DeadZone
extends Node

# Game director.
#   Location 1, the flooded garage: three rounds, then the Brute; kill it and the
#   stairwell opens. Walk out.
#   Location 2, the collapsed factory: three halls in a line. Doors seal behind you;
#   clear a hall to open the next. The last hall ends with another Brute, then the EXIT.
# Waves scale with time in the fight (spawn rate, mutation time), not kills. Special
# infected (spitter, screamer) arrive on a timer from round 2. Two squad members: you
# control one, the other holds the line; swap at a checkpoint (between waves) or
# automatically when the one you control goes down. You lose when both are down.
# Downed members recover between locations.
#
# Answers to the GameSoul open questions, as built:
#   - Squad members recover between locations, not within one.
#   - Bombies mutate visibly, mid-fight.
#   - No friendly fire.
#   - Special infected are triggered by a timer.

const GARAGE_ROUNDS := 3
const FACTORY_ROOMS := 3
const INTERMISSION := 5.0
# The run, in order. Each ends with a Brute; the last one is the final stand.
const LOCATIONS := ["garage", "sewer", "factory", "power", "overpass", "barricade"]
const LOCATION_NAMES := {"garage": "FLOODED GARAGE", "sewer": "FLOODED SEWER", "factory": "COLLAPSED FACTORY",
	"power": "POWER STATION", "overpass": "COLLAPSED OVERPASS", "barricade": "THE BARRICADE"}

@onready var player: DeadZonePlayer = get_parent().get_node("Player")
@onready var hud: DeadZoneHUD = get_parent().get_node("HUD")
@onready var sfx: Sfx = get_parent().get_node("Sfx")
var level: Node3D
var mate: SquadMate          # the first AI teammate (kept for older code paths)
var mates: Array[SquadMate] = []
var music: Music

var touch: TouchControls = null
var location: String = "garage"
var loc_index: int = 0
var wave: int = 0                   # wave within the current location
var round_num: int = 0              # 1..3 garage, 4..6 factory halls (scaling keeps climbing)
var room: int = 0                   # factory hall 1..3
var spawn_queue: Array[String] = []
var spawn_timer: float = 0.0
var round_time: float = 0.0
var mutated_this_round: bool = false
var intermission_timer: float = 0.0
var special_timer: float = 0.0
var _special_flip: bool = false
var specials_this_wave: int = 0
var boss: Bombie = null
# "title" | "intermission" | "fighting" | "boss" | "exit" | "advance" | "transition" | "won" | "lost"
var state: String = "intermission"
var _state_time: float = 0.0
var _drip_timer: float = 2.0
var _groan_timer: float = 6.0

# Debug / self-test hooks (env-gated, inert in normal play):
# DZ_SELFTEST=1 auto-plays the whole run (aims, shoots, throws, places traps, swaps,
# walks to exits and through doors) and prints progress; screenshots go to /tmp.
var _selftest: bool = false
var _elapsed: float = 0.0
var _shot_marks: Array = [8.0, 30.0, 75.0, 150.0]
var _shots_done: Array = []
var _status_timer: float = 0.0
var _test_grenade_timer: float = 12.0
var _test_trap_timer: float = 18.0
var _test_swapped: Dictionary = {}
var _test_covered := false
var run_time: float = 0.0
var _title: TitleScreen = null
static var auto_continue := false     # set before a reload: skip the title, resume the checkpoint

func _ready() -> void:
	add_to_group("game")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_selftest = OS.has_environment("DZ_SELFTEST")
	if Perf.low:
		# phones: render the 3D at 75% and upscale (HUD stays sharp), no MSAA, 60 fps cap
		var vp := get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.75
		vp.msaa_3d = Viewport.MSAA_DISABLED
		Engine.max_fps = 60
	if _selftest and OS.has_environment("DZ_FAST"):
		Engine.time_scale = float(OS.get_environment("DZ_FAST"))
	level = get_parent().get_node("World")
	player.hud = hud
	player.sfx = sfx
	player.game = self
	music = Music.new()
	music.name = "Music"
	get_parent().add_child.call_deferred(music)
	# The rest of the squad: the veteran and the street survivor hold the line beside you.
	var offs := [Vector3.ZERO, Vector3(1.6, 0, 0.9)]
	for i in 2:
		var m := SquadMate.new()
		m.name = "Mate%d" % i
		m.sfx = sfx
		m.follow_target = player
		m.follow_slot = i
		m.position = level.get_mate_spawn() + offs[i]
		get_parent().add_child.call_deferred(m)
		m.import_state.call_deferred(player.fresh_state(["veteran", "survivor"][i]))
		mates.append(m)
	mate = mates[0]
	if TouchControls.is_touch_device():
		_setup_touch()
	call_deferred("_init_hud")
	_set_state("intermission")
	intermission_timer = 3.0
	# Intro cinematic + title over the key art; the world waits until deploy.
	_apply_env.call_deferred()
	(func() -> void: Nav.bake(level)).call_deferred()
	if auto_continue:
		auto_continue = false
		if Settings.has_checkpoint():
			_continue_from.call_deferred(Settings.checkpoint())
	elif OS.has_environment("DZ_START"):
		# debug: jump straight to a location (DZ_START=sewer|factory|power|overpass|barricade)
		var idx := LOCATIONS.find(OS.get_environment("DZ_START"))
		if idx > 0:
			_load_location.call_deferred(idx, false)
	elif not _selftest and not OS.has_environment("DZ_NOTITLE"):
		_set_state("title")
		get_tree().paused = true
		_title = TitleScreen.new()
		_title.deployed.connect(_on_deployed)
		get_parent().add_child.call_deferred(_title)

func _on_deployed() -> void:
	get_tree().paused = false
	if _title != null and _title.continue_run and Settings.has_checkpoint():
		_continue_from(Settings.checkpoint())
		return
	_set_state("intermission")
	intermission_timer = 3.0
	hud.show_message("BOMBIES: DEAD ZONE — hold the flooded garage", 4.0)

func _setup_touch() -> void:
	touch = TouchControls.new()
	touch.player = player
	touch.game = self
	get_parent().add_child.call_deferred(touch)
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	for n in get_parent().get_children():
		if n is DirectionalLight3D:
			(n as DirectionalLight3D).directional_shadow_max_distance = 30.0
			(n as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL

func restart() -> void:
	# after a loss with a checkpoint saved, pick straight back up from it
	auto_continue = state == "lost" and Settings.has_checkpoint()
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

func _init_hud() -> void:
	hud.set_hp(player.hp, player.max_hp)
	player._hud_ammo()
	hud.set_round(0, GARAGE_ROUNDS, 0)
	hud.show_message("BOMBIES: DEAD ZONE — hold the flooded garage", 4.0)

func _set_state(s: String) -> void:
	state = s
	_state_time = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_R and (state == "won" or state == "lost"):
			restart()

# --- frame -----------------------------------------------------------------------
func _process(delta: float) -> void:
	_elapsed += delta
	_state_time += delta
	if state in ["intermission", "fighting", "boss", "exit", "advance"] and not get_tree().paused:
		run_time += delta
	if _selftest:
		_selftest_tick(delta)
	if state == "title":
		return
	if state == "won" or state == "lost":
		if music != null:
			music.set_intensity(0.0)
		if _selftest:
			_capture("dz-shot-win.png" if state == "won" else "dz-shot-lose.png")
			print("[SELFTEST] %s at t=%.1f location=%s round=%d" % [state.to_upper(), _elapsed, location, round_num])
			print("[SELFTEST] wedged-bombie relocations: %d" % Bombie.relocations)
			get_tree().quit()
		return
	_ambience(delta)
	_update_hud()
	for m in mates:
		if is_instance_valid(m):
			m.following = state in ["intermission", "exit", "advance"]
	match state:
		"intermission":
			intermission_timer -= delta
			if intermission_timer <= 0.0:
				if level.mode() == "rooms":
					_start_room(room)
				else:
					_start_round(wave + 1)
			_interact_tick(delta)
		"fighting":
			_fight_tick(delta)
			_interact_tick(delta)
		"boss":
			_fight_tick(delta)
			if boss != null and is_instance_valid(boss):
				hud.set_boss_hp(boss.hp / boss.max_hp)
		"exit":
			var e: Vector3 = level.exit_point()
			var f := player.feet_position()
			if Vector2(f.x - e.x, f.z - e.z).length() < 2.6:
				_go_to_next_location()
		"advance":
			# Forward only: step into the next hall and the door behind you drops.
			var nxt := room + 1
			if player.feet_position().z < level.room_z0(nxt) - 2.0:
				_enter_room(nxt)

func _ambience(delta: float) -> void:
	_drip_timer -= delta
	if _drip_timer <= 0.0:
		_drip_timer = randf_range(1.5, 5.0)
		sfx.play("drip", -14.0)
	_groan_timer -= delta
	if _groan_timer <= 0.0:
		_groan_timer = randf_range(4.0, 10.0)
		if alive_count() > 0:
			sfx.play("groan", -10.0)
	# Music follows the clock of the fight.
	var i := 0.06
	if state == "fighting":
		i = clampf(0.2 + round_time / 75.0 + float(alive_count()) * 0.02, 0.2, 0.86)
	elif state == "boss":
		i = 1.0
	if music != null:
		music.set_intensity(i)

func _fight_tick(delta: float) -> void:
	round_time += delta
	spawn_timer -= delta
	if not spawn_queue.is_empty() and spawn_timer <= 0.0:
		spawn_timer = _spawn_interval()
		_spawn_next()
	# Special infected on a timer.
	# They only come while the wave is still arriving, and a wave has a cap, so the last
	# Bombie standing always ends the round.
	var si := _special_interval()
	if si > 0.0 and state == "fighting" and not spawn_queue.is_empty() and specials_this_wave < _special_cap():
		special_timer -= delta
		if special_timer <= 0.0:
			special_timer = si
			specials_this_wave += 1
			var kind := "spitter"
			if round_num >= 3:
				_special_flip = not _special_flip
				kind = "screamer" if _special_flip else "spitter"
			spawn_queue.push_front(kind)
			spawn_timer = minf(spawn_timer, 0.2)
	# Mid-fight mutation, driven by time (not kills): it comes sooner every round,
	# and once a round has mutated, new arrivals spawn mutated too.
	if not mutated_this_round and round_time >= _mutation_time():
		mutated_this_round = true
		var count := 0
		for b in get_tree().get_nodes_in_group("bombie"):
			if b is Bombie and not (b as Bombie)._dead and b.btype != "boss":
				(b as Bombie).mutate()
				count += 1
		if count > 0:
			hud.show_message("WARNING: THE BOMBIES ARE MUTATING", 3.5)
			sfx.play("sting", -4.0)
	var alive := alive_count()
	if state == "boss":
		if (boss == null or not is_instance_valid(boss) or boss._dead) and alive == 0 and spawn_queue.is_empty():
			_boss_down()
		return
	if spawn_queue.is_empty() and alive == 0:
		_round_cleared()

func _update_hud() -> void:
	var left := alive_count() + spawn_queue.size()
	var lname: String = LOCATION_NAMES[location]
	var md: String = level.mode()
	match state:
		"fighting", "intermission":
			match md:
				"rooms":
					hud.set_status("%s  ·  HALL %d / %d   —   BOMBIES LEFT: %d" % [lname, room, FACTORY_ROOMS, left])
				"generators":
					hud.set_status("%s  ·  TURBINES %d / 3   —   BOMBIES: %d" % [lname, level.gens_done(), left])
				"barricade":
					hud.set_status("%s  ·  WAVE %d / %d   —   BARRICADES %d%%   —   LEFT: %d" % [lname, maxi(wave, 1) if state == "fighting" else wave + 1, level.waves(), int(level.walls_hp() * 100.0), left])
				_:
					if location == "garage":
						hud.set_round(maxi(wave, 1) if state == "fighting" else wave + 1, level.waves(), left)
					else:
						hud.set_status("%s  ·  WAVE %d / %d   —   BOMBIES LEFT: %d" % [lname, maxi(wave, 1) if state == "fighting" else wave + 1, level.waves(), left])
		"boss":
			hud.set_status("THE BRUTE" if location != "barricade" else "THE LAST BRUTE")
		"exit":
			hud.set_status("EXIT OPEN")
		"advance":
			hud.set_status("%s  ·  HALL %d CLEARED" % [lname, room])
	var obj := ""
	match state:
		"intermission":
			obj = "Next wave in %ds — set your traps" % ceili(intermission_timer)
			if md == "barricade":
				var w = level.most_damaged()
				obj += ("   ·   Repair the barricades (hold %s)" % ("USE" if touch != null else "E")) if w != null else ""
		"fighting":
			match md:
				"rooms":
					obj = "Clear the hall to open the next door"
				"generators":
					var gi: int = level.gen_in_reach(player.feet_position())
					if gi >= 0:
						obj = "Restarting turbine — hold %s   %d%%" % ["USE" if touch != null else "E", int(level.gen_progress(gi) * 100.0)]
					else:
						var gp: Vector3 = level.next_gen_point(player.global_position)
						obj = ("Restart the turbines — next one %dm" % int(Vector2(gp.x - player.global_position.x, gp.z - player.global_position.z).length())) if level.gens_done() < 3 else "Power's back — finish them"
				"barricade":
					obj = "Hold the barricade"
				_:
					obj = "Hold the garage" if location == "garage" else ("Survive — they come out of the water" if location == "sewer" else "Survive — they're climbing up")
		"boss":
			obj = "Bring down the Brute"
		"exit":
			var e: Vector3 = level.exit_point()
			var d := Vector2(player.global_position.x - e.x, player.global_position.z - e.z).length()
			obj = "%s — %dm" % ["Get to the stairwell" if location == "garage" else "Get to the EXIT", int(d)]
		"advance":
			obj = "Door open — push into the next hall. No going back."
	hud.set_objective(obj)
	if mates.size() > 0 and mates[0].state.has("hp"):
		var rows: Array = []
		for m in mates:
			rows.append([m.display_name(), float(m.state.get("hp", 0.0)), m.alive])
		hud.set_squad_list(player.display_name(), rows, can_swap())

func alive_count() -> int:
	var n := 0
	for b in get_tree().get_nodes_in_group("bombie"):
		if b is Bombie and not (b as Bombie)._dead:
			n += 1
	return n

# Density scales with time elapsed in the fight, not kills: the longer you hold,
# the faster they come.
func _spawn_interval() -> float:
	var base := (1.3 - 0.2 * float(mini(round_num, 4))) / Settings.spawn_mult()
	return maxf(0.38, base - 0.012 * round_time)

func _mutation_time() -> float:
	if location == "garage":
		return [40.0, 30.0, 22.0][clampi(wave - 1, 0, 2)]
	if location == "factory":
		return [26.0, 22.0, 18.0][clampi(room - 1, 0, 2)]
	return maxf(16.0, 30.0 - 3.0 * float(wave) - 1.5 * float(loc_index))

func _special_cap() -> int:
	return 1 if round_num <= 2 else (2 if round_num <= 4 else 3)

func _special_interval() -> float:
	if location == "garage":
		return [-1.0, 10.0, 8.0][clampi(wave - 1, 0, 2)]
	return maxf(6.5, 9.5 - 0.5 * float(loc_index))

func _composition(n: int) -> Array[String]:
	var counts := {}
	match n:
		1: counts = {"shambler": 6}
		2: counts = {"shambler": 7, "runner": 3}
		3: counts = {"shambler": 8, "runner": 4, "tank": 2}
		4: counts = {"shambler": 8, "runner": 4}
		5: counts = {"shambler": 8, "runner": 5, "tank": 1}
		6: counts = {"shambler": 9, "runner": 5, "tank": 2}
		7: counts = {"shambler": 9, "runner": 6, "tank": 2}
		8: counts = {"shambler": 10, "runner": 6, "tank": 3}
		_: counts = {"shambler": 11, "runner": 7, "tank": 3}
	var comp: Array[String] = []
	for k in counts.keys():
		for i in maxi(1, roundi(counts[k] * Settings.count_mult())):
			comp.append(k)
	comp.shuffle()
	return comp

# --- garage ------------------------------------------------------------------------
# Difficulty climbs gently across the run: wave index within the location plus how far in.
func _start_round(n: int) -> void:
	wave = n
	round_num = mini(n + loc_index, 9)
	_begin_wave()
	match level.mode():
		"generators":
			hud.show_message("WAVE %d — keep the turbines turning" % n, 3.0)
		"barricade":
			hud.show_message("WAVE %d / %d — HOLD THE LINE" % [n, level.waves()], 3.0)
		_:
			hud.show_message(("ROUND %d — they know you're here" if location == "garage" else "WAVE %d — here they come") % n, 3.0)

func _begin_wave() -> void:
	round_time = 0.0
	mutated_this_round = false
	spawn_queue = _composition(round_num)
	spawn_timer = 0.5
	special_timer = 8.0
	specials_this_wave = 0
	_set_state("fighting")
	sfx.play("sting", -6.0)

func _spawn_next() -> void:
	var type: String = spawn_queue.pop_front()
	_spawn(type, level.random_spawn_point(player.global_position, 9.0))

func _spawn(type: String, pos: Vector3) -> Bombie:
	var b := Bombie.new()
	b.setup(type, round_num, level, sfx)
	b.max_hp *= Settings.hp_mult()
	b.hp = b.max_hp
	b.attack_damage *= Settings.dmg_mult()
	b.position = pos
	get_parent().add_child(b)
	if level.has_method("spawn_climb"):
		var c: Dictionary = level.spawn_climb(pos)
		if not c.is_empty():
			b.start_climb(c)
	if mutated_this_round and type != "boss":
		b.mutate()
	if b.is_special():
		hud.show_message("SPITTER — it spits acid from range" if type == "spitter" else "SCREAMER — it drives the horde into a frenzy", 2.5)
	return b

func _round_cleared() -> void:
	var md: String = level.mode()
	if md == "generators":
		if level.gens_done() >= 3:
			_spawn_boss()
			return
		_set_state("intermission")
		intermission_timer = 3.0
		hud.show_message("WAVE CLEARED — get those turbines going", 3.0)
		_restock(1)
		_checkpoint()
		return
	if md != "rooms":
		if wave >= level.waves():
			_spawn_boss()
			return
		_set_state("intermission")
		intermission_timer = INTERMISSION + (4.0 if md == "barricade" else 0.0)
		hud.show_message("%s %d CLEARED — checkpoint" % ["ROUND" if location == "garage" else "WAVE", wave], 4.0)
		_restock(1)
		_checkpoint()
		return
	# factory hall cleared
	if room >= FACTORY_ROOMS:
		_spawn_boss()
		return
	level.open_door(room)
	sfx.play("door", -4.0)
	_restock(1)
	_checkpoint()
	_set_state("advance")
	hud.show_message("HALL %d CLEARED — the door ahead is open" % room, 3.5)

func _restock(n: int) -> void:
	player.grenades = mini(player.grenades + n, 5)
	if player.member == "engineer":
		player.mines = mini(player.mines + n, 6)
		player.toxic_traps = mini(player.toxic_traps + n, 5)
	# checkpoint: patch everyone up a little
	if player.alive:
		player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.2)
		hud.set_hp(player.hp, player.max_hp)
	for m in mates:
		if m.alive:
			var mx: float = DeadZonePlayer.MEMBERS[m.member]["max_hp"]
			m.state["hp"] = minf(mx, float(m.state["hp"]) + mx * 0.2)
	player._hud_ammo()

func _spawn_boss() -> void:
	_set_state("boss")
	boss = _spawn("boss", level.boss_spawn_point(player.global_position))
	hud.show_boss(true)
	hud.show_message("THE BRUTE — it charges when it roars", 4.0)
	sfx.play("roar", 0.0)
	_capture("dz-shot-boss-%s.png" % location)

func _boss_down() -> void:
	hud.show_boss(false)
	boss = null
	if level.mode() == "barricade":
		_finish()
		return
	level.set_exit_open(true)
	sfx.play("sting")
	_set_state("exit")
	hud.show_message("THE BRUTE IS DOWN — the exit is open", 4.0)

# --- moving between locations -----------------------------------------------------
static func make_level(name: String) -> Node3D:
	match name:
		"sewer":
			return SewerLevel.new()
		"factory":
			return Factory.new()
		"power":
			return PowerStation.new()
		"overpass":
			return OverpassLevel.new()
		"barricade":
			return BarricadeLevel.new()
	return Garage.new()

func _go_to_next_location() -> void:
	if loc_index + 1 >= LOCATIONS.size():
		_finish()
		return
	await _load_location(loc_index + 1, true)

func _load_location(idx: int, recover: bool) -> void:
	_set_state("transition")
	player._firing = false
	await hud.fade(1.0, 0.8).finished
	_clear_combat_nodes()
	var old := level
	var f := make_level(LOCATIONS[idx])
	f.name = "World"
	old.name = "OldWorld"
	get_parent().add_child(f)
	get_parent().move_child(f, old.get_index())
	old.queue_free()
	level = f
	loc_index = idx
	boss = null
	hud.show_boss(false)
	location = LOCATIONS[idx]
	wave = 0
	room = 1
	if f.mode() == "rooms":
		f.current_room = 1
	_apply_env()
	await get_tree().physics_frame        # level collision registered before the nav bake
	Nav.bake(f)
	# Downed squad members recover between locations.
	if recover:
		_recover_between_locations()
	player.global_position = f.get_player_spawn()
	player.rotation.y = 0.0
	player.velocity = Vector3.ZERO
	if player.in_cover:
		player.toggle_cover()
	for i in mates.size():
		mates[i].global_position = f.get_mate_spawn() + Vector3(1.6 * i, 0, 0.9 * i)
	await get_tree().physics_frame
	hud.fade(0.0, 1.2)
	hud.show_message(f.intro_text(), 4.5)
	if f.intro_art() != "":
		hud.show_art(f.intro_art(), 0.55, 1.5)
	_set_state("intermission")
	intermission_timer = 5.0
	_checkpoint()
	_capture("dz-shot-%s.png" % location)

# --- saving -----------------------------------------------------------------------
func _checkpoint() -> void:
	var md: String = level.mode()
	var mstates: Array = []
	for m in mates:
		mstates.append(m.export_state())
	Settings.save_checkpoint({"loc_index": loc_index, "wave": wave if md in ["rounds", "barricade"] else 0,
		"run_time": run_time, "player": player.export_state(), "mates": mstates})

func _continue_from(cp: Dictionary) -> void:
	await _load_location(int(cp.get("loc_index", 0)), false)
	wave = int(cp.get("wave", 0))
	run_time = float(cp.get("run_time", 0.0))
	if cp.has("player"):
		player.import_state(cp["player"])
		player.alive = true
		player.hp = maxf(player.hp, player.max_hp * 0.5)
		player._hud_ammo()
		hud.set_hp(player.hp, player.max_hp)
	var ms: Array = cp.get("mates", [])
	for i in mini(ms.size(), mates.size()):
		mates[i].import_state(ms[i])
		if not mates[i].alive:
			mates[i].revive(DeadZonePlayer.MEMBERS[mates[i].member]["max_hp"] * 0.5)
		mates[i].global_position = level.get_mate_spawn() + Vector3(1.6 * i, 0, 0.9 * i)
	hud.show_message("CHECKPOINT — %s%s" % [LOCATION_NAMES[location], ("  ·  wave %d" % (wave + 1)) if wave > 0 else ""], 3.5)

func _apply_env() -> void:
	var e: Dictionary = level.env_settings()
	var we: WorldEnvironment = get_parent().get_node_or_null("WorldEnvironment")
	if we != null and we.environment != null:
		var env := we.environment
		env.background_color = e["bg"]
		env.ambient_light_color = e["ambient"]
		env.ambient_light_energy = e["ambient_energy"]
		env.fog_light_color = e["fog"]
		env.fog_density = e["fog_density"]
	var sun: DirectionalLight3D = get_parent().get_node_or_null("DirectionalLight3D")
	if sun != null:
		sun.light_color = e["sun"]
		sun.light_energy = e["sun_energy"]

# Hold USE: restart turbines (power station), repair barricades (final stand).
func _interact_tick(delta: float) -> void:
	if not player.alive or not player.interacting:
		return
	match level.mode():
		"generators":
			var gi: int = level.gen_in_reach(player.feet_position())
			if gi >= 0 and level.work_gen(gi, delta):
				sfx.play("sting", -4.0)
				var n: int = level.gens_done()
				hud.show_message("TURBINE %d ONLINE" % n if n < 3 else "ALL TURBINES ONLINE — POWER RESTORED", 3.5)
				_apply_env()
				if n >= 3:
					spawn_queue.clear()
		"barricade":
			var w = level.damaged_wall(player.feet_position())
			if w != null:
				w.repair(70.0 * delta)
				if randf() < delta * 5.0:
					sfx.play("reload", -12.0)

func _recover_between_locations() -> void:
	if not player.alive:
		player.alive = true
	player.hp = player.max_hp
	for m in mates:
		if not m.alive:
			m.revive(DeadZonePlayer.MEMBERS[m.member]["max_hp"] * 0.5)
			hud.show_message("%s is back on their feet" % m.display_name(), 3.0)
		m.state["hp"] = DeadZonePlayer.MEMBERS[m.member]["max_hp"]     # fully patched up between locations
		m.refill()
	player.refill_all()
	hud.set_hp(player.hp, player.max_hp)
	_restock(2)

func _clear_combat_nodes() -> void:
	for c in get_parent().get_children():
		if c is Bombie or c is Trap or c is Grenade or c is ToxicCloud or c is Fx.AcidGlob or c is Fx.AcidPuddle:
			c.queue_free()

func _start_room(r: int) -> void:
	room = r
	wave = r
	round_num = mini(r + loc_index, 9)
	level.current_room = r
	_begin_wave()
	hud.show_message("HALL %d — they're coming through the windows" % r, 3.0)

func _enter_room(r: int) -> void:
	level.seal_door(r - 1)
	sfx.play("door", 0.0)
	room = r
	level.current_room = r
	# Whoever was lagging behind gets through before the door drops.
	for i in mates.size():
		if mates[i].global_position.z > level.room_z1(r - 1) - 0.5:
			mates[i].global_position = player.feet_position() + Vector3(-1.8 + 3.6 * i, 0.1, 1.4)
	hud.show_message("The door seals behind you", 2.5)
	_set_state("intermission")
	intermission_timer = 3.0

func _finish() -> void:
	_set_state("won")
	var new_best := Settings.record_win(run_time)
	hud.show_win(run_time, Settings.best_time(), new_best)
	if touch != null:
		touch.on_end_screen()
	sfx.play("sting")

# --- squad ------------------------------------------------------------------------
func can_swap() -> bool:
	return state in ["intermission", "exit", "advance"] and _next_alive_mate() != null and player.alive

# Swapping cycles through the squad in a fixed order: engineer -> veteran -> survivor.
const SQUAD_ORDER := ["engineer", "veteran", "survivor"]

func _next_alive_mate() -> SquadMate:
	var start := SQUAD_ORDER.find(player.member)
	for k in range(1, SQUAD_ORDER.size()):
		var want: String = SQUAD_ORDER[(start + k) % SQUAD_ORDER.size()]
		for m in mates:
			if m.member == want and m.alive:
				return m
	return null

func living_mates() -> int:
	var n := 0
	for m in mates:
		if m.alive:
			n += 1
	return n

func request_swap() -> void:
	if can_swap():
		_swap(_next_alive_mate())
		hud.show_message("You're the %s now" % player.display_name().to_lower(), 2.0)
	elif player.alive and living_mates() == 0:
		hud.show_message("The rest of the squad is down")
	else:
		hud.show_message("Swap at a checkpoint — between waves")

func _swap(with: SquadMate) -> void:
	if with == null:
		return
	var ps := player.export_state()
	var ms := with.export_state()
	var p_feet := player.feet_position()
	var p_yaw := player.rotation.y
	var m_pos := with.global_position
	var m_yaw := with.rotation.y
	player.import_state(ms)
	player.global_position = m_pos + Vector3(0, 0.95, 0)
	player.rotation.y = m_yaw + PI
	player.velocity = Vector3.ZERO
	with.import_state(ps)
	with.global_position = p_feet + Vector3(0, 0.05, 0)
	with.rotation.y = p_yaw
	sfx.play("swap", -4.0)

func on_player_down() -> void:
	if state == "lost" or state == "won":
		return
	var nxt := _next_alive_mate()
	if nxt != null:
		var who := player.display_name()
		_swap(nxt)
		hud.show_message("%s IS DOWN — you're the %s now" % [who, player.display_name()], 3.5)
		sfx.play("hurt", 0.0)
		return
	_lose()

func on_mate_down(who: SquadMate = null) -> void:
	hud.show_message("%s IS DOWN" % (who.display_name() if who != null else "A SQUADMATE"), 3.0)
	if not player.alive and living_mates() == 0:
		_lose()

func _lose() -> void:
	if state == "lost":
		return
	_set_state("lost")
	hud.show_boss(false)
	hud.show_lose(LOCATION_NAMES[location], Settings.has_checkpoint())
	if touch != null:
		touch.on_end_screen()
	sfx.play("sting", -2.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

# --- self-test autopilot ----------------------------------------------------------
func _capture(fname: String) -> void:
	if not _selftest:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	img.save_png("/tmp/" + fname)
	print("[SELFTEST] saved /tmp/" + fname)

func _selftest_tick(delta: float) -> void:
	for t in _shot_marks:
		if _elapsed >= t and not _shots_done.has(t):
			_shots_done.append(t)
			_capture("dz-shot-%d.png" % int(t))
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 5.0
		print("[SELFTEST] t=%.0f %s round=%d room=%d state=%s alive=%d queue=%d %s hp=%.0f ammo=%d | mate %s %s" % [
			_elapsed, location, round_num, room, state, alive_count(), spawn_queue.size(), player.member,
			player.hp, player.ammo_in_mag, _mates_str(), ""])
		if OS.has_environment("DZ_DEBUGPOS"):
			var ps := []
			for b in get_tree().get_nodes_in_group("bombie"):
				if not b._dead:
					ps.append("%s(%.1f,%.1f,%.1f)" % [b.btype, b.global_position.x, b.global_position.y, b.global_position.z])
			print("   player(%.1f,%.1f,%.1f) bombies: %s" % [player.global_position.x, player.global_position.y, player.global_position.z, " ".join(ps)])
	if _elapsed > 4000.0:
		print("[SELFTEST] TIMEOUT state=%s location=%s round=%d room=%d" % [state, location, round_num, room])
		get_tree().quit()
		return
	# Exercise squad swapping at checkpoints: cycle through all three members, and the
	# secondary weapons on alternate waves.
	if state == "intermission" and _state_time > 0.5:
		var want: String = SQUAD_ORDER[(round_num + room) % 3]
		var wpn_want := 1 if (player.member != "survivor" and (round_num / 2) % 2 == 1) else 0
		if player.weapon != wpn_want:
			player.switch_weapon()
		var key := "%s-%d-%d" % [location, round_num, room]
		if player.member != want and can_swap() and not _test_swapped.has(key):
			_test_swapped[key] = true
			request_swap()
			print("[SELFTEST] swapped -> %s" % player.member)
	# Take cover when hurt mid-fight (exercises the cover system).
	if state in ["fighting", "boss"] and player.hp < player.max_hp * 0.5 and not player.in_cover and not _test_covered:
		_test_covered = true
		player.toggle_cover()
		print("[SELFTEST] cover -> %s" % player.in_cover)
	if state == "exit" or state == "advance":
		player._firing = false
		if player.in_cover:
			player.toggle_cover()
		var goal: Vector3 = level.exit_point() if state == "exit" else level.room_center(room + 1) + Vector3(0, 0, 4)
		var dir := goal - player.global_position
		dir.y = 0.0
		player.rotation.y = atan2(-dir.x, -dir.z)
		player.head.rotation.x = 0.0
		_set_test_move("move_forward", true)
		if _state_time > 14.0:
			# wedged on something: hop to the goal (navigation isn't what this test is about)
			player.global_position = goal + Vector3(0, 1.0, 1.0 if state == "exit" else -1.0)
			_state_time = 0.0
		return
	player.use_held = false
	if player.alive and level.mode() == "barricade" and state == "intermission":
		var w = level.most_damaged()
		if w != null:
			var goal: Vector3 = w.global_position * 0.82
			if level.damaged_wall(player.feet_position()) == w:
				_set_test_move("", false)
				player.use_held = true
			else:
				_test_walk_to(goal)
			return
	if player.alive and level.mode() == "generators" and state == "fighting" and level.gens_done() < 3:
		var close := false
		for b in get_tree().get_nodes_in_group("bombie"):
			if not b._dead and (b as Node3D).global_position.distance_to(player.global_position) < 6.0:
				close = true
		if not close:
			player._firing = false
			if level.gen_in_reach(player.feet_position()) >= 0:
				_set_test_move("", false)
				player.use_held = true
			else:
				_test_walk_to(level.next_gen_point(player.global_position))
			return
	if (state != "fighting" and state != "boss") or not player.alive:
		player._firing = false
		_set_test_move("", false)
		return
	# Pick the nearest living Bombie with a clear line of sight; fall back to
	# the nearest overall and strafe until a lane opens up.
	var target: Bombie = null
	var best := 1e9
	var nearest_any: Bombie = null
	var best_any := 1e9
	for b in get_tree().get_nodes_in_group("bombie"):
		if b is Bombie and not (b as Bombie)._dead:
			var d := (b as Bombie).global_position.distance_to(player.global_position)
			if d < best_any:
				best_any = d
				nearest_any = b as Bombie
			if d < best and _has_los(b as Bombie):
				best = d
				target = b as Bombie
	if target != null:
		var dir: Vector3 = target.global_position - player.global_position
		dir.y = 0.0
		player.rotation.y = atan2(-dir.x, -dir.z)
		var to_chest: Vector3 = (target.global_position + Vector3(0, 1.2 * target.scale.y, 0)) - player.camera.global_position
		var horiz := Vector2(to_chest.x, to_chest.z).length()
		player.head.rotation.x = clampf(atan2(to_chest.y, horiz), -1.4, 1.4)
		var wk: String = player.wpn()["kind"]
		if (wk == "stream" and best > 8.0) or (wk == "melee" and best > 2.6) or (target.btype == "boss" and wk != "gun"):
			player.switch_weapon()
		player._firing = true
		_set_test_move("move_back", best < (8.0 if target.btype == "boss" else 6.0))
	else:
		player._firing = false
		if nearest_any != null:
			var dir2: Vector3 = nearest_any.global_position - player.global_position
			dir2.y = 0.0
			player.rotation.y = atan2(-dir2.x, -dir2.z)
		var phase := int(_elapsed) % 6
		if phase < 3:
			_set_test_move("move_forward", true)
		elif phase < 5:
			_set_test_move("move_left", true)
		else:
			_set_test_move("move_right", true)
	if player.ammo_in_mag == 0:
		player.reload()
	_test_grenade_timer -= delta
	if _test_grenade_timer <= 0.0:
		_test_grenade_timer = 14.0
		player._throw_grenade()
	_test_trap_timer -= delta
	if _test_trap_timer <= 0.0:
		_test_trap_timer = 16.0
		# acid first, then a mine into it a moment later: exercises the ignition combo
		player.trap_selected = "toxic"
		player._place_trap()
		var t := get_tree().create_timer(0.7)
		t.timeout.connect(func() -> void:
			player._trap_timer = 0.0
			player.trap_selected = "mine"
			player._place_trap())

var _held_test_move: String = ""
var _walk_stuck := 0.0
var _walk_last := Vector3.ZERO

func _test_walk_to(goal: Vector3) -> void:
	var dir := goal - player.global_position
	dir.y = 0.0
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.head.rotation.x = 0.0
	_set_test_move("move_forward", true)
	# wedged on something: hop (navigation isn't what this test is about)
	if player.global_position.distance_to(_walk_last) < 0.02:
		_walk_stuck += get_process_delta_time()
		if _walk_stuck > 3.0:
			player.global_position = goal + Vector3(0, 1.0, 0)
			_walk_stuck = 0.0
	else:
		_walk_stuck = 0.0
	_walk_last = player.global_position

func _set_test_move(action: String, pressed: bool) -> void:
	if action == _held_test_move and pressed:
		return
	if _held_test_move != "":
		var up := InputEventAction.new()
		up.action = _held_test_move
		up.pressed = false
		Input.parse_input_event(up)
		_held_test_move = ""
	if pressed and action != "":
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = true
		Input.parse_input_event(ev)
		_held_test_move = action

func _has_los(b: Bombie) -> bool:
	var from: Vector3 = player.camera.global_position
	var to: Vector3 = b.global_position + Vector3(0, 1.2 * b.scale.y, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 3, [player.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	return hit["collider"] == b

func _mates_str() -> String:
	var parts: Array = []
	for m in mates:
		parts.append("%s %s" % [m.member, ("%.0f" % float(m.state.get("hp", 0))) if m.alive else "DOWN"])
	return ", ".join(parts)
