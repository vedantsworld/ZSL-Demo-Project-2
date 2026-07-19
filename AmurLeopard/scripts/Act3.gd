extends Node2D

# ===========================================================================
#  ACT 3 — THE SANCTUARY RUN  (70-105 min)
#
#  A fortified border zone. Poachers patrol with flashlights; hidden wire
#  snares sit on the fastest lines. Scent vision reveals traps (pulsing red)
#  and interact disarms them — each one is +5 population in the epilogue, so
#  the greedy route and the safe route are deliberately in tension.
#
#  Climax: a spotlit river crossing where tall grass is the only cover.
# ===========================================================================

const WORLD := Vector2(1200, 3200)
const START_POS := Vector2(600, 3060)
const RIVER_Y0 := 380.0
const RIVER_Y1 := 700.0
const GOAL_Y := 140.0

const TRAP_COUNT := 14
const TRAP_REVEAL_R := 190.0     # scent vision radius
const TRAP_DISARM_R := 26.0
const TRAP_TRIGGER_R := 11.0
const ALERT_FILL_TIME := 1.5
const ALERT_DECAY := 0.5
const GRASS_CONCEAL := 0.75      # tall grass shrinks a cone's effective reach

var player: LeopardPlayer
var hud: CanvasLayer
var camera: Camera2D
var world: Node2D
var entities: YSort
var _bg: Node2D
var _overlay: Control
var _fx: Node2D

var traps := []
var watchers := []
var grass := []                  # Array of Rect2 cover zones
var spotlights := []             # river sweep lights

var alert := 0.0
var scent_charge := 1.0
var scent_active := false
var snared := 0.0                # >0 = stuck in a snare
var _act_t := 0.0
var _ended := false
var _rng := RandomNumberGenerator.new()
var _last_safe := START_POS
var _spot_tex: ImageTexture
var _font: Font

const SCENT_DRAIN := 0.30
const SCENT_REGEN := 0.18

func _ready() -> void:
	_rng.seed = 77007
	_font = Art.default_font()
	GameManager.current_act = 3
	GameManager.start_clock()
	VisualServer.set_default_clear_color(Palette.NIGHT_DEEP)

	world = Node2D.new()
	add_child(world)

	_bg = Node2D.new()
	_bg.set_script(preload("res://scripts/Act3BG.gd"))
	world.add_child(_bg)
	_bg.setup(WORLD, RIVER_Y0, RIVER_Y1)

	entities = YSort.new()
	world.add_child(entities)

	_build_grass()
	_build_traps()
	_build_patrols()
	_build_river()
	_build_goal()
	_build_player()

	_fx = Node2D.new()
	_fx.z_index = 120
	_fx.z_as_relative = false
	_fx.connect("draw", self, "_draw_fx")
	world.add_child(_fx)

	_build_overlay()
	_build_hud()

	hud.set_act("ACT III  ·  THE SANCTUARY RUN")
	hud.toast("Snares ahead. Use scent [Q] to find them.", Palette.UI_TEXT)
	set_process(true)

# --- construction -----------------------------------------------------------

func _build_grass() -> void:
	# Cover corridors. Placed deliberately, not randomly: they define the
	# stealth route, and the river bank patches are the climax's lifeline.
	var zones := [
		Rect2(120, 2600, 260, 180), Rect2(700, 2500, 300, 200),
		Rect2(340, 2150, 380, 160), Rect2(90, 1750, 240, 220),
		Rect2(760, 1700, 320, 200), Rect2(420, 1300, 300, 180),
		Rect2(140, 1000, 260, 170), Rect2(800, 950, 280, 180),
		# river-bank cover — the only safe holds during the sweep
		Rect2(180, RIVER_Y1 - 60, 150, 120), Rect2(520, RIVER_Y1 - 70, 160, 130),
		Rect2(880, RIVER_Y1 - 60, 150, 120),
		Rect2(300, RIVER_Y0 + 40, 170, 110), Rect2(720, RIVER_Y0 + 30, 180, 120),
		Rect2(400, 200, 400, 140),
	]
	var tuft := Art.grass_tuft(24, 22)
	for zv in zones:
		# `zones` is an untyped Array, so the loop var is a Variant and nothing
		# derived from it can be inferred with `:=`. Bind it to a typed local.
		var z: Rect2 = zv
		grass.append(z)
		# fill the zone with tufts so the cover reads visually, not just logically
		var cols := int(z.size.x / 12)
		var rows := int(z.size.y / 10)
		for i in range(cols):
			for j in range(rows):
				var p := z.position + Vector2(
					i * 12 + _rng.randf_range(-3, 3),
					j * 10 + _rng.randf_range(-3, 3))
				# Erode the border so cover doesn't read as a hard rectangle.
				# Tufts near an edge are increasingly likely to be skipped.
				var edge: float = min(
					min(p.x - z.position.x, z.end.x - p.x),
					min(p.y - z.position.y, z.end.y - p.y))
				if _rng.randf() > clamp(edge / 16.0, 0.15, 1.0):
					continue
				var s := Sprite.new()
				s.texture = tuft
				s.position = p
				# knocked back toward night green: this is a moonlit border zone,
				# not a daylit meadow
				s.modulate = Color(0.42, 0.58, 0.48, _rng.randf_range(0.8, 1.0))
				entities.add_child(s)

