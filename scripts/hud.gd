class_name DeadZoneHUD
extends CanvasLayer

# HUD built in code: HP bar, round + enemies, ammo + gear counts, crosshair,
# announcements, damage vignette, win / lose overlays.

var _hp_fill: ColorRect
var _hp_label: Label
var _round_label: Label
var _ammo_label: Label
var _gear_label: Label
var _msg_label: Label
var _msg_timer: float = 0.0
var _vignette: ColorRect
var _overlay: Panel
var _art: TextureRect
var _art_tween: Tween
var _overlay_title: Label
var _overlay_sub: Label
var _crosshair: Control
var _squad_label: Label
var _weapon_label: Label
var _hitmark: Control
var _hitmark_t := 0.0
var _objective_label: Label
var _boss_bg: ColorRect
var _boss_fill: ColorRect
var _boss_label: Label
var _boss_frac: float = 1.0
var _fade: ColorRect

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

var touch_mode: bool = false
var _hp_bg: ColorRect
var _vp := Vector2(1280, 720)
var _ui: float = 1.0

func _build() -> void:
	touch_mode = TouchControls.is_touch_device()
	_ui = 1.3 if touch_mode else 1.0
	var fs := func(n: int) -> int: return int(round(n * _ui))
	# --- HP bar (top-left) ---
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0, 0, 0, 0.6)
	add_child(_hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.7, 0.18, 0.12)
	add_child(_hp_fill)
	_hp_label = _label("HP 100", Vector2.ZERO, fs.call(18), Color(1, 1, 1))
	# --- Round (top-center) ---
	_round_label = _label("ROUND 1 / 3", Vector2.ZERO, fs.call(24), Color(1, 0.8, 0.3))
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# --- Ammo + gear (top-right) ---
	_ammo_label = _label("30 / 30", Vector2.ZERO, fs.call(30), Color(1, 1, 1))
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gear_label = _label("", Vector2.ZERO, fs.call(17), Color(0.8, 0.85, 0.8))
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# --- Crosshair (center) ---
	_crosshair = Control.new()
	_crosshair.size = Vector2(2, 2)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair)
	for rect in [
		[Vector2(-1, -14), Vector2(2, 10)], [Vector2(-1, 4), Vector2(2, 10)],
		[Vector2(-14, -1), Vector2(10, 2)], [Vector2(4, -1), Vector2(10, 2)],
	]:
		var bar := ColorRect.new()
		bar.color = Color(1, 1, 1, 0.9)
		bar.position = rect[0]
		bar.size = rect[1]
		_crosshair.add_child(bar)
	var dot := ColorRect.new()
	dot.color = Color(1, 0.85, 0.2)
	dot.position = Vector2(-2, -2)
	dot.size = Vector2(4, 4)
	_crosshair.add_child(dot)
	_weapon_label = _label("", Vector2.ZERO, fs.call(15), Color(1.0, 0.82, 0.35))
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# hitmarker: four short diagonal ticks around the crosshair
	_hitmark = Control.new()
	_hitmark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitmark.visible = false
	add_child(_hitmark)
	for k in 4:
		var t := ColorRect.new()
		t.color = Color(1, 1, 1, 0.95)
		t.size = Vector2(9, 2)
		t.pivot_offset = Vector2(0, 1)
		var ang := PI * 0.25 + k * PI * 0.5
		t.position = Vector2(cos(ang), sin(ang)) * 9.0
		t.rotation = ang
		_hitmark.add_child(t)
	# --- Squad status (under HP) + objective (under the round line) ---
	_squad_label = _label("", Vector2.ZERO, fs.call(15), Color(0.85, 0.9, 0.85))
	_objective_label = _label("", Vector2.ZERO, fs.call(17), Color(0.75, 0.95, 0.75))
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# --- Boss bar (top-centre, only during a boss fight) ---
	_boss_bg = ColorRect.new()
	_boss_bg.color = Color(0, 0, 0, 0.65)
	_boss_bg.visible = false
	add_child(_boss_bg)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color(0.75, 0.2, 0.08)
	_boss_fill.visible = false
	add_child(_boss_fill)
	_boss_label = _label("THE BRUTE", Vector2.ZERO, fs.call(16), Color(1.0, 0.6, 0.35))
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.visible = false
	# --- Message (above the bottom controls) ---
	_msg_label = _label("", Vector2.ZERO, fs.call(22), Color(1, 0.85, 0.3))
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# --- Damage vignette ---
	_vignette = ColorRect.new()
	_vignette.color = Color(0.8, 0.05, 0.05, 0.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)
	# --- Win / lose overlay ---
	# Full-screen concept art (assets/concept/) behind the intro and end cards.
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.modulate = Color(1, 1, 1, 0)
	add_child(_art)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_overlay = Panel.new()
	_overlay.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.03, 0.04, 0.92)
	style.border_color = Color(0.9, 0.7, 0.2)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	_overlay.add_theme_stylebox_override("panel", style)
	add_child(_overlay)
	_overlay_title = _label("", Vector2(0, 30), 44, Color(1, 0.8, 0.3), _overlay)
	_overlay_title.size = Vector2(600, 60)
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_sub = _label("", Vector2(0, 110), 20, Color(0.9, 0.9, 0.9), _overlay)
	_overlay_sub.size = Vector2(600, 100)
	_overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	get_viewport().size_changed.connect(_layout)
	_layout()

