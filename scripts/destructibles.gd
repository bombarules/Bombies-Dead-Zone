class_name Destructibles
extends RefCounted

# Things in the levels that break:
#   ExplosiveBarrel - red drum; shoot it (or catch it in a blast) and it goes up, chaining
#                     into other barrels, igniting acid clouds and cracking pillars.
#   AlarmCar        - a parked car: hit it and its alarm wails with flashing amber lights;
#                     every Bombie in earshot turns towards it for a while (a lure).
#   CrackingPillar  - a damaged pillar; explosions crack it further until it collapses into
#                     a rubble pile, crushing whatever is under it (the rubble is new cover).
# Anything with take_damage() that isn't a Bombie can be shot (see DeadZonePlayer._shoot).

# Shared blast used by frags, mines and barrels.
static func explode(tree: SceneTree, parent: Node, p: Vector3, radius: float, damage: float, sfx: Sfx = null,
		hurt_squad: bool = false, source: Node = null) -> void:
	ToxicCloud.ignite_at(tree, p, sfx)
	for b in tree.get_nodes_in_group("bombie"):
		if b is Bombie and not b._dead:
			var d: float = (b as Node3D).global_position.distance_to(p)
			if d <= radius:
				var k := 1.0 - d / (radius * 1.3)
				b.take_damage(damage * k)
				var push: Vector3 = (b as Node3D).global_position - p
				b.knockback(push.normalized() * 9.0 * k)
	if hurt_squad:
		for m in tree.get_nodes_in_group("squad"):
			if m.get("alive"):
				var d2: float = (m as Node3D).global_position.distance_to(p)
				if d2 <= radius * 0.8:
					m.take_damage(damage * 0.25 * (1.0 - d2 / radius))
	# chain reactions (deferred a beat so a row of barrels ripples)
	for n in tree.get_nodes_in_group("destructible"):
		if n == source or not is_instance_valid(n):
			continue
		var d3: float = (n as Node3D).global_position.distance_to(p)
		if d3 <= radius * 1.15:
			n.blast(damage * (1.0 - d3 / (radius * 1.4)))
	Fx.flash(parent, p + Vector3(0, 0.6, 0), Color(1.0, 0.6, 0.25), radius * 1.1, 8.0, 0.45)
	Fx.burst(parent, p + Vector3(0, 0.3, 0), Color(1.0, 0.55, 0.2), Perf.particles(36), 7.0, 0.07)
	Fx.burst(parent, p + Vector3(0, 0.5, 0), Color(0.15, 0.14, 0.13), Perf.particles(24), 2.5, 0.16, 1.4)
	var wy := 0.14
	var g := tree.get_first_node_in_group("game")
	if g != null and g.level != null and g.level.has_method("water_y"):
		wy = g.level.water_y()
		if g.level.in_water(p):
			Fx.ripple(parent, Vector3(p.x, wy, p.z), radius * 1.2, 1.4, 2.5)
	if sfx != null:
		sfx.play("boom", 0.0)
	# camera shake on the player
	var pl := tree.get_first_node_in_group("player")
	if pl != null and pl.has_method("shake"):
		var near := clampf(1.0 - (pl as Node3D).global_position.distance_to(p) / 22.0, 0.0, 1.0)
		pl.shake(near * 0.6)
		if near > 0.2:
			Fx.buzz(int(140 * near))


static func snd(tree: SceneTree, name: String, db: float = 0.0) -> void:
	var g := tree.get_first_node_in_group("game")
	if g != null and g.sfx != null:
		g.sfx.play(name, db)