func in_grass(p: Vector2) -> bool:
	for g in grass:
		if g.has_point(p):
			return true
	return false

func _build_traps() -> void:
	# Traps sit on the tempting lines: open ground between cover.
	var spots := [
		Vector2(600, 2900), Vector2(430, 2740), Vector2(760, 2680),
		Vector2(250, 2420), Vector2(620, 2330), Vector2(880, 2260),
		Vector2(180, 2000), Vector2(540, 1930), Vector2(900, 1880),
		Vector2(340, 1560), Vector2(700, 1480), Vector2(1030, 1420),
		Vector2(260, 1150), Vector2(660, 880),
	]
	var hidden := Art.wire_trap(false)
	var shown := Art.wire_trap(true)
	for i in range(min(TRAP_COUNT, spots.size())):
		var s := Sprite.new()
		s.texture = hidden
		s.position = spots[i]
		s.modulate = Color(1, 1, 1, 0.16)     # nearly invisible until revealed
		entities.add_child(s)
		traps.append({
			"node": s, "pos": spots[i], "armed": true,
			"tex_hidden": hidden, "tex_shown": shown,
		})

func _build_patrols() -> void:
	var paths := [
		[Vector2(150, 2800), Vector2(1050, 2800), Vector2(1050, 2600), Vector2(150, 2600)],
		[Vector2(600, 2400), Vector2(200, 2150), Vector2(600, 1900), Vector2(1000, 2150)],
		[Vector2(150, 1700), Vector2(1050, 1600)],
		[Vector2(1000, 1300), Vector2(300, 1250), Vector2(1000, 1000)],
		[Vector2(200, 820), Vector2(1000, 820)],
	]
	for p in paths:
		var w := Watcher.new()
		w.mode = Watcher.MODE_PATROL
		w.path = p
		w.position = p[0]
		w.cone_range = 165.0
		w.cone_half = 0.46
		w.speed = _rng.randf_range(38.0, 58.0)
		entities.add_child(w)
		watchers.append(w)

func _build_river() -> void:
	# Sweeping spotlights over the ice. These are pools, not cones: there is
	# no angle to hide behind out here, only grass.
	_spot_tex = Art.spotlight_gradient(70)
	var xs := [200.0, 500.0, 800.0, 1050.0]
	for i in range(xs.size()):
		var s := Sprite.new()
		s.texture = _spot_tex
		s.position = Vector2(xs[i], (RIVER_Y0 + RIVER_Y1) * 0.5)
		s.z_index = 60
		s.z_as_relative = false
		world.add_child(s)
		spotlights.append({
			"node": s, "cx": xs[i],
			"amp": 170.0, "rate": _rng.randf_range(0.5, 0.85),
			"phase": i * 1.4, "r": 70.0,
		})

func _build_goal() -> void:
	var g := Area2D.new()
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.extents = Vector2(WORLD.x * 0.5, 18)
	shape.shape = rs
	g.add_child(shape)
	g.position = Vector2(WORLD.x * 0.5, GOAL_Y)
	g.connect("body_entered", self, "_on_goal")
	world.add_child(g)

