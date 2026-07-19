extends Node2D

# ===========================================================================
#  ACT 1 — THE FIRST WINTER  (0-35 min, exactly 7 in-game days)
#
#  Loop: find prey (scent) -> chase it down (sprint) -> haul the carcass back
#  to the den. Every 3 carcasses grows the cub one stage. Two stages to reach
#  Independent. Meanwhile the cub's warmth drains — faster at night, faster
#  still in a blizzard — and staying near the den slows the drain.
# ===========================================================================

const WORLD := Vector2(2400, 1600)
const DEN_POS := Vector2(1200, 800)

const HUNTS_PER_STAGE := 3
const STAGES_TO_INDEPENDENT := 2          # newborn -> juvenile -> independent
const TOTAL_HUNTS := HUNTS_PER_STAGE * STAGES_TO_INDEPENDENT

const PREY_MIN_R := 200.0                 # design doc: spawn 200-400px from den
const PREY_MAX_R := 400.0
const MAX_PREY := 3
const PREY_RESPAWN := 6.0

# Warmth is on a 0..1 scale. The base rate empties a full bar in ~1000s of
# daylight (~3.3 in-game days); night doubles it and a blizzard adds on top.
# Budget over the full 7 days lands a little under what 6 feeds restore, so
# the cub lives if you keep pace and dies if you dawdle.
const CUB_DRAIN_BASE := 0.001             # per second, 0..1 scale
const CUB_DRAIN_NIGHT_MULT := 2.0
const CUB_DRAIN_BLIZZARD_MULT := 1.7
const CUB_WARMTH_RADIUS := 70.0           # near the den = drain more than halved
const CUB_FEED_RESTORE := 0.5

const SCENT_DRAIN := 0.34
const SCENT_REGEN := 0.20
const KILL_RANGE := 22.0
const PICKUP_RANGE := 26.0
const DEN_RANGE := 46.0

var player: LeopardPlayer
var hud: CanvasLayer
var camera: Camera2D
var world: Node2D          # everything that scrolls
var entities: YSort        # depth-sorted by y (z_index caps at 4096, so YSort)
var _bg: Node2D
var _scent_layer: Node2D   # world-space, drawn above everything
var _weather: Control      # screen-space night tint + snow

var prey := []             # Array of Dictionaries
var carcasses := []
var trees := []
var rocks := []

var hunts := 0
var cub_stage := 0
var cub_health := 1.0
var cub_sprite: Sprite
var den_sprite: Sprite

var day := 1
var day_t := 0.0
var act_t := 0.0
var is_night := false
var blizzard := false
var _blizzard_days := [3, 6]

var scent_charge := 1.0
var scent_active := false

var _prey_respawn_t := 0.0
var _rng := RandomNumberGenerator.new()
var _flakes := []
var _ended := false
var _carried = null

# ---------------------------------------------------------------------------

func _ready() -> void:
	_rng.seed = 91125
	GameManager.current_act = 1
	GameManager.start_clock()
	VisualServer.set_default_clear_color(Palette.SNOW)

	world = Node2D.new()
	add_child(world)

	_bg = Node2D.new()
	_bg.set_script(preload("res://scripts/Act1BG.gd"))
	world.add_child(_bg)
	_bg.setup(WORLD, DEN_POS)

	entities = YSort.new()
	world.add_child(entities)

	_build_scenery()
	_build_den()
	_build_player()

	# Scent trail must draw above the world, so it gets its own high-z node
	# rather than living in this node's own _draw (which renders first).
	_scent_layer = Node2D.new()
	_scent_layer.z_index = 100
	_scent_layer.z_as_relative = false
	_scent_layer.connect("draw", self, "_draw_scent")
	world.add_child(_scent_layer)

	_build_weather()
	_build_hud()

	for i in range(MAX_PREY):
		_spawn_prey()

	for i in range(120):
		_flakes.append({
			"p": Vector2(_rng.randf_range(0, 640), _rng.randf_range(0, 360)),
			"s": _rng.randf_range(20.0, 60.0),
			"d": _rng.randf_range(-14.0, 14.0),
		})

	hud.set_act("ACT I  ·  THE FIRST WINTER")
	hud.toast("Feed the cub. Three kills to grow.", Palette.UI_TEXT)
	set_process(true)