static func _bake_noise_tex(w: int, h: int, base: Color, dark: Color, seed: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for y in h:
		for x in w:
			var n := rng.randf()
			img.set_pixel(x, y, base.lerp(dark, n * 0.5))
	return ImageTexture.create_from_image(img)


class ExplosiveBarrel extends StaticBody3D:
	var hp := 40.0
	var sfx: Sfx = null
	var _gone := false
	var _fuse := -1.0
	static var _mat: StandardMaterial3D
	static var _band: StandardMaterial3D
	static var _mesh: CylinderMesh

	func _ready() -> void:
		add_to_group("destructible")
		collision_layer = 1
		if _mat == null:
			_mat = StandardMaterial3D.new()
			_mat.albedo_color = Color(0.55, 0.08, 0.05)
			_mat.roughness = 0.45
			_mat.metallic = 0.5
			_band = Fx.glow_mat(Color(1.0, 0.75, 0.1), 0.6)
			_mesh = CylinderMesh.new()
			_mesh.top_radius = 0.3
			_mesh.bottom_radius = 0.3
			_mesh.height = 0.9
			_mesh.radial_segments = 14
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = _mat
		mi.position.y = 0.45
		add_child(mi)
		for y in [0.25, 0.65]:
			var band := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.305
			bm.bottom_radius = 0.305
			bm.height = 0.06
			bm.radial_segments = 14
			band.mesh = bm
			band.material_override = _band
			band.position.y = y
			add_child(band)
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.3
		cs.height = 0.9
		col.shape = cs
		col.position.y = 0.45
		add_child(col)

	func take_damage(amount: float, _headshot: bool = false) -> void:
		if _gone:
			return
		hp -= amount
		if hp <= 0.0:
			_go()
		elif _fuse < 0.0 and hp < 20.0:
			_fuse = 0.6     # punctured: hissing, about to blow
			Fx.burst(get_parent(), global_position + Vector3(0, 0.9, 0), Color(1.0, 0.6, 0.2), 8, 2.0, 0.05, 0.4)

	func blast(dmg: float) -> void:
		if not _gone and _fuse < 0.0:
			_fuse = 0.12 + randf() * 0.12

	func _process(delta: float) -> void:
		if _fuse >= 0.0 and not _gone:
			_fuse -= delta
			if _fuse <= 0.0:
				_go()

	func _go() -> void:
		if _gone:
			return
		_gone = true
		var p := global_position + Vector3(0, 0.4, 0)
		var parent := get_parent()
		var tree := get_tree()
		collision_layer = 0
		visible = false
		Destructibles.explode(tree, parent, p, 5.5, 170.0, tree.get_first_node_in_group("game").sfx if tree.get_first_node_in_group("game") != null else null, true, self)
		queue_free()


class AlarmCar extends StaticBody3D:
	var sfx: Sfx = null
	var alarm := 0.0          # seconds left
	var alive := false        # true while wailing: Bombies treat it as a target
	var _lights: Array[OmniLight3D] = []
	var _lamps: Array[MeshInstance3D] = []
	var _beep := 0.0
	var _hits := 0.0
	static var _lamp_on: StandardMaterial3D
	static var _lamp_off: StandardMaterial3D

	func _ready() -> void:
		add_to_group("destructible")
		if _lamp_on == null:
			_lamp_on = Fx.glow_mat(Color(1.0, 0.6, 0.1), 5.0)
			_lamp_off = StandardMaterial3D.new()
			_lamp_off.albedo_color = Color(0.3, 0.2, 0.1)
		for sx in [-0.75, 0.75]:
			for sz in [-2.15, 2.15]:
				var lamp := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.3, 0.12, 0.06)
				lamp.mesh = bm
				lamp.material_override = _lamp_off
				lamp.position = Vector3(sx, 0.65, sz)
				add_child(lamp)
				_lamps.append(lamp)
		for sz in [-2.4, 2.4]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.6, 0.15)
			l.light_energy = 0.0
			l.omni_range = 6.0
			l.position = Vector3(0, 0.8, sz)
			add_child(l)
			_lights.append(l)

	func take_damage(amount: float, _headshot: bool = false) -> void:
		_hits += amount
		if _hits >= 20.0:
			_trip()

	func blast(_dmg: float) -> void:
		_trip()

	func _trip() -> void:
		_hits = 0.0
		if alarm <= 0.0:
			add_to_group("lure")
			alive = true
			var g := get_tree().get_first_node_in_group("game")
			if g != null and g.hud != null:
				g.hud.show_message("CAR ALARM — it's pulling them in", 2.5)
		alarm = 9.0

	func _process(delta: float) -> void:
		if alarm <= 0.0:
			return
		alarm -= delta
		var on := int(alarm * 3.0) % 2 == 0
		for l in _lights:
			l.light_energy = 2.6 if on else 0.0
		for m in _lamps:
			m.material_override = _lamp_on if on else _lamp_off
		_beep -= delta
		if _beep <= 0.0:
			_beep = 1.5
			if true:
				Destructibles.snd(get_tree(), "alarm", -7.0)
		if alarm <= 0.0:
			remove_from_group("lure")
			alive = false
			for l in _lights:
				l.light_energy = 0.0
			for m in _lamps:
				m.material_override = _lamp_off