func _build_player() -> void:
	player = LeopardPlayer.new()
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
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_WIDE)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.connect("draw", self, "_draw_overlay")
	cl.add_child(_overlay)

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
	_tick_scent(delta)
	_tick_traps(delta)
	_tick_spotlights(delta)
	_tick_stealth(delta)
	_tick_snare(delta)
	_update_hud()
	_fx.update()
	_overlay.update()

func _tick_scent(delta: float) -> void:
	scent_active = Input.is_action_pressed("scent") and scent_charge > 0.0
	if scent_active:
		scent_charge = max(0.0, scent_charge - SCENT_DRAIN * delta)
	else:
		scent_charge = min(1.0, scent_charge + SCENT_REGEN * delta)

func _tick_traps(delta: float) -> void:
	var t := OS.get_ticks_msec() / 1000.0
	var prompt := ""
	var near = null
	var nd := INF

	for tr in traps:
		if not tr["armed"]:
			continue
		var d: float = tr["pos"].distance_to(player.position)
		var revealed: bool = scent_active and d < TRAP_REVEAL_R
		var s: Sprite = tr["node"]
		if revealed:
			s.texture = tr["tex_shown"]
			s.modulate = Color(1, 1, 1, 0.55 + 0.45 * abs(sin(t * 4.0)))
		else:
			s.texture = tr["tex_hidden"]
			s.modulate = Color(1, 1, 1, 0.16)

		if d < nd:
			nd = d
			near = tr
		if d < TRAP_TRIGGER_R and snared <= 0.0:
			_snap(tr)

	if near != null and nd < TRAP_DISARM_R and near["armed"]:
		prompt = "[SPACE]  Disable snare"
		if Input.is_action_just_pressed("interact"):
			_disarm(near)
			prompt = ""
	hud.set_prompt(prompt if snared <= 0.0 else "Caught! Mash [SPACE] to break free")

func _disarm(tr) -> void:
	tr["armed"] = false
	tr["node"].modulate = Color(0.5, 0.6, 0.5, 0.35)
	tr["node"].rotation = 0.4
	GameManager.traps_destroyed += 1
	hud.toast("Snare disabled  (+5 population)", Palette.UI_GOOD)

func _snap(tr) -> void:
	# Stepping in a live snare pins you and lights you up — very loud.
	snared = 2.6
	tr["armed"] = false
	tr["node"].modulate = Color(1, 0.3, 0.3, 0.9)
	alert = min(1.0, alert + 0.5)
	hud.toast("Snared!", Palette.ALERT)

func _tick_snare(delta: float) -> void:
	if snared <= 0.0:
		player.input_locked = false
		return
	player.input_locked = true
	snared -= delta
	# mashing shortens it
	if Input.is_action_just_pressed("interact"):
		snared -= 0.35
	if snared <= 0.0:
		snared = 0.0
		player.input_locked = false
		hud.toast("Broke free.", Palette.UI_DIM)

func _tick_spotlights(delta: float) -> void:
	for s in spotlights:
		s["phase"] += s["rate"] * delta
		s["node"].position.x = s["cx"] + sin(s["phase"]) * s["amp"]

func _tick_stealth(delta: float) -> void:
	var conceal := GRASS_CONCEAL if in_grass(player.position) else 0.0
	# standing still in grass is near-perfect; sprinting through it is not
	if conceal > 0.0 and player.sprinting:
		conceal *= 0.45

	var seen := 0.0
	for w in watchers:
		seen = max(seen, w.sees(player.global_position, conceal))

	# river spotlights: radial, ignore facing
	for s in spotlights:
		var d: float = s["node"].position.distance_to(player.position)
		var reach: float = s["r"] * (1.0 - conceal)
		if d < reach:
			seen = max(seen, 1.0 - (d / max(reach, 0.001)))

	if snared > 0.0:
		seen = max(seen, 0.6)   # thrashing in a snare is impossible to miss

	if seen > 0.0:
		alert = min(1.0, alert + (delta / ALERT_FILL_TIME) * (0.4 + seen * 0.6))
	else:
		alert = max(0.0, alert - ALERT_DECAY * delta)

	if alert >= 1.0:
		for w in watchers:
			if w.position.distance_to(player.global_position) < 500.0:
				w.chase(player.global_position, 3.5)
			if w.alerted and w.position.distance_to(player.global_position) < 16.0:
				_caught()
	elif alert < 0.3:
		for w in watchers:
			if w.alerted:
				w.set_alerted(false)

	if alert < 0.2 and not in_grass(player.position):
		_last_safe = player.position

