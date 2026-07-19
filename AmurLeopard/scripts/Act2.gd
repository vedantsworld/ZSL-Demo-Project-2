extends Node2D

# ===========================================================================
#  ACT 2 — THE MIGRATION  (35-70 min)
#
#  The cub is grown and disperses. A linear, vertically-progressing gauntlet:
#  forest -> highway -> logging -> highway -> logging+deadfall -> guard post
#  -> final highway -> border. Death is never a run-ender; it costs time,
#  which is the real currency (time feeds the epilogue's bonus).
# ===========================================================================

const WORLD := Vector2(900, 4300)
const START_POS := Vector2(450, 4160)
const GOAL_Y := 150.0

const MAX_HEALTH := 3
const ALERT_FILL_TIME := 1.5      # design doc: cone fills the meter in 1.5s
const ALERT_DECAY := 0.55
const RESPAWN_IFRAMES := 1.2

var player: LeopardPlayer
var hud: CanvasLayer
var camera: Camera2D
var world: Node2D
var entities: YSort        # depth-sorted by y (Act 2's world exceeds the z_index cap)
var _bg: Node2D
var _weather: Control

var health := MAX_HEALTH
var alert := 0.0
var checkpoints := []
var current_cp := 0
var _iframe := 0.0
var _ended := false
var _act_t := 0.0
var _rng := RandomNumberGenerator.new()

var cars := []
var blades := []
var deadfalls := []
var watchers := []
var roads := []

# Each road: y band + lane definitions. Cars recycle across the band.
const ROAD_DEFS := [
	{"y": 3500, "lanes": 3, "speed": [150, 205], "gap": [1.5, 2.8]},
	{"y": 2620, "lanes": 4, "speed": [175, 235], "gap": [1.2, 2.3]},
	{"y": 1020, "lanes": 5, "speed": [205, 285], "gap": [0.9, 1.8]},
]
const LANE_H := 34

func _ready() -> void:
	_rng.seed = 30303
	GameManager.current_act = 2
	GameManager.start_clock()
	VisualServer.set_default_clear_color(Palette.MUD)

	world = Node2D.new()
	add_child(world)

	_bg = Node2D.new()
	_bg.set_script(preload("res://scripts/Act2BG.gd"))
	world.add_child(_bg)
	_bg.setup(WORLD, ROAD_DEFS, LANE_H)

	entities = YSort.new()
	world.add_child(entities)

	_build_forest()
	_build_roads()
	_build_logging()
	_build_guard_post()
	_build_goal()
	_build_player()
	_build_overlay()
	_build_hud()

	checkpoints = [
		START_POS, Vector2(450, 3720), Vector2(450, 3330), Vector2(450, 2820),
		Vector2(450, 2440), Vector2(450, 1880), Vector2(450, 1230),
		Vector2(450, 800), Vector2(450, 330),
	]

	hud.set_act("ACT II  ·  THE MIGRATION")
	hud.toast("Head north. The forest is broken now.", Palette.UI_TEXT)
	set_process(true)

# --- construction -----------------------------------------------------------

func _build_forest() -> void:
	# Density falls off toward the border: the act opens in real forest and
	# thins into cleared ground, so the landscape itself tells the story.
	var tex := [Art.pine_tree(30, true), Art.pine_tree(34, false), Art.pine_tree(24, true)]
	var stumps := Art.stump(12)
	for i in range(240):
		var p := Vector2(_rng.randf_range(20, WORLD.x - 20), _rng.randf_range(120, WORLD.y - 20))
		var south := p.y / WORLD.y                 # 1.0 at the start, 0.0 at the border
		if _rng.randf() > south * south:
			continue
		if _on_road(p.y):
			continue
		var s := Sprite.new()
		s.texture = tex[_rng.randi() % 3]
		s.offset = Vector2(0, -s.texture.get_height() * 0.5)
		s.position = p
		entities.add_child(s)
	# stumps where the forest used to be
	for i in range(90):
		var p := Vector2(_rng.randf_range(20, WORLD.x - 20), _rng.randf_range(120, WORLD.y - 20))
		var north := 1.0 - (p.y / WORLD.y)
		if _rng.randf() > north or _on_road(p.y):
			continue
		var s := Sprite.new()
		s.texture = stumps
		s.position = p
		entities.add_child(s)

func _on_road(y: float) -> bool:
	for def in ROAD_DEFS:
		var y0: float = def["y"] - 30.0
		var y1: float = def["y"] + def["lanes"] * LANE_H + 30.0
		if y >= y0 and y <= y1:
			return true
	return false

