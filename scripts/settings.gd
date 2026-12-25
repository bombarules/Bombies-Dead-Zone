class_name Settings
extends RefCounted

# Progress that survives closing the app (user://save.cfg):
#   difficulty      easy | normal | hard
#   checkpoint      where the run is: location, wave, every squad member's health/ammo/kit,
#                   and the run clock. Written at the start of each location and after
#                   every cleared wave / hall. Continue on the title screen resumes there.
#   best times      fastest full run per difficulty, and the furthest location reached.

const PATH := "user://save.cfg"
const DIFFS := ["easy", "normal", "hard"]

static var difficulty: String = "normal"
static var look_speed: float = 1.0      # multiplies touch and mouse look
static var aim_assist: bool = true      # touch only: aim slows over a Bombie, light pull while firing
const LOOK_STEPS := [0.6, 0.8, 1.0, 1.25, 1.5, 2.0]
static var _cfg: ConfigFile
static var _loaded := false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_cfg = ConfigFile.new()
	if _cfg.load(PATH) != OK:
		_cfg = ConfigFile.new()
	difficulty = _cfg.get_value("settings", "difficulty", "normal")
	if not difficulty in DIFFS:
		difficulty = "normal"
	look_speed = _cfg.get_value("settings", "look_speed", 1.0)
	aim_assist = _cfg.get_value("settings", "aim_assist", true)

static func _save() -> void:
	if OS.has_environment("DZ_SELFTEST") and not OS.has_environment("DZ_SAVETEST"):
		return       # automated runs never touch the player's save
	_cfg.save(PATH)

static func set_difficulty(d: String) -> void:
	_load()
	difficulty = d
	_cfg.set_value("settings", "difficulty", d)
	_save()

static func cycle_difficulty() -> String:
	_load()
	set_difficulty(DIFFS[(DIFFS.find(difficulty) + 1) % DIFFS.size()])
	return difficulty

static func cycle_look_speed() -> float:
	_load()
	var i := LOOK_STEPS.find(look_speed)
	look_speed = LOOK_STEPS[(i + 1) % LOOK_STEPS.size()] if i >= 0 else 1.0
	_cfg.set_value("settings", "look_speed", look_speed)
	_save()
	return look_speed

static func toggle_aim_assist() -> bool:
	_load()
	aim_assist = not aim_assist
	_cfg.set_value("settings", "aim_assist", aim_assist)
	_save()
	return aim_assist

# --- difficulty multipliers -----------------------------------------------------
static func _m(easy: float, hard: float) -> float:
	_load()
	match difficulty:
		"easy":
			return easy
		"hard":
			return hard
	return 1.0

static func hp_mult() -> float:
	return _m(0.75, 1.25)

static func dmg_mult() -> float:
	return _m(0.6, 1.35)

static func count_mult() -> float:
	return _m(0.8, 1.2)

static func spawn_mult() -> float:
	return _m(0.85, 1.15)

# --- checkpoint -----------------------------------------------------------------
static func save_checkpoint(data: Dictionary) -> void:
	_load()
	_cfg.set_value("checkpoint", "data", data)
	_cfg.set_value("checkpoint", "difficulty", difficulty)
	var furthest: int = _cfg.get_value("records", "furthest", 0)
	if int(data.get("loc_index", 0)) > furthest:
		_cfg.set_value("records", "furthest", int(data["loc_index"]))
	_save()

static func has_checkpoint() -> bool:
	_load()
	return _cfg.has_section_key("checkpoint", "data")

static func checkpoint() -> Dictionary:
	_load()
	return _cfg.get_value("checkpoint", "data", {})

static func clear_checkpoint() -> void:
	_load()
	if _cfg.has_section("checkpoint"):
		_cfg.erase_section("checkpoint")
	_save()

# --- records --------------------------------------------------------------------
static func best_time(d: String = "") -> float:
	_load()
	return _cfg.get_value("records", "best_" + (d if d != "" else difficulty), -1.0)

static func record_win(run_time: float) -> bool:
	_load()
	var key := "best_" + difficulty
	var prev: float = _cfg.get_value("records", key, -1.0)
	var better := prev < 0.0 or run_time < prev
	if better:
		_cfg.set_value("records", key, run_time)
	_cfg.set_value("records", "furthest", 5)
	clear_checkpoint()
	_save()
	return better

static func furthest() -> int:
	_load()
	return _cfg.get_value("records", "furthest", 0)

static func fmt_time(t: float) -> String:
	if t < 0.0:
		return "--:--"
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