func _caught() -> void:
	if _ended:
		return
	hud.toast("Driven back by poachers.", Palette.ALERT)
	# Being caught costs ground and time, never the run.
	player.position = _last_safe + Vector2(0, 220)
	player.position.y = min(player.position.y, WORLD.y - 40)
	player.velocity = Vector2.ZERO
	alert = 0.0
	for w in watchers:
		w.set_alerted(false)

func _on_goal(body: Node) -> void:
	if body is LeopardPlayer and not _ended:
		_ended = true
		player.input_locked = true
		GameManager.stop_clock()
		hud.toast("The reserve.", Palette.UI_GOOD)
		yield(get_tree().create_timer(2.0), "timeout")
		GameManager.goto("epilogue")

# --- hud / draw -------------------------------------------------------------

func _update_hud() -> void:
	hud.set_time("ACT  " + GameManager.format_time(GameManager.ACT3_LIMIT - _act_t))
	hud.set_day("TOTAL  " + GameManager.format_time(GameManager.time_elapsed))
	var armed := 0
	for t in traps:
		if t["armed"]:
			armed += 1
	var obj := "Disable Traps  ·  %d disabled / %d left" % [GameManager.traps_destroyed, armed]
	if player.position.y < RIVER_Y1:
		obj = "Cross the river — stay in the grass"
	hud.set_objective(obj)
	hud.stamina = player.stamina
	hud.alert = alert

func _draw_fx() -> void:
	var c := _fx
	# scent vision: a soft bloom that reveals what's close, plus trap rings
	if scent_active:
		c.draw_circle(player.position, TRAP_REVEAL_R, Color(0.4, 0.9, 0.7, 0.05))
		c.draw_arc(player.position, TRAP_REVEAL_R, 0, TAU, 48, Color(0.5, 1.0, 0.8, 0.25), 1.0)
		var t := OS.get_ticks_msec() / 1000.0
		for tr in traps:
			if not tr["armed"]:
				continue
			var d: float = tr["pos"].distance_to(player.position)
			if d >= TRAP_REVEAL_R:
				continue
			var pulse := 0.45 + 0.55 * abs(sin(t * 4.0))
			c.draw_arc(tr["pos"], 13.0 + 3.0 * pulse, 0, TAU, 24,
				Color(0.85, 0.2, 0.2, 0.35 + 0.45 * pulse), 1.0)

	if snared > 0.0:
		c.draw_arc(player.position, 16.0, 0, TAU, 20, Color(1, 0.3, 0.3, 0.9), 2.0)

func _draw_overlay() -> void:
	var c := _overlay
	# Night vignette: the border zone is genuinely dark, which is what makes
	# the flashlight cones legible as the real light source. Built from thin
	# stacked strips so it falls off smoothly instead of banding into bars.
	var vign := Palette.SHADOW
	var strips := 14
	var depth := 4.0
	for i in range(strips):
		var f := float(i) / (strips - 1)
		var a: float = vign.a * pow(1.0 - f, 2.0) * 0.30
		var col := Color(vign.r, vign.g, vign.b, a)
		var o := i * depth
		c.draw_rect(Rect2(0, o, 640, depth), col)
		c.draw_rect(Rect2(0, 360 - o - depth, 640, depth), col)
		c.draw_rect(Rect2(o, 0, depth, 360), col)
		c.draw_rect(Rect2(640 - o - depth, 0, depth, 360), col)

	# scent meter
	var r := Rect2(8, 340, 90, 4)
	c.draw_rect(Rect2(r.position - Vector2(1, 1), r.size + Vector2(2, 2)), Color(0, 0, 0, 0.7))
	c.draw_rect(r, Color(0.1, 0.25, 0.2, 0.85))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * scent_charge, r.size.y)),
		Color(0.55, 1.0, 0.80, 0.9))

	if in_grass(player.position):
		if _font:
			c.draw_string(_font, Vector2(640 * 0.5 - 30, 330), "HIDDEN", Palette.UI_GOOD)