func _build_scenery() -> void:
	var tex_dark := Art.pine_tree(30, true)
	var tex_lite := Art.pine_tree(34, false)
	var tex_small := Art.pine_tree(22, true)
	for i in range(150):
		var p := Vector2(_rng.randf_range(40, WORLD.x - 40), _rng.randf_range(40, WORLD.y - 40))
		# keep the den clearing readable
		if p.distance_to(DEN_POS) < 190.0:
			continue
		var s := Sprite.new()
		var pick := _rng.randi() % 3
		s.texture = [tex_dark, tex_lite, tex_small][pick]
		# offset the pivot to the trunk base so YSort depth matches the ground
		s.offset = Vector2(0, -s.texture.get_height() * 0.5)
		s.position = p
		entities.add_child(s)
		trees.append(s)

	var rock_tex := Art.rock(18)
	for i in range(40):
		var p := Vector2(_rng.randf_range(40, WORLD.x - 40), _rng.randf_range(40, WORLD.y - 40))
		if p.distance_to(DEN_POS) < 120.0:
			continue
		var s := Sprite.new()
		s.texture = rock_tex
		s.position = p
		entities.add_child(s)
		rocks.append(s)

func _build_den() -> void:
	den_sprite = Sprite.new()
	den_sprite.texture = Art.den()
	den_sprite.position = DEN_POS
	entities.add_child(den_sprite)

	cub_sprite = Sprite.new()
	cub_sprite.texture = Art.cub(0)
	cub_sprite.position = DEN_POS + Vector2(0, 14)
	entities.add_child(cub_sprite)

func _build_player() -> void:
	player = LeopardPlayer.new()
	player.position = DEN_POS + Vector2(60, 60)
	entities.add_child(player)

	camera = Camera2D.new()
	camera.current = true
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(WORLD.x)
	camera.limit_bottom = int(WORLD.y)
	camera.smoothing_enabled = true
	camera.smoothing_speed = 6.0
	player.add_child(camera)

func _build_weather() -> void:
	# Night tint and snowfall are screen-space: they should not scroll.
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	_weather = Control.new()
	_weather.set_anchors_preset(Control.PRESET_WIDE)
	_weather.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather.connect("draw", self, "_draw_weather")
	cl.add_child(_weather)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.set_script(preload("res://scripts/HUD.gd"))
	add_child(hud)
	hud.show_alert = false      # no humans in Act 1

# ---------------------------------------------------------------------------
#  MAIN LOOP
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _ended:
		return
	act_t += delta
	_tick_day(delta)
	_tick_scent(delta)
	_tick_prey(delta)
	_tick_cub(delta)
	_tick_interact()
	_tick_flakes(delta)
	_update_hud()
	_scent_layer.update()
	_weather.update()

	if hunts >= TOTAL_HUNTS:
		_finish(false)
	elif act_t >= GameManager.ACT1_LIMIT:
		# ran out of winter without raising the cub
		_finish(true)

func _tick_day(delta: float) -> void:
	day_t += delta
	if day_t >= GameManager.DAY_LENGTH:
		day_t -= GameManager.DAY_LENGTH
		day += 1
		GameManager.days_survived = day - 1
		blizzard = _blizzard_days.has(day)
		if blizzard:
			hud.toast("A blizzard closes in. The cub is losing warmth.", Palette.ALERT)
		else:
			hud.toast("Day %d" % day, Palette.UI_TEXT)
	# night occupies the back 40% of each day
	var frac := day_t / GameManager.DAY_LENGTH
	var was_night := is_night
	is_night = frac > 0.60
	if is_night and not was_night:
		hud.toast("Night falls. Warmth drains faster.", Palette.ICE)

func night_strength() -> float:
	# 0 at dusk, 1 at deep night — drives the tint and the drain multiplier
	var frac := day_t / GameManager.DAY_LENGTH
	if frac <= 0.60:
		return 0.0
	return sin(clamp((frac - 0.60) / 0.40, 0.0, 1.0) * PI)