# Positions follow the live viewport size (stretch "expand" widens it on
# phones with wide screens), so nothing is clipped on any landscape aspect.
func _layout() -> void:
	_vp = get_viewport().get_visible_rect().size
	var w := _vp.x
	var m := 16.0 * _ui
	var bar_w := 260.0 * _ui
	_hp_bg.position = Vector2(m, m)
	_hp_bg.size = Vector2(bar_w, 26)
	_hp_fill.position = _hp_bg.position + Vector2(2, 2)
	_hp_label.position = Vector2(m + 4, m + 28)
	_round_label.size = Vector2(w * 0.42, 40)
	_round_label.position = Vector2((w - _round_label.size.x) * 0.5, 12)
	_ammo_label.size = Vector2(300, 44)
	_ammo_label.position = Vector2(w - 300 - m, 10)
	_gear_label.size = Vector2(340, 28)
	_gear_label.position = Vector2(w - 340 - m, 10 + 44 * _ui * 0.85)
	_crosshair.position = _vp * 0.5
	_hitmark.position = _vp * 0.5
	_weapon_label.size = Vector2(340, 24)
	_weapon_label.position = Vector2(w - 340 - m, 10 + 44 * _ui * 0.85 + 24 * _ui)
	_squad_label.position = Vector2(m + 4, m + 28 + 26 * _ui)
	_objective_label.size = Vector2(w * 0.5, 30)
	_objective_label.position = Vector2((w - _objective_label.size.x) * 0.5, 12 + 36 * _ui)
	var bw := w * 0.36
	_boss_bg.position = Vector2((w - bw) * 0.5, 12 + 70 * _ui)
	_boss_bg.size = Vector2(bw, 16)
	_boss_fill.position = _boss_bg.position + Vector2(2, 2)
	_boss_fill.size = Vector2((bw - 4.0) * _boss_frac, 12)
	_boss_label.size = Vector2(bw, 24)
	_boss_label.position = _boss_bg.position + Vector2(0, 18)
	_fade.position = Vector2.ZERO
	_fade.size = _vp
	_msg_label.size = Vector2(w * 0.5, 34)
	_msg_label.position = Vector2((w - _msg_label.size.x) * 0.5, _vp.y * (0.25 if touch_mode else 0.88))
	_vignette.position = Vector2.ZERO
	_vignette.size = _vp
	_art.position = Vector2.ZERO
	_art.size = _vp
	_overlay.size = Vector2(600, 260)
	_overlay.position = (_vp - _overlay.size) * 0.5
	set_hp_fill()

var _hp_frac: float = 1.0

func set_hp_fill() -> void:
	_hp_fill.size = Vector2((_hp_bg.size.x - 4.0) * _hp_frac, 22)

func _label(text: String, pos: Vector2, size: int, color: Color, parent: Node = null) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	(parent if parent != null else self).add_child(l)
	return l

func _process(delta: float) -> void:
	if _hitmark_t > 0.0:
		_hitmark_t -= delta
		if _hitmark_t <= 0.0:
			_hitmark.visible = false
	if _msg_timer > 0.0:
		_msg_timer -= delta
		if _msg_timer <= 0.0:
			_msg_label.text = ""
	if _vignette.color.a > 0.0:
		var c := _vignette.color
		c.a = maxf(0.0, c.a - delta * 1.6)
		_vignette.color = c

func set_hp(hp: float, max_hp: float) -> void:
	var frac := clampf(hp / max_hp, 0.0, 1.0)
	_hp_frac = frac
	set_hp_fill()
	_hp_fill.color = Color(0.7, 0.18, 0.12) if frac > 0.3 else Color(0.9, 0.1, 0.05)
	_hp_label.text = "HP %d" % int(hp)

func set_round(round_num: int, total: int, enemies_left: int) -> void:
	_round_label.text = "ROUND %d / %d   —   BOMBIES LEFT: %d" % [round_num, total, enemies_left]

func set_status(text: String) -> void:
	_round_label.text = text

