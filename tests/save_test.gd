extends SceneTree
# Save round-trip: checkpoint + difficulty + best time survive a reload of the config.
func _initialize() -> void:
	Settings.set_difficulty("hard")
	Settings.save_checkpoint({"loc_index": 3, "wave": 2, "run_time": 412.5, "player": {"member": "veteran", "hp": 90.0}, "mates": []})
	Settings._loaded = false          # force a fresh read from disk
	Settings.difficulty = "normal"
	print("[SAVE] diff=", Settings.difficulty if Settings.has_checkpoint() else "?", " has=", Settings.has_checkpoint(), " cp=", Settings.checkpoint())
	print("[SAVE] after load diff=", Settings.difficulty, " hp_mult=", Settings.hp_mult())
	var better := Settings.record_win(600.0)
	print("[SAVE] best=", Settings.fmt_time(Settings.best_time()), " new=", better, " checkpoint cleared=", not Settings.has_checkpoint())
	Settings.set_difficulty("normal")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	quit()