func _build_roads() -> void:
	for def in ROAD_DEFS:
		var road := {"y": def["y"], "lanes": []}
		for i in range(def["lanes"]):
			var ly: float = def["y"] + i * LANE_H + LANE_H * 0.5
			var dir := 1 if i % 2 == 0 else -1
			road["lanes"].append({
				"y": ly,
				"dir": dir,
				"speed": _rng.randf_range(def["speed"][0], def["speed"][1]),
				"timer": _rng.randf_range(0.0, 2.0),
				"gap": def["gap"],
			})
		roads.append(road)

func _spawn_car(lane) -> void:
	var length := _rng.randi_range(28, 46)
	var a := Area2D.new()
	var s := Sprite.new()
	s.texture = Art.car(_rng.randi() % Palette.CAR_COLORS.size(), length)
	a.add_child(s)

	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.extents = Vector2(length * 0.5, 8)
	shape.shape = rs
	a.add_child(shape)

	var dir: int = lane["dir"]
	a.position = Vector2(-60 if dir > 0 else WORLD.x + 60, lane["y"])
	a.rotation = 0.0 if dir > 0 else PI
	a.connect("body_entered", self, "_on_car_hit")
	entities.add_child(a)
	cars.append({"node": a, "vel": Vector2(dir * lane["speed"], 0)})

func _build_logging() -> void:
	# Two logging bands: rotating blades, plus deadfall in the second.
	var blade_tex := Art.blade()
	var zones := [
		{"y0": 2900, "y1": 3300, "count": 5, "fall": false},
		{"y0": 1950, "y1": 2400, "count": 6, "fall": true},
	]
	for z in zones:
		# muddy worked ground + log piles for readability
		var pile := Sprite.new()
		pile.texture = Art.log_pile(120, 60)
		pile.position = Vector2(90, z["y0"] + 40)
		pile.z_index = -50
		world.add_child(pile)
		var pile2 := Sprite.new()
		pile2.texture = Art.log_pile(120, 60)
		pile2.position = Vector2(WORLD.x - 90, z["y1"] - 40)
		pile2.z_index = -50
		world.add_child(pile2)

		for i in range(z["count"]):
			var a := Area2D.new()
			var s := Sprite.new()
			s.texture = blade_tex
			a.add_child(s)
			var shape := CollisionShape2D.new()
			var cs := CircleShape2D.new()
			cs.radius = 17.0
			shape.shape = cs
			a.add_child(shape)

			var y: float = z["y0"] + (float(i) + 0.5) * (z["y1"] - z["y0"]) / z["count"]
			a.position = Vector2(_rng.randf_range(120, WORLD.x - 120), y)
			a.connect("body_entered", self, "_on_blade_hit")
			entities.add_child(a)
			blades.append({
				"node": a,
				"sprite": s,
				"spin": _rng.randf_range(4.0, 8.0) * (1 if _rng.randf() > 0.5 else -1),
				# oscillate horizontally: a moving threat band, not a static wall
				"cx": a.position.x,
				"amp": _rng.randf_range(70, 190),
				"rate": _rng.randf_range(0.4, 0.9),
				"phase": _rng.randf() * TAU,
			})

		if z["fall"]:
			for i in range(3):
				_make_deadfall(z["y0"] + 60 + i * 110)

func _make_deadfall(y: float) -> void:
	var a := Area2D.new()
	var s := Sprite.new()
	s.texture = Art.fallen_tree(int(WORLD.x * 0.62))
	s.centered = true
	a.add_child(s)
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.extents = Vector2(WORLD.x * 0.31, 5)
	shape.shape = rs
	a.add_child(shape)
	a.position = Vector2(_rng.randf_range(200, WORLD.x - 200), y)
	a.connect("body_entered", self, "_on_deadfall_hit")
	a.monitoring = false
	s.visible = false
	entities.add_child(a)
	deadfalls.append({
		"node": a, "sprite": s, "state": 0,
		"t": _rng.randf_range(1.0, 5.0), "y": y,
	})

