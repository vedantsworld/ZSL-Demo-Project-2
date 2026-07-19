extends Node2D

# ===========================================================================
#  EPILOGUE — THE SPRING TRANSITION + DYNAMIC POPULATION SCREEN
#
#  Final_Population = 40
#                   + (30 * (1 if not cub_mortality else 0))
#                   + (traps_destroyed * 5)
#                   + Remaining_Time_Bonus
# ===========================================================================

const VW := 640
const VH := 360

enum { PHASE_BLOOM, PHASE_TALLY, PHASE_VERDICT }

var _phase := PHASE_BLOOM
var _t := 0.0
var _bloom := 0.0            # 0..1 winter -> spring wipe
var _petals := []
var _trees := []
var _font: Font
var _leo_pos := Vector2(-40, 300)
var _leo_tex: ImageTexture
var _leopard_frames := []
var _lf_t := 0.0
var _lf_i := 0

# tally rows revealed one at a time
var _rows := []
var _shown_rows := 0
var _row_t := 0.0
var _counter := 0            # animated population number
var _final := 0
var _victory := false
var _blink := 0.0

func _ready() -> void:
	GameManager.current_act = 4
	GameManager.stop_clock()
	_font = Art.default_font()
	VisualServer.set_default_clear_color(Palette.SPRING_SKY)

	_final = GameManager.final_population()
	_victory = _final >= GameManager.VICTORY_THRESHOLD

	var survival := 30 * (1 if not GameManager.cub_mortality else 0)
	var survival_label := "Lineage survived to independence"
	if GameManager.cub_mortality:
		survival_label = "Lineage broken — cub lost"
	var trap_label := "Snares destroyed  (%d x 5)" % GameManager.traps_destroyed
	var time_label := "Time bonus  (%s elapsed)" % GameManager.format_time(GameManager.time_elapsed)
	_rows = [
		["Baseline population", 40],
		[survival_label, survival],
		[trap_label, GameManager.traps_destroyed * 5],
		[time_label, GameManager.remaining_time_bonus()],
	]

	var rng := RandomNumberGenerator.new()
	rng.seed = 606
	for i in range(70):
		_petals.append({
			"p": Vector2(rng.randf_range(0, VW), rng.randf_range(-VH, VH)),
			"s": rng.randf_range(12.0, 34.0),
			"d": rng.randf_range(-16.0, 6.0),
			"r": rng.randf_range(0.5, 1.6),
		})
	for i in range(22):
		_trees.append({
			"x": rng.randf_range(-10, VW + 10),
			"y": rng.randf_range(214, 258),
			"h": rng.randf_range(28, 66),
			"blossom": rng.randf() > 0.5,
		})
	_trees.sort_custom(self, "_by_y")

	# Drawn inside _draw_world rather than as a child Sprite: children render
	# on top of this node's _draw, which would put the leopard over the panels.
	_leopard_frames = Art.leopard_frames(1.1)
	_leo_tex = _leopard_frames[0]

	set_process(true)

func _by_y(a, b) -> bool:
	return a["y"] < b["y"]

func _process(delta: float) -> void:
	_t += delta
	_blink += delta

	# The spring wipe: winter palette is cleared, not cross-faded.
	_bloom = min(1.0, _bloom + delta * 0.55)

	for p in _petals:
		p["p"].y += p["s"] * delta
		p["p"].x += sin(_t * p["r"] + p["p"].y * 0.02) * 14.0 * delta + p["d"] * delta
		if p["p"].y > VH + 6:
			p["p"].y = -6
			p["p"].x = fmod(p["p"].x + 211.0, float(VW))

	# the leopard walks in and settles at centre
	_lf_t += delta
	if _lf_t > 0.15:
		_lf_t = 0.0
		_lf_i = (_lf_i + 1) % _leopard_frames.size()
	var walk_end := 200.0
	if _leo_pos.x < walk_end:
		_leo_pos.x += 52.0 * delta
		_leo_tex = _leopard_frames[_lf_i]
	else:
		_leo_tex = _leopard_frames[0]

	match _phase:
		PHASE_BLOOM:
			if _t > 2.6:
				_phase = PHASE_TALLY
				_row_t = 0.0
		PHASE_TALLY:
			_row_t += delta
			if _shown_rows < _rows.size() and _row_t > 0.85:
				_row_t = 0.0
				_shown_rows += 1
			elif _shown_rows >= _rows.size():
				# tick the counter up to the final number
				if _counter < _final:
					_counter = min(_final, _counter + max(1, int(_final * delta * 0.9)))
				elif _row_t > 1.0:
					_phase = PHASE_VERDICT
		PHASE_VERDICT:
			pass

	update()

