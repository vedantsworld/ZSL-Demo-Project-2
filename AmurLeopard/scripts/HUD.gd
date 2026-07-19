extends CanvasLayer

# ---------------------------------------------------------------------------
# Minimal pixel-art HUD shared by all three acts.
#   top-left  : act name + objective
#   top-right : timer / in-game day
#   bottom    : alert meter + stamina + contextual prompt
# ---------------------------------------------------------------------------

var _panel: Control
var _act_label: Label
var _obj_label: Label
var _time_label: Label
var _day_label: Label
var _prompt_label: Label
var _toast_label: Label

var alert: float = 0.0                      # 0..1 stealth detection
var stamina: float = 1.0
var show_stamina: bool = true
var show_alert: bool = true
var cub_health: float = -1.0                # <0 hides the cub bar

var _toast_t: float = 0.0
var _pulse: float = 0.0

const VW := 640
const VH := 360

func _ready() -> void:
	layer = 10
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_WIDE)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.connect("draw", self, "_on_panel_draw")
	add_child(_panel)

	_act_label = _mk_label(Vector2(8, 5), Palette.UI_TEXT, 0)
	_obj_label = _mk_label(Vector2(8, 22), Palette.UI_WARN, 0)
	_time_label = _mk_label(Vector2(VW - 8, 5), Palette.UI_TEXT, 1)
	_day_label = _mk_label(Vector2(VW - 8, 22), Palette.UI_DIM, 1)
	_prompt_label = _mk_label(Vector2(VW * 0.5, VH - 42), Palette.UI_TEXT, 2)
	_toast_label = _mk_label(Vector2(VW * 0.5, VH * 0.36), Palette.UI_GOOD, 2)
	_toast_label.modulate.a = 0.0
	set_process(true)

func _mk_label(pos: Vector2, color: Color, align: int) -> Label:
	var l := Label.new()
	l.rect_position = pos
	l.add_color_override("font_color", color)
	l.add_color_override("font_color_shadow", Color(0, 0, 0, 0.85))
	l.add_constant_override("shadow_offset_x", 1)
	l.add_constant_override("shadow_offset_y", 1)
	if align == 1:      # right-aligned: anchor the box to the right edge
		l.rect_position.x = pos.x - 220
		l.rect_size = Vector2(220, 16)
		l.align = Label.ALIGN_RIGHT
	elif align == 2:    # centred
		l.rect_position.x = pos.x - 200
		l.rect_size = Vector2(400, 16)
		l.align = Label.ALIGN_CENTER
	_panel_add(l)
	return l

func _panel_add(n: Node) -> void:
	# _panel may not exist yet during early construction
	if _panel:
		_panel.add_child(n)
	else:
		add_child(n)

func _process(delta: float) -> void:
	_pulse += delta
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_label.modulate.a = clamp(_toast_t, 0.0, 1.0)
		_toast_label.rect_position.y -= delta * 6.0
	_panel.update()

# --- public API -------------------------------------------------------------

func set_act(text: String) -> void:
	_act_label.text = text

func set_objective(text: String) -> void:
	_obj_label.text = text

func set_time(text: String) -> void:
	_time_label.text = text

func set_day(text: String) -> void:
	_day_label.text = text

func set_prompt(text: String) -> void:
	_prompt_label.text = text

func set_alert(v: float) -> void:
	alert = clamp(v, 0.0, 1.0)

func toast(text: String, color: Color = Palette.UI_GOOD) -> void:
	_toast_label.text = text
	_toast_label.add_color_override("font_color", color)
	_toast_label.rect_position.y = VH * 0.36
	_toast_t = 2.4

# --- drawing ----------------------------------------------------------------

func _on_panel_draw() -> void:
	var c := _panel
	# scrims so text stays readable over snow and over asphalt alike
	c.draw_rect(Rect2(0, 0, VW, 38), Palette.UI_PANEL)
	c.draw_rect(Rect2(0, 38, VW, 1), Color(1, 1, 1, 0.10))
	c.draw_rect(Rect2(0, VH - 32, VW, 32), Palette.UI_PANEL)
	c.draw_rect(Rect2(0, VH - 32, VW, 1), Color(1, 1, 1, 0.10))

	var bar_w := 150.0
	var bx := (VW - bar_w) * 0.5
	var by := VH - 24.0

	if show_alert:
		# empty track must read as EMPTY — a dim red track looked like a full meter
		_draw_bar(c, Rect2(bx, by, bar_w, 7), alert,
			Palette.ALERT, Color(0.14, 0.10, 0.10, 0.9), "DETECTION")
		if alert >= 1.0:
			# hard flash when fully spotted
			var a: float = 0.35 + 0.25 * sin(_pulse * 18.0)
			c.draw_rect(Rect2(0, 0, VW, VH), Color(0.88, 0.20, 0.16, a * 0.28))

	if show_stamina:
		_draw_bar(c, Rect2(8, VH - 16, 90, 5), stamina,
			Palette.UI_GOOD, Color(0.1, 0.2, 0.14, 0.8), "STAMINA")

	if cub_health >= 0.0:
		var col := Palette.UI_GOOD
		if cub_health < 0.5:
			col = Palette.UI_WARN
		if cub_health < 0.25:
			# heartbeat pulse when the cub is critical
			col = Palette.ALERT.lightened(0.2 * (0.5 + 0.5 * sin(_pulse * 10.0)))
		_draw_bar(c, Rect2(VW - 98, VH - 16, 90, 5), cub_health,
			col, Color(0.15, 0.1, 0.1, 0.8), "CUB")

func _draw_bar(c: Control, r: Rect2, v: float, fill: Color, bg: Color, label: String) -> void:
	c.draw_rect(Rect2(r.position - Vector2(1, 1), r.size + Vector2(2, 2)), Color(0, 0, 0, 0.75))
	c.draw_rect(r, bg)
	var f := Rect2(r.position, Vector2(r.size.x * clamp(v, 0.0, 1.0), r.size.y))
	if f.size.x > 0.0:
		c.draw_rect(f, fill)
		c.draw_rect(Rect2(f.position, Vector2(f.size.x, 1)), fill.lightened(0.35))
	var font := _prompt_label.get_font("font")
	if font:
		c.draw_string(font, r.position + Vector2(0, -3), label, Color(1, 1, 1, 0.55))
