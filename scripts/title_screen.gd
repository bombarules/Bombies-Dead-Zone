class_name TitleScreen
extends CanvasLayer

# Launch flow: intro cinematic (assets/ui/intro.ogv, skippable) -> title card
# over the key art -> DEPLOY. The game tree is paused until deploy.

signal deployed

var continue_run := false     # read by DeadZone when deployed fires
var _menu: VBoxContainer
var _diff_btn: Button
var _look_btn: Button
var _assist_btn: Button
var _best: Label

const INTRO := "res://assets/ui/intro.ogv"
const KEY_ART := "res://assets/ui/key_art.jpg"

var _video: VideoStreamPlayer
var _title: Control
var _prompt: Label
var _phase := "intro"   # intro | title | done
var _t := 0.0

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build_title()
	if ResourceLoader.exists(INTRO):
		_video = VideoStreamPlayer.new()
		_video.stream = load(INTRO)
		_video.expand = true
		_video.set_anchors_preset(Control.PRESET_FULL_RECT)
		_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_video)
		_video.finished.connect(_show_title)
		var skip := _label("tap / any key to skip", 16, Color(1, 1, 1, 0.55))
		skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		skip.offset_left = -260
		skip.offset_top = -44
		_video.add_child(skip)
		_video.play()
	else:
		_show_title()

func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.visible = false
	add_child(_title)
	if ResourceLoader.exists(KEY_ART):
		var art := TextureRect.new()
		art.texture = load(KEY_ART)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title.add_child(art)
	# darken the left side so the title reads over the art
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.anchor_right = 0.5
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(shade)
	var box := VBoxContainer.new()
	box.position = Vector2(60, 70)
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(box)
	box.add_child(_label("BOMBIES", 76, Color(0.92, 0.88, 0.2)))
	box.add_child(_label("DEAD ZONE", 46, Color(1.0, 0.3, 0.2)))
	var sub := _label("Six locations between you and the way out. Hold the line. They change while you fight.", 18, Color(0.9, 0.9, 0.85))
	sub.custom_minimum_size = Vector2(520, 0)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	_prompt = _label("", 26, Color(0.95, 0.85, 0.3))
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_prompt.offset_left = 60
	_prompt.offset_top = -90
	_title.add_child(_prompt)
	# menu: Continue (if there's a checkpoint) / New game / Difficulty, plus records + controls
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 10)
	box.add_child(_spacer(26))
	box.add_child(_menu)
	var touch := TouchControls.is_touch_device()
	var fs := 30 if touch else 24
	if Settings.has_checkpoint():
		var cp := Settings.checkpoint()
		var where: String = DeadZone.LOCATION_NAMES.get(DeadZone.LOCATIONS[clampi(int(cp.get("loc_index", 0)), 0, 5)], "")
		var wv := int(cp.get("wave", 0))
		_menu.add_child(_button("CONTINUE  —  %s%s" % [where, ("  ·  wave %d" % (wv + 1)) if wv > 0 else ""], fs, _on_continue))
	_menu.add_child(_button("NEW GAME", fs, _on_new))
	_diff_btn = _button("", fs, _on_diff)
	_menu.add_child(_diff_btn)
	_look_btn = _button("", fs, _on_look)
	_menu.add_child(_look_btn)
	if touch:
		_assist_btn = _button("", fs, _on_assist)
		_menu.add_child(_assist_btn)
	_best = _label("", 18, Color(0.85, 0.85, 0.8))
	box.add_child(_best)
	var help := _label("" if touch else "WASD move · mouse aim · LMB fire · RMB aim · R reload · X switch weapon · C cover · E use · G grenade · 1/2 traps · TAB swap · V view · F light", 15, Color(0.75, 0.78, 0.72))
	help.custom_minimum_size = Vector2(560, 0)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(help)
	box.add_child(_label("Made by Bomba", 15, Color(0.95, 0.8, 0.3)))
	_refresh_menu()

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _button(text: String, size: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.2))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.2))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.border_color = Color(0.9, 0.75, 0.2, 0.0)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	var sbh := sb.duplicate()
	sbh.border_color = Color(0.95, 0.8, 0.2, 0.9)
	sbh.bg_color = Color(0.1, 0.08, 0.0, 0.6)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("focus", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.custom_minimum_size = Vector2(460, 0)
	b.pressed.connect(cb)
	return b

func _refresh_menu() -> void:
	_diff_btn.text = "DIFFICULTY:  %s" % Settings.difficulty.to_upper()
	_look_btn.text = "LOOK SPEED:  %.2gx" % Settings.look_speed
	if _assist_btn != null:
		_assist_btn.text = "AIM ASSIST:  %s" % ("ON" if Settings.aim_assist else "OFF")
	var best := Settings.best_time()
	var far := Settings.furthest()
	_best.text = "BEST RUN (%s):  %s      FURTHEST:  %s" % [Settings.difficulty, Settings.fmt_time(best),
		DeadZone.LOCATION_NAMES[DeadZone.LOCATIONS[far]] if far > 0 or best > 0.0 else "—"]

func _on_diff() -> void:
	Settings.cycle_difficulty()
	_refresh_menu()

func _on_look() -> void:
	Settings.cycle_look_speed()
	_refresh_menu()

func _on_assist() -> void:
	Settings.toggle_aim_assist()
	_refresh_menu()

func _on_new() -> void:
	Settings.clear_checkpoint()
	continue_run = false
	_deploy()

func _on_continue() -> void:
	continue_run = true
	_deploy()

func _show_title() -> void:
	if _phase != "intro":
		return
	_phase = "title"
	_t = 0.0
	if _video != null:
		_video.stop()
		_video.visible = false
	_title.visible = true
	_title.modulate.a = 0.0
	create_tween().tween_property(_title, "modulate:a", 1.0, 0.8)
	_prompt.text = ""
	if _menu.get_child_count() > 0:
		(_menu.get_child(0) as Button).grab_focus()

func _process(delta: float) -> void:
	_t += delta
	if _phase == "title":
		_prompt.modulate.a = 0.55 + 0.45 * sin(_t * 3.0)

func _input(event: InputEvent) -> void:
	if _phase != "intro":
		return       # the menu buttons take mouse, touch and keyboard (arrows + enter)
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	_show_title()

func _deploy() -> void:
	if _phase != "title" or _t < 0.4:
		return
	_phase = "done"
	var tw := create_tween()
	for c in get_children():
		if c is CanvasItem:
			tw.parallel().tween_property(c, "modulate:a", 0.0, 0.5)
	await tw.finished
	deployed.emit()
	queue_free()