func _draw() -> void:
	_draw_world()
	if _font == null:
		return
	match _phase:
		PHASE_BLOOM:
			_draw_bloom_text()
		PHASE_TALLY:
			_draw_tally()
		PHASE_VERDICT:
			_draw_tally()
			_draw_verdict()

func _draw_world() -> void:
	# sky
	for i in range(12):
		var f := float(i) / 11.0
		var winter: Color = Palette.ICE.linear_interpolate(Palette.SNOW, f)
		var spring: Color = Palette.SPRING_SKY.linear_interpolate(Color("eaf8ee"), f)
		draw_rect(Rect2(0, i * 18, VW, 19), winter.linear_interpolate(spring, _bloom))

	# ground
	var g: Color = Palette.SNOW.linear_interpolate(Palette.SPRING_GRND, _bloom)
	draw_rect(Rect2(0, 216, VW, VH - 216), g)
	for i in range(0, VW, 3):
		var y := 216 + int(sin(i * 0.05) * 4.0)
		draw_rect(Rect2(i, y, 3, 4),
			Palette.SNOW_DEEP.linear_interpolate(Palette.SPRING_LIT, _bloom))

	for t in _trees:
		_draw_tree(t)

	# shadow + leopard + petals
	draw_circle(Vector2(_leo_pos.x, 312), 13.0, Color(0, 0, 0, 0.10 * _bloom))
	var lsz := _leo_tex.get_size() * 2.0
	draw_texture_rect(_leo_tex, Rect2(_leo_pos - lsz * 0.5, lsz), false)
	for p in _petals:
		draw_rect(Rect2(p["p"].floor(), Vector2(2, 2)),
			Palette.BLOSSOM if int(p["p"].x) % 3 != 0 else Palette.BLOSSOM_LT)

func _draw_tree(t: Dictionary) -> void:
	var h: float = t["h"]
	var x: float = t["x"]
	var y: float = t["y"]
	draw_rect(Rect2(x - 1, y, 3, h * 0.24), Palette.BARK)
	var winter_c: Color = Palette.PINE_DARK
	var spring_c: Color = Palette.BLOSSOM if t["blossom"] else Palette.SPRING_MID
	var c: Color = winter_c.linear_interpolate(spring_c, _bloom)
	for tier in range(3):
		var ty := y - h + tier * (h * 0.28)
		var tw := h * 0.5 * (0.5 + tier * 0.25)
		if t["blossom"] and _bloom > 0.4:
			# blossom trees go round rather than conical as spring lands
			draw_circle(Vector2(x, ty + h * 0.2), tw * 0.5, c)
		else:
			var pts := PoolVector2Array([
				Vector2(x, ty),
				Vector2(x - tw * 0.5, ty + h * 0.34),
				Vector2(x + tw * 0.5, ty + h * 0.34),
			])
			draw_polygon(pts, PoolColorArray([c, c, c]))

# --- text -------------------------------------------------------------------

func _draw_bloom_text() -> void:
	if _bloom < 0.55:
		return
	var a: float = clamp((_bloom - 0.55) / 0.45, 0.0, 1.0)
	_ctext("SPRING", 70, Color(0.13, 0.30, 0.18, a), 2.2)
	_ctext("The lineage reaches the reserve.", 112, Color(0.16, 0.32, 0.22, a), 1.0)