func _build_guard_post() -> void:
	# Fenced compound: two swept searchlights plus a patrolling guard.
	var post_tex := Art.fence_post()
	for x in range(40, int(WORLD.x) - 20, 26):
		for fy in [1880, 1260]:
			var f := Sprite.new()
			f.texture = post_tex
			f.position = Vector2(x, fy)
			entities.add_child(f)
	# leave two gaps to squeeze through
	_gap_clear(Vector2(240, 1880), 60)
	_gap_clear(Vector2(660, 1260), 60)

	var w1 := _mk_watcher(Vector2(220, 1760), Watcher.MODE_SWEEP)
	w1.base_angle = PI * 0.5
	w1.sweep_arc = 1.7
	w1.cone_range = 175.0

	var w2 := _mk_watcher(Vector2(690, 1450), Watcher.MODE_SWEEP)
	w2.base_angle = PI * 0.5
	w2.sweep_arc = 2.0
	w2.sweep_speed = 0.42
	w2.cone_range = 185.0

	var w3 := _mk_watcher(Vector2(450, 1600), Watcher.MODE_PATROL)
	w3.path = [Vector2(150, 1620), Vector2(760, 1620), Vector2(760, 1400), Vector2(150, 1400)]
	w3.cone_range = 140.0

	var w4 := _mk_watcher(Vector2(450, 620), Watcher.MODE_PATROL)
	w4.path = [Vector2(200, 700), Vector2(700, 560), Vector2(200, 420)]
	w4.cone_range = 150.0

func _gap_clear(pos: Vector2, radius: float) -> void:
	for c in entities.get_children():
		if c is Sprite and c.position.distance_to(pos) < radius:
			c.queue_free()

func _mk_watcher(pos: Vector2, m: int) -> Watcher:
	var w := Watcher.new()
	w.mode = m
	w.position = pos
	entities.add_child(w)
	watchers.append(w)
	return w

func _build_goal() -> void:
	var g := Area2D.new()
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.extents = Vector2(WORLD.x * 0.5, 20)
	shape.shape = rs
	g.add_child(shape)
	g.position = Vector2(WORLD.x * 0.5, GOAL_Y)
	g.connect("body_entered", self, "_on_goal")
	world.add_child(g)

func _build_player() -> void:
	player = LeopardPlayer.new()
	# The grown cub: a slightly larger silhouette than the Act 1 parent.
	player.body_scale = 1.1
	player.position = START_POS
	entities.add_child(player)
	player.rebuild_sprite(1.1)

	camera = Camera2D.new()
	camera.current = true
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(WORLD.x)
	camera.limit_bottom = int(WORLD.y)
	camera.smoothing_enabled = true
	camera.smoothing_speed = 5.0
	player.add_child(camera)

func _build_overlay() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	_weather = Control.new()
	_weather.set_anchors_preset(Control.PRESET_WIDE)
	_weather.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather.connect("draw", self, "_draw_overlay")
	cl.add_child(_weather)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.set_script(preload("res://scripts/HUD.gd"))
	add_child(hud)
	hud.cub_health = -1.0

# --- loop -------------------------------------------------------------------

func _process(delta: float) -> void:
	if _ended:
		return
	_act_t += delta
	_iframe = max(0.0, _iframe - delta)
	_tick_cars(delta)
	_tick_blades(delta)
	_tick_deadfalls(delta)
	_tick_stealth(delta)
	_tick_checkpoints()
	_update_hud()
	_weather.update()

func _tick_cars(delta: float) -> void:
	for road in roads:
		for lane in road["lanes"]:
			lane["timer"] -= delta
			if lane["timer"] <= 0.0:
				lane["timer"] = _rng.randf_range(lane["gap"][0], lane["gap"][1])
				_spawn_car(lane)

	var dead := []
	for c in cars:
		var n: Area2D = c["node"]
		n.position += c["vel"] * delta
		if n.position.x < -120 or n.position.x > WORLD.x + 120:
			dead.append(c)
	for c in dead:
		c["node"].queue_free()
		cars.erase(c)

func _tick_blades(delta: float) -> void:
	for b in blades:
		b["sprite"].rotation += b["spin"] * delta
		b["phase"] += b["rate"] * delta
		b["node"].position.x = b["cx"] + sin(b["phase"]) * b["amp"]

func _tick_deadfalls(delta: float) -> void:
	for d in deadfalls:
		d["t"] -= delta
		match d["state"]:
			0:  # dormant
				if d["t"] <= 0.0:
					d["state"] = 1
					d["t"] = 1.1          # telegraph window
					d["sprite"].visible = true
					d["sprite"].modulate = Color(1, 1, 1, 0.28)
					d["node"].position.y = d["y"] - 26
			1:  # telegraphing — visible but harmless
				d["sprite"].modulate.a = 0.28 + 0.35 * abs(sin(d["t"] * 14.0))
				if d["t"] <= 0.0:
					d["state"] = 2
					d["t"] = 0.9
					d["sprite"].modulate = Color(1, 1, 1, 1)
					d["node"].position.y = d["y"]
					d["node"].monitoring = true
					# catch anyone already standing in the strip
					_check_overlap(d["node"], "_on_deadfall_hit")
			2:  # landed — lethal briefly, then clears
				if d["t"] <= 0.0:
					d["state"] = 0
					d["t"] = _rng.randf_range(3.5, 7.0)
					d["sprite"].visible = false
					d["node"].monitoring = false
					d["node"].position.x = _rng.randf_range(200, WORLD.x - 200)