func set_objective(text: String) -> void:
	_objective_label.text = text

# Active member first, then whoever you left behind.
func set_squad(active_name: String, mate_name: String, mate_hp: float, mate_alive: bool, can_swap: bool) -> void:
	var mate := ("%s  %d HP" % [mate_name, int(mate_hp)]) if mate_alive else ("%s  DOWN" % mate_name)
	var hint := ""
	if can_swap and mate_alive:
		hint = "   ·   SWAP ready (%s)" % ("SWAP" if touch_mode else "TAB")
	_squad_label.text = "▶ %s\n   %s%s" % [active_name, mate, hint]
	_squad_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.85) if mate_alive else Color(1.0, 0.45, 0.4))

func set_squad_list(active_name: String, rows: Array, can_swap: bool) -> void:
	var lines := "▶ %s" % active_name
	var any_down := false
	for r in rows:
		if r[2]:
			lines += "\n   %s  %d HP" % [r[0], int(r[1])]
		else:
			lines += "\n   %s  DOWN" % r[0]
			any_down = true
	if can_swap:
		lines += "\n   SWAP ready (%s)" % ("SWAP" if touch_mode else "TAB")
	_squad_label.text = lines
	_squad_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.6) if any_down else Color(0.85, 0.9, 0.85))

func set_weapon(name: String, melee: bool) -> void:
	_weapon_label.text = name + ("" if touch_mode else "   [X]")
	_weapon_label.visible = not touch_mode
	_ammo_label.visible = not melee

func hitmarker(headshot: bool) -> void:
	_hitmark.visible = true
	_hitmark_t = 0.12
	_hitmark.modulate = Color(1.0, 0.35, 0.25) if headshot else Color(1, 1, 1)
	_hitmark.scale = Vector2.ONE * (1.35 if headshot else 1.0)

func show_boss(on: bool, name: String = "THE BRUTE") -> void:
	_boss_bg.visible = on
	_boss_fill.visible = on
	_boss_label.visible = on
	_boss_label.text = name
	if on:
		set_boss_hp(1.0)

func set_boss_hp(frac: float) -> void:
	_boss_frac = clampf(frac, 0.0, 1.0)
	_boss_fill.size = Vector2((_boss_bg.size.x - 4.0) * _boss_frac, 12)

func fade(to_alpha: float, secs: float) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", to_alpha, secs)
	return tw

func set_ammo(mag: int, mag_size: int, grenades: int, mines: int, traps: int) -> void:
	_ammo_label.text = "%d / %d" % [mag, mag_size]
	_gear_label.text = "GND %d   ·   MIN %d   ·   ACID %d" % [grenades, mines, traps]

func show_message(text: String, hold: float = 2.5) -> void:
	_msg_label.text = text
	_msg_timer = hold

func damage_flash() -> void:
	var c := _vignette.color
	c.a = 0.45
	_vignette.color = c

func show_win(run_time: float = -1.0, best: float = -1.0, new_best: bool = false) -> void:
	_overlay_title.text = "DEAD ZONE CLEARED"
	_overlay_title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.4))
	var times := "RUN  %s     BEST  %s%s" % [Settings.fmt_time(run_time), Settings.fmt_time(best), "   — NEW RECORD" if new_best else ""]
	_overlay_sub.text = "The barricade held. The squad is out.\n%s\n%s" % [times, _restart_hint("run it back")]
	show_art("res://assets/ui/corridor_push.jpg", 0.85)
	_overlay.visible = true
	_crosshair.visible = false

func show_lose(where: String = "", has_checkpoint: bool = false) -> void:
	_overlay_title.text = "SQUAD DOWN"
	_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	_overlay_sub.text = "The whole squad is down%s and the horde keeps coming.\n%s" % [(" in the " + where.to_lower()) if where != "" else "",
		_restart_hint("go again from the last checkpoint" if has_checkpoint else "try again")]
	show_art("res://assets/ui/squad_barricade.jpg", 0.8)
	_overlay.visible = true
	_crosshair.visible = false


# Shows a concept board picture full-screen. hold < 0 keeps it up.
func show_art(path: String, alpha: float, hold: float = -1.0) -> void:
	if not ResourceLoader.exists(path):
		return
	_art.texture = load(path)
	if _art_tween != null and _art_tween.is_valid():
		_art_tween.kill()
	_art_tween = create_tween()
	_art_tween.tween_property(_art, "modulate:a", alpha, 0.6)
	if hold >= 0.0:
		_art_tween.tween_interval(hold)
		_art_tween.tween_property(_art, "modulate:a", 0.0, 1.2)

func _restart_hint(what: String) -> String:
	return ("TAP ANYWHERE to %s." if touch_mode else "Press R to %s.") % what