func _tick_flakes(delta: float) -> void:
	var speed := 3.0 if blizzard else 1.0
	for f in _flakes:
		f["p"].y += f["s"] * delta * speed
		f["p"].x += f["d"] * delta * speed
		if f["p"].y > 360:
			f["p"].y = -4
			f["p"].x = _rng.randf_range(0, 640)
		if f["p"].x < -8:
			f["p"].x = 648
		elif f["p"].x > 648:
			f["p"].x = -8

# --- scent ------------------------------------------------------------------

func _tick_scent(delta: float) -> void:
	scent_active = Input.is_action_pressed("scent") and scent_charge > 0.0
	if scent_active:
		scent_charge = max(0.0, scent_charge - SCENT_DRAIN * delta)
	else:
		scent_charge = min(1.0, scent_charge + SCENT_REGEN * delta)

func nearest_prey():
	var best = null
	var bd := INF
	for p in prey:
		if p["dead"]:
			continue
		var d: float = p["node"].position.distance_to(player.position)
		if d < bd:
			bd = d
			best = p
	return best

# --- prey -------------------------------------------------------------------

func _spawn_prey() -> void:
	if prey.size() >= MAX_PREY:
		return
	var ang := _rng.randf() * TAU
	var r := _rng.randf_range(PREY_MIN_R, PREY_MAX_R)
	var pos := DEN_POS + Vector2(cos(ang), sin(ang)) * r
	pos.x = clamp(pos.x, 60, WORLD.x - 60)
	pos.y = clamp(pos.y, 60, WORLD.y - 60)

	var is_deer := _rng.randf() > 0.55
	var s := Sprite.new()
	var frames := []
	for i in range(2):
		frames.append(Art.deer(i) if is_deer else Art.hare(i))
	s.texture = frames[0]
	s.position = pos
	entities.add_child(s)

	prey.append({
		"node": s,
		"frames": frames,
		"fi": 0,
		"ft": 0.0,
		"deer": is_deer,
		"dead": false,
		"home": pos,
		"vel": Vector2.ZERO,
		"wander": _rng.randf() * TAU,
		"wander_t": 0.0,
		"flee_t": 0.0,
		"speed": 128.0 if is_deer else 142.0,
		"facing": Vector2.RIGHT,
	})

func _tick_prey(delta: float) -> void:
	_prey_respawn_t -= delta
	var alive := 0
	for p in prey:
		if not p["dead"]:
			alive += 1
	if alive < MAX_PREY and _prey_respawn_t <= 0.0:
		_spawn_prey()
		_prey_respawn_t = PREY_RESPAWN

	for p in prey:
		if p["dead"]:
			continue
		var node: Sprite = p["node"]
		var to_player: Vector2 = player.position - node.position
		var dist := to_player.length()

		# Flee radius scales with how much noise the leopard is making, so a
		# slow stalk genuinely gets you closer than a full sprint.
		var flee_r: float = 60.0 + 90.0 * player.noise_level()
		if dist < flee_r:
			p["flee_t"] = 1.2
		p["flee_t"] = max(0.0, p["flee_t"] - delta)

		var desired := Vector2.ZERO
		if p["flee_t"] > 0.0:
			desired = -to_player.normalized() * p["speed"]
			# don't let prey bolt off the map — arc back toward home
			var home_pull: Vector2 = (p["home"] - node.position)
			if home_pull.length() > 520.0:
				desired = home_pull.normalized() * p["speed"]
		else:
			p["wander_t"] -= delta
			if p["wander_t"] <= 0.0:
				p["wander_t"] = _rng.randf_range(0.8, 2.4)
				p["wander"] = _rng.randf() * TAU
				if (p["home"] - node.position).length() > 240.0:
					p["wander"] = (p["home"] - node.position).angle()
			desired = Vector2(cos(p["wander"]), sin(p["wander"])) * p["speed"] * 0.22

		p["vel"] = p["vel"].linear_interpolate(desired, clamp(delta * 5.0, 0.0, 1.0))
		node.position += p["vel"] * delta
		node.position.x = clamp(node.position.x, 30, WORLD.x - 30)
		node.position.y = clamp(node.position.y, 30, WORLD.y - 30)

		if p["vel"].length() > 8.0:
			p["facing"] = p["vel"].normalized()
			p["ft"] += delta
			var rate: float = 0.09 if p["flee_t"] > 0.0 else 0.22
			if p["ft"] > rate:
				p["ft"] = 0.0
				p["fi"] = (p["fi"] + 1) % 2
				node.texture = p["frames"][p["fi"]]
		node.flip_h = p["facing"].x < 0.0