func _check_overlap(area: Area2D, cb: String) -> void:
	# monitoring was just enabled; body_entered won't fire for existing overlaps
	yield(get_tree(), "physics_frame")
	if not is_instance_valid(area):
		return
	for b in area.get_overlapping_bodies():
		call(cb, b)

func _tick_stealth(delta: float) -> void:
	var seen := 0.0
	for w in watchers:
		seen = max(seen, w.sees(player.global_position, 0.0))
	if seen > 0.0:
		# fills over ALERT_FILL_TIME at full exposure
		alert = min(1.0, alert + (delta / ALERT_FILL_TIME) * (0.45 + seen * 0.55))
	else:
		alert = max(0.0, alert - ALERT_DECAY * delta)

	if alert >= 1.0:
		for w in watchers:
			if w.position.distance_to(player.global_position) < 420.0:
				w.chase(player.global_position, 3.0)
		# guards close in; contact costs a checkpoint
		for w in watchers:
			if w.alerted and w.position.distance_to(player.global_position) < 16.0:
				_hit("Caught by a guard.")
	else:
		for w in watchers:
			if w.alerted and alert < 0.35:
				w.set_alerted(false)

func _tick_checkpoints() -> void:
	for i in range(checkpoints.size()):
		if i <= current_cp:
			continue
		if player.position.y <= checkpoints[i].y:
			current_cp = i
			hud.toast("Checkpoint", Palette.UI_DIM)

# --- hazards ----------------------------------------------------------------

func _on_car_hit(body: Node) -> void:
	if body is LeopardPlayer:
		_hit("Struck on the highway.")

func _on_blade_hit(body: Node) -> void:
	if body is LeopardPlayer:
		_hit("Caught by machinery.")

func _on_deadfall_hit(body: Node) -> void:
	if body is LeopardPlayer:
		_hit("Crushed by falling timber.")

func _hit(reason: String) -> void:
	if _iframe > 0.0 or _ended:
		return
	_iframe = RESPAWN_IFRAMES
	health -= 1
	if health <= 0:
		health = MAX_HEALTH
		hud.toast(reason + " Pushed back.", Palette.ALERT)
		current_cp = max(0, current_cp - 1)
	else:
		hud.toast(reason, Palette.ALERT)
	_respawn()

func _respawn() -> void:
	player.position = checkpoints[current_cp]
	player.velocity = Vector2.ZERO
	alert = 0.0
	for w in watchers:
		w.set_alerted(false)

func _on_goal(body: Node) -> void:
	if body is LeopardPlayer and not _ended:
		_ended = true
		player.input_locked = true
		hud.toast("The border. The reserve lies beyond.", Palette.UI_GOOD)
		yield(get_tree().create_timer(1.8), "timeout")
		GameManager.goto("act3")

# --- hud / overlay ----------------------------------------------------------

func _update_hud() -> void:
	hud.set_time("ACT  " + GameManager.format_time(GameManager.ACT2_LIMIT - _act_t))
	hud.set_day("TOTAL  " + GameManager.format_time(GameManager.time_elapsed))
	var dist := int(max(0.0, player.position.y - GOAL_Y))
	hud.set_objective(_objective_for(player.position.y) + "   ·   %dm to border" % (dist / 10))
	hud.stamina = player.stamina
	hud.alert = alert
	hud.set_prompt("")

func _objective_for(y: float) -> String:
	if y > 3550:
		return "Cross the Highway"
	if y > 2900:
		return "Through the Logging Zone"
	if y > 2650:
		return "Cross the Highway"
	if y > 1950:
		return "Watch for Deadfall"
	if y > 1250:
		return "Slip past the Guard Post"
	if y > 1020:
		return "Cross the Highway"
	return "Reach the Border"

func _draw_overlay() -> void:
	var c := _weather
	# health pips, top-centre
	for i in range(MAX_HEALTH):
		var r := Rect2(640 * 0.5 - 22 + i * 16, 8, 11, 11)
		c.draw_rect(r, Palette.ALERT if i < health else Color(0.2, 0.2, 0.22, 0.9))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)),
			Palette.ALERT.lightened(0.4) if i < health else Color(0.3, 0.3, 0.32, 0.9))
	if _iframe > 0.0:
		c.draw_rect(Rect2(0, 0, 640, 360), Color(0.9, 0.2, 0.15, 0.18 * (_iframe / RESPAWN_IFRAMES)))
