extends Node
# Screenshots of the launch flow: intro video -> title -> deploy -> gameplay.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await _w(2.5)
	await _shot("t1_intro_video")
	_key()
	await _w(1.5)
	await _shot("t2_title")
	_key()
	await _w(5.5)
	await _shot("t3_gameplay")
	await _w(6.0)
	await _shot("t4_gameplay_bombies")
	get_tree().quit()
func _key() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.physical_keycode = KEY_SPACE
	e.pressed = true
	Input.parse_input_event(e)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
func _w(s: float) -> void:
	await get_tree().create_timer(s, true).timeout
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/%s.png" % n)
	print("shot ", n)