func _kill_prey(p) -> void:
	p["dead"] = true
	var node: Sprite = p["node"]
	var pos: Vector2 = node.position
	node.queue_free()
	# Drop it from the live list: _spawn_prey caps on prey.size(), so leaving
	# carcass entries here would permanently block respawns after MAX_PREY kills.
	prey.erase(p)

	var c := Sprite.new()
	c.texture = Art.carcass(1 if p["deer"] else 0)
	c.position = pos
	entities.add_child(c)
	carcasses.append({"node": c, "deer": p["deer"]})
	hud.toast("Kill. Haul it to the den.", Palette.UI_TEXT)
	_prey_respawn_t = PREY_RESPAWN

# --- interaction ------------------------------------------------------------

func _tick_interact() -> void:
	var prompt := ""

	if _carried == null:
		# nearest live prey in kill range?
		var np = nearest_prey()
		if np != null and np["node"].position.distance_to(player.position) < KILL_RANGE:
			prompt = "[SPACE]  Pounce"
			if Input.is_action_just_pressed("interact"):
				_kill_prey(np)
				prompt = ""
		else:
			var nc = _nearest_carcass()
			if nc != null and nc["node"].position.distance_to(player.position) < PICKUP_RANGE:
				prompt = "[SPACE]  Take carcass"
				if Input.is_action_just_pressed("interact"):
					_pick_up(nc)
					prompt = ""
	else:
		# carrying — follow the player, slightly behind
		var c: Sprite = _carried["node"]
		# ride just below the leopard so YSort keeps it drawn in front
		c.position = player.position + Vector2(0, 5)
		if player.position.distance_to(DEN_POS) < DEN_RANGE:
			prompt = "[SPACE]  Feed the cub"
			if Input.is_action_just_pressed("interact"):
				_deliver()
				prompt = ""
		else:
			prompt = "Carrying prey — return to the den"

	hud.set_prompt(prompt)

func _nearest_carcass():
	var best = null
	var bd := INF
	for c in carcasses:
		var d: float = c["node"].position.distance_to(player.position)
		if d < bd:
			bd = d
			best = c
	return best

func _pick_up(c) -> void:
	_carried = c
	player.carrying = true

func _deliver() -> void:
	var c: Sprite = _carried["node"]
	carcasses.erase(_carried)
	c.queue_free()
	_carried = null
	player.carrying = false

	hunts += 1
	GameManager.hunts_completed = hunts
	cub_health = min(1.0, cub_health + CUB_FEED_RESTORE)

	if hunts % HUNTS_PER_STAGE == 0 and cub_stage < STAGES_TO_INDEPENDENT:
		cub_stage += 1
		GameManager.cub_stage = cub_stage
		_grow_cub()
	else:
		var left := HUNTS_PER_STAGE - (hunts % HUNTS_PER_STAGE)
		hud.toast("Fed. %d more to grow." % left, Palette.UI_GOOD)

func _grow_cub() -> void:
	cub_sprite.texture = Art.cub(cub_stage)
	# a quick pop of scale sells the growth beat without an animation asset
	var tw := Tween.new()
	add_child(tw)
	tw.interpolate_property(cub_sprite, "scale", Vector2(1.9, 1.9), Vector2.ONE,
		0.7, Tween.TRANS_BACK, Tween.EASE_OUT)
	tw.start()

	if cub_stage == 1:
		hud.toast("The cub is a juvenile now.", Palette.UI_GOOD)
	elif cub_stage >= STAGES_TO_INDEPENDENT:
		hud.toast("The cub is independent. It is time to disperse.", Palette.UI_GOOD)

# --- cub survival -----------------------------------------------------------