func _draw_tally() -> void:
	var panel := Rect2(96, 40, VW - 192, 150)
	draw_rect(panel, Color(0.05, 0.14, 0.09, 0.72))
	draw_rect(Rect2(panel.position, Vector2(panel.size.x, 1)), Color(1, 1, 1, 0.25))
	_ctext("AMUR LEOPARD POPULATION", 48, Palette.UI_TEXT, 1.0)

	for i in range(_shown_rows):
		var row: Array = _rows[i]
		var y := 72 + i * 17
		var val: int = row[1]
		draw_string(_font, Vector2(panel.position.x + 12, y), row[0],
			Palette.UI_TEXT if val > 0 else Color(0.85, 0.55, 0.5, 1.0))
		var vs := ("+%d" % val) if val > 0 else "%d" % val
		var w := _font.get_string_size(vs).x
		draw_string(_font, Vector2(panel.end.x - 12 - w, y), vs,
			Palette.UI_GOOD if val > 0 else Palette.ALERT)

	if _shown_rows >= _rows.size():
		draw_rect(Rect2(panel.position.x + 12, 148, panel.size.x - 24, 1), Color(1, 1, 1, 0.3))
		var big := "%d" % _counter
		var col: Color = Palette.UI_GOOD if _counter >= GameManager.VICTORY_THRESHOLD else Palette.UI_WARN
		_ctext(big, 156, col, 2.0)
		var thresh := "TARGET  %d" % GameManager.VICTORY_THRESHOLD
		draw_string(_font, Vector2(panel.position.x + 12, 178), thresh, Palette.UI_DIM)

func _draw_verdict() -> void:
	var box := Rect2(40, 200, VW - 80, 108)
	draw_rect(box, Color(0.04, 0.12, 0.08, 0.82))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), Color(1, 1, 1, 0.25))

	if _victory:
		_ctext("SPECIES DELISTED", 210, Palette.UI_GOOD, 1.6)
		var lines := [
			"Your lineage successfully established a self-sustaining",
			"population of %d leopards, moving the species off the" % _final,
			"Critically Endangered list.",
		]
		for i in range(lines.size()):
			_ctext(lines[i], 244 + i * 15, Palette.UI_TEXT, 1.0)
	else:
		_ctext("THE LINE HOLDS — BARELY", 210, Palette.UI_WARN, 1.4)
		var lines2 := [
			"%d leopards remain. The lineage survives inside the reserve," % _final,
			"but the population is still Critically Endangered.",
			_hint(),
		]
		for i in range(lines2.size()):
			_ctext(lines2[i], 244 + i * 15,
				Palette.UI_TEXT if i < 2 else Palette.UI_DIM, 1.0)

	if fmod(_blink, 1.4) < 0.9:
		_ctext("[SPACE]  Run the lineage again", 330, Color(0.10, 0.24, 0.15, 1.0), 1.0)

func _hint() -> String:
	# Point at the single biggest thing they left on the table.
	if GameManager.cub_mortality:
		return "The cub's death cost 30. Feed it before the winter turns."
	var missed := (14 - GameManager.traps_destroyed) * 5
	if missed >= GameManager.remaining_time_bonus():
		return "%d snares left armed — that was %d population." % [
			14 - GameManager.traps_destroyed, missed]
	return "A faster crossing would have carried more of the population."

func _ctext(s: String, y: float, c: Color, scale: float) -> void:
	var w := _font.get_string_size(s).x * scale
	var pos := Vector2((VW - w) * 0.5, y)
	if scale == 1.0:
		draw_string(_font, pos, s, c)
	else:
		draw_set_transform(pos, 0.0, Vector2(scale, scale))
		draw_string(_font, Vector2(1, 1), s, Color(0, 0, 0, 0.35 * c.a))
		draw_string(_font, Vector2.ZERO, s, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _unhandled_input(event: InputEvent) -> void:
	if _phase != PHASE_VERDICT:
		# let players skip the tally animation
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			_shown_rows = _rows.size()
			_counter = _final
			_phase = PHASE_VERDICT
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		GameManager.reset_run()
		GameManager.goto("menu")
