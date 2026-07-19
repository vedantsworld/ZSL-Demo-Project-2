extends Node2D

# ---------------------------------------------------------------------------
# Title screen. Drawn procedurally: drifting snow over a pine ridge, with a
# leopard pacing the foreground.
# ---------------------------------------------------------------------------

const VW := 640
const VH := 360

var _t := 0.0
var _flakes := []
var _trees := []
var _leopard: Sprite
var _leopard_frames := []
var _lf_t := 0.0
var _lf_i := 0
var _blink := 0.0
var _font: Font

func _ready() -> void:
	GameManager.reset_run()
	_font = Art.default_font()
	VisualServer.set_default_clear_color(Palette.SNOW)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260717

	for i in range(90):
		_flakes.append({
			"p": Vector2(rng.randf_range(0, VW), rng.randf_range(0, VH)),
			"s": rng.randf_range(8.0, 26.0),
			"d": rng.randf_range(-8.0, 8.0),
			"r": rng.randf_range(0.6, 1.4),
		})

	# pine ridge silhouette
	for i in range(26):
		_trees.append({
			"x": rng.randf_range(-20, VW + 20),
			"y": rng.randf_range(196, 250),
			"h": rng.randf_range(30, 74),
			"dark": rng.randf() > 0.45,
		})
	_trees.sort_custom(self, "_by_y")

	_leopard_frames = Art.leopard_frames(1.0)
	_leopard = Sprite.new()
	_leopard.texture = _leopard_frames[0]
	_leopard.scale = Vector2(2.2, 2.2)
	_leopard.position = Vector2(VW * 0.5, 300)
	add_child(_leopard)

	set_process(true)

func _by_y(a, b) -> bool:
	return a["y"] < b["y"]

func _process(delta: float) -> void:
	_t += delta
	_blink += delta

	for f in _flakes:
		f["p"].y += f["s"] * delta
		f["p"].x += sin(_t * f["r"] + f["p"].y * 0.02) * f["d"] * delta
		if f["p"].y > VH:
			f["p"].y = -4
			f["p"].x = fmod(f["p"].x + 137.0, float(VW))

	_lf_t += delta
	if _lf_t > 0.18:
		_lf_t = 0.0
		_lf_i = (_lf_i + 1) % _leopard_frames.size()
		_leopard.texture = _leopard_frames[_lf_i]
	# slow pace across the snow, turning at the edges
	var span := 150.0
	var x := VW * 0.5 + sin(_t * 0.28) * span
	_leopard.flip_v = cos(_t * 0.28) < 0.0
	_leopard.rotation = 0.0 if cos(_t * 0.28) > 0.0 else PI
	_leopard.position.x = x

	update()

func _draw() -> void:
	# sky gradient — banded, not smooth, to stay in the lo-fi register
	for i in range(12):
		var f := float(i) / 11.0
		var c := Palette.ICE.linear_interpolate(Palette.SNOW, f)
		draw_rect(Rect2(0, i * 18, VW, 19), c)

	# distant ridge
	draw_rect(Rect2(0, 216, VW, VH - 216), Palette.SNOW)
	for i in range(0, VW, 4):
		var y := 216 + int(sin(i * 0.02) * 5.0)
		draw_rect(Rect2(i, y, 4, 4), Palette.SNOW_DEEP)

	for t in _trees:
		_draw_pine(Vector2(t["x"], t["y"]), t["h"], t["dark"])

	# ground shadow under the leopard
	draw_circle(Vector2(_leopard.position.x, 302), 14.0, Color(0, 0, 0, 0.10))

	for f in _flakes:
		draw_rect(Rect2(f["p"].floor(), Vector2(2, 2)), Palette.SNOW_DEEP)

	if _font == null:
		return
	_title(_font)

func _draw_pine(pos: Vector2, h: float, dark: bool) -> void:
	var body := Palette.PINE_DARK if dark else Palette.PINE
	var w := h * 0.5
	draw_rect(Rect2(pos.x - 1, pos.y - h * 0.10, 3, h * 0.24), Palette.BARK)
	for tier in range(3):
		var ty := pos.y - h + tier * (h * 0.28)
		var tw := w * (0.5 + tier * 0.25)
		var pts := PoolVector2Array([
			Vector2(pos.x, ty),
			Vector2(pos.x - tw * 0.5, ty + h * 0.34),
			Vector2(pos.x + tw * 0.5, ty + h * 0.34),
		])
		draw_polygon(pts, PoolColorArray([body, body, body]))

func _title(font: Font) -> void:
	var scrim := Rect2(0, 44, VW, 92)
	draw_rect(scrim, Color(0.06, 0.11, 0.19, 0.72))
	draw_rect(Rect2(0, 44, VW, 1), Color(1, 1, 1, 0.18))
	draw_rect(Rect2(0, 135, VW, 1), Color(1, 1, 1, 0.18))

	_ctext(font, "LINEAGE OF THE AMUR", 86, Palette.SNOW, 2.0)
	_ctext(font, "SANCTUARY RUN", 110, Palette.FUR_BASE, 1.4)
	_ctext(font, "Three winters. One lineage. One chance.", 130, Palette.ICE, 1.0)

	# light plate so the controls stay legible over the pine ridge
	draw_rect(Rect2(108, 212, VW - 216, 56), Color(0.96, 0.98, 1.0, 0.90))
	draw_rect(Rect2(108, 212, VW - 216, 1), Color(0.2, 0.3, 0.4, 0.30))

	if fmod(_blink, 1.2) < 0.75:
		_ctext(font, "PRESS  SPACE  TO  BEGIN", 334, Palette.ROSETTE, 1.0)

	var help := [
		"WASD / ARROWS   move",
		"SHIFT   sprint (drains stamina)",
		"Q   scent vision      SPACE / F   interact",
	]
	for i in range(help.size()):
		_ctext(font, help[i], 230 + i * 15, Color(0.16, 0.24, 0.34, 1.0), 1.0)

func _ctext(font: Font, s: String, y: float, c: Color, scale: float) -> void:
	var w := font.get_string_size(s).x * scale
	var pos := Vector2((VW - w) * 0.5, y)
	if scale == 1.0:
		draw_string(font, pos, s, c)
	else:
		# draw_string can't scale, so push a transform for the big type
		draw_set_transform(pos, 0.0, Vector2(scale, scale))
		draw_string(font, Vector2(1, 1), s, Color(1, 1, 1, 0.45))
		draw_string(font, Vector2.ZERO, s, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		GameManager.goto("act1")