func _tick_cub(delta: float) -> void:
	if cub_health <= 0.0:
		return
	var drain := CUB_DRAIN_BASE
	if is_night:
		drain *= CUB_DRAIN_NIGHT_MULT
	if blizzard:
		drain *= CUB_DRAIN_BLIZZARD_MULT
	# the leopard's body heat: staying close halves the loss
	if player.position.distance_to(DEN_POS) < CUB_WARMTH_RADIUS:
		drain *= 0.45

	cub_health = max(0.0, cub_health - drain * delta)
	if cub_health <= 0.0:
		_cub_dies()

func _cub_dies() -> void:
	GameManager.cub_mortality = true
	hud.toast("The cub did not survive the winter.", Palette.ALERT)
	cub_sprite.modulate = Color(0.4, 0.4, 0.45, 0.85)
	# The run continues — the lineage goes on, but the epilogue will remember.
	_finish(true)

# --- hud + end --------------------------------------------------------------

func _update_hud() -> void:
	hud.set_time("ACT  " + GameManager.format_time(GameManager.ACT1_LIMIT - act_t))
	var phase := "NIGHT" if is_night else "DAYLIGHT"
	if blizzard:
		phase = "BLIZZARD"
	hud.set_day("DAY %d/%d  ·  %s" % [day, GameManager.ACT1_DAYS, phase])
	var left := TOTAL_HUNTS - hunts
	hud.set_objective("Hunts remaining: %d" % left)
	hud.stamina = player.stamina
	hud.cub_health = cub_health

func _finish(failed: bool) -> void:
	if _ended:
		return
	_ended = true
	if failed and hunts < TOTAL_HUNTS:
		GameManager.cub_mortality = true
	GameManager.days_survived = day
	player.input_locked = true
	yield(get_tree().create_timer(1.6), "timeout")
	GameManager.goto("act2")

# --- overlays ---------------------------------------------------------------

func _draw_scent() -> void:
	var c := _scent_layer
	if not scent_active:
		return
	var np = nearest_prey()
	if np == null:
		return
	# Dotted scent trail from the leopard to the nearest prey.
	var a: Vector2 = player.position
	var b: Vector2 = np["node"].position
	var steps := int(a.distance_to(b) / 14.0)
	var t := OS.get_ticks_msec() / 1000.0
	for i in range(steps + 1):
		var f := float(i) / max(steps, 1)
		var p := a.linear_interpolate(b, f)
		# perpendicular wobble so it reads as drifting scent, not a laser
		var perp := (b - a).normalized().rotated(PI * 0.5)
		p += perp * sin(f * 12.0 + t * 3.0) * 5.0
		var pulse := 0.35 + 0.65 * max(0.0, sin(f * 8.0 - t * 5.0))
		c.draw_circle(p, 2.0, Color(0.55, 1.0, 0.80, 0.20 + 0.5 * pulse))
	c.draw_circle(b, 12.0, Color(0.55, 1.0, 0.80, 0.16))
	c.draw_arc(b, 15.0, 0, TAU, 20, Color(0.7, 1.0, 0.9, 0.7), 1.0)

func _draw_weather() -> void:
	var c := _weather
	var n := night_strength()
	if n > 0.0:
		var tint := Palette.NIGHT_TINT
		c.draw_rect(Rect2(0, 0, 640, 360), Color(tint.r, tint.g, tint.b, tint.a * n))
	if blizzard:
		c.draw_rect(Rect2(0, 0, 640, 360), Color(0.85, 0.90, 0.96, 0.22))
	var flake_c := Palette.SNOW if n > 0.3 else Palette.SNOW_SHADOW
	for f in _flakes:
		var sz := 2 if blizzard else 1
		c.draw_rect(Rect2(f["p"].floor(), Vector2(sz, sz)), flake_c)

	# scent meter, bottom-left above stamina
	if scent_charge < 1.0 or scent_active:
		var r := Rect2(8, 340, 90, 4)
		c.draw_rect(Rect2(r.position - Vector2(1, 1), r.size + Vector2(2, 2)), Color(0, 0, 0, 0.7))
		c.draw_rect(r, Color(0.1, 0.25, 0.2, 0.85))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x * scent_charge, r.size.y)),
			Color(0.55, 1.0, 0.80, 0.9))