class CrackingPillar extends StaticBody3D:
	var hp := 260.0
	var size := Vector3(1.1, 4.8, 1.1)
	var mat: Material
	var sfx: Sfx = null
	var _mi: MeshInstance3D
	var _cracks: Array[MeshInstance3D] = []
	var _down := false
	static var _crack_mat: StandardMaterial3D

	func _ready() -> void:
		add_to_group("destructible")
		if _crack_mat == null:
			_crack_mat = StandardMaterial3D.new()
			_crack_mat.albedo_color = Color(0.02, 0.02, 0.02)
			_crack_mat.emission_enabled = true
			_crack_mat.emission = Color(0.5, 0.2, 0.05)
			_crack_mat.emission_energy_multiplier = 0.25
		_mi = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		_mi.mesh = bm
		_mi.material_override = mat
		add_child(_mi)
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
		add_child(col)
		# visible damage from the start: a chunk missing, rebar, a first crack
		_add_crack(0.0)
		var rebar_mat := StandardMaterial3D.new()
		rebar_mat.albedo_color = Color(0.3, 0.14, 0.08)
		rebar_mat.metallic = 0.6
		for i in 3:
			var r := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.018
			cm.bottom_radius = 0.018
			cm.height = 0.7
			r.mesh = cm
			r.material_override = rebar_mat
			r.position = Vector3(size.x * 0.5 + 0.02, -0.4 + i * 0.12, -0.25 + i * 0.25)
			r.rotation.z = 0.3 - i * 0.25
			add_child(r)

	func _add_crack(level: float) -> void:
		var c := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size.x + 0.02, 0.04, 0.12 + level * 0.1)
		c.mesh = bm
		c.material_override = _crack_mat
		c.position = Vector3(0, randf_range(-1.2, 1.4), randf_range(-0.3, 0.3))
		c.rotation = Vector3(randf_range(-0.4, 0.4), randf_range(-1, 1), randf_range(-0.7, 0.7))
		add_child(c)
		_cracks.append(c)

	func take_damage(amount: float, _headshot: bool = false) -> void:
		_hurt(amount * 0.15)     # bullets chip it, slowly

	func blast(dmg: float) -> void:
		_hurt(dmg)

	func _hurt(amount: float) -> void:
		if _down:
			return
		var before := hp
		hp -= amount
		var steps := int((260.0 - hp) / 60.0) - int((260.0 - before) / 60.0)
		for i in steps:
			_add_crack(float(_cracks.size()))
			if true:
				Destructibles.snd(get_tree(), "crack", -4.0)
			Fx.burst(get_parent(), global_position + Vector3(0, randf_range(-1, 1.5), 0), Color(0.45, 0.43, 0.4), 12, 2.5, 0.06, 0.8)
		if hp <= 0.0:
			_collapse()

	func _collapse() -> void:
		_down = true
		remove_from_group("destructible")
		var base := global_position - Vector3(0, size.y * 0.5, 0)
		var parent := get_parent()
		if true:
			Destructibles.snd(get_tree(), "door", 2.0)
		var g := get_tree().get_first_node_in_group("game")
		if g != null and g.hud != null:
			g.hud.show_message("THE PILLAR'S COMING DOWN", 2.0)
		# crush anything standing next to it
		for b in get_tree().get_nodes_in_group("bombie"):
			if not b._dead and (b as Node3D).global_position.distance_to(base) < 2.6:
				b.take_damage(400.0)
		Fx.hurt_squad(get_tree(), base, 2.0, 30.0)
		Fx.burst(parent, base + Vector3(0, 1.5, 0), Color(0.5, 0.48, 0.45), Perf.particles(60), 4.0, 0.18, 2.2)
		var pl := get_tree().get_first_node_in_group("player")
		if pl != null and pl.has_method("shake"):
			pl.shake(0.7)
		# the top falls over, the bottom stays: replace with a rubble pile (low cover)
		var pieces := Node3D.new()
		parent.add_child(pieces)
		pieces.global_position = base
		var rng := RandomNumberGenerator.new()
		for i in 7:
			var sb := StaticBody3D.new()
			var s := Vector3(rng.randf_range(0.5, 1.0), rng.randf_range(0.35, 0.6), rng.randf_range(0.5, 1.1))
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = s
			mi.mesh = bm
			mi.material_override = mat
			sb.add_child(mi)
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = s
			col.shape = bs
			sb.add_child(col)
			pieces.add_child(sb)
			var target := Vector3(rng.randf_range(-1.3, 1.3), s.y * 0.5 + (0.3 if i > 4 else 0.0), rng.randf_range(-1.3, 1.3))
			sb.position = Vector3(target.x * 0.3, 2.0 + i * 0.4, target.z * 0.3)
			sb.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
			var tw := sb.create_tween()
			tw.tween_property(sb, "position", target, 0.35 + i * 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		queue_free()
