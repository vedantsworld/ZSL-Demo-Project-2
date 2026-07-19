extends Reference
class_name Art

# ---------------------------------------------------------------------------
# Every texture in the game is built here at runtime. No external assets.
#
# Sprites are authored facing RIGHT and rotated by the owning node, so one
# texture covers all 8 directions of top-down movement.
# ---------------------------------------------------------------------------

const TRANSPARENT = Color(0, 0, 0, 0)

# --- low-level pixel helpers ------------------------------------------------

static func new_image(w: int, h: int) -> Image:
	var img := Image.new()
	img.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(TRANSPARENT)
	return img

static func px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, c)

static func get_px(img: Image, x: int, y: int) -> Color:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return TRANSPARENT
	return img.get_pixel(x, y)

static func rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in range(y, y + h):
		for i in range(x, x + w):
			px(img, i, j, c)

static func ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var x0 := int(floor(cx - rx))
	var x1 := int(ceil(cx + rx))
	var y0 := int(floor(cy - ry))
	var y1 := int(ceil(cy + ry))
	for j in range(y0, y1 + 1):
		for i in range(x0, x1 + 1):
			var dx = (i + 0.5 - cx) / max(rx, 0.001)
			var dy = (j + 0.5 - cy) / max(ry, 0.001)
			if dx * dx + dy * dy <= 1.0:
				px(img, i, j, c)

static func circle(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	ellipse(img, cx, cy, r, r, c)

static func line(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	# Integer Bresenham — keeps diagonals crisp instead of anti-aliased.
	var dx = int(abs(x1 - x0))
	var dy = -int(abs(y1 - y0))
	var sx = 1 if x0 < x1 else -1
	var sy = 1 if y0 < y1 else -1
	var err = dx + dy
	while true:
		px(img, x0, y0, c)
		if x0 == x1 and y0 == y1:
			break
		var e2 = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

# Any transparent pixel touching a solid one becomes outline. This is what
# gives every sprite the same hand-drawn read without hand-placing outlines.
#
# The edge pixels are collected BEFORE any are written: writing during the
# scan would make each new outline pixel count as solid for its neighbours,
# and the outline would flood the whole image.
static func outline(img: Image, c: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var edge := []
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var nx := int(x + d.x)
				var ny := int(y + d.y)
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				if img.get_pixel(nx, ny).a > 0.0:
					edge.append(Vector2(x, y))
					break
	for p in edge:
		px(img, int(p.x), int(p.y), c)

static func to_texture(img: Image) -> ImageTexture:
	var t := ImageTexture.new()
	# FLAG_MIPMAPS/FILTER off: nearest-neighbour is the whole point.
	t.create_from_image(img, 0)
	return t

static func finish(img: Image) -> ImageTexture:
	img.unlock()
	return to_texture(img)

# ===========================================================================
#  PLAYER — Amur leopard, top-down, facing right
# ===========================================================================

# frame: 0..3 walk cycle (leg phase). grown: adult vs juvenile proportions.
static func leopard(frame: int, scale_body: float = 1.0) -> ImageTexture:
	var img := new_image(28, 18)
	img.lock()

	var cx := 12.0
	var cy := 9.0
	var rx := 6.5 * scale_body
	var ry := 4.0 * scale_body

	# tail — sweeps with the walk cycle so idle vs moving reads instantly
	var tail_phase := sin(frame * PI * 0.5) * 2.0
	var tx := int(cx - rx)
	var ty := int(cy)
	line(img, tx, ty, tx - 4, int(ty - 1 + tail_phase), Palette.FUR_BASE)
	line(img, tx - 4, int(ty - 1 + tail_phase), tx - 7, int(ty - 3 + tail_phase * 1.4), Palette.FUR_BASE)
	px(img, tx - 7, int(ty - 3 + tail_phase * 1.4), Palette.ROSETTE)

	# legs — two phases, offset front/back
	var lift_a := 1 if (frame == 1) else 0
	var lift_b := 1 if (frame == 3) else 0
	rect(img, int(cx - 4), int(cy + ry - 1) - lift_a, 2, 4 - lift_a, Palette.FUR_SHADOW)
	rect(img, int(cx + 3), int(cy + ry - 1) - lift_b, 2, 4 - lift_b, Palette.FUR_SHADOW)
	rect(img, int(cx - 4), int(cy - ry - 2) + lift_b, 2, 3, Palette.FUR_SHADOW)
	rect(img, int(cx + 3), int(cy - ry - 2) + lift_a, 2, 3, Palette.FUR_SHADOW)

	# body
	ellipse(img, cx, cy, rx, ry, Palette.FUR_BASE)
	ellipse(img, cx, cy - 1.0, rx * 0.8, ry * 0.5, Palette.FUR_LIGHT)

	# head
	var hx := cx + rx + 1.5
	circle(img, hx, cy, 3.4 * scale_body, Palette.FUR_BASE)
	circle(img, hx + 0.6, cy, 2.0 * scale_body, Palette.FUR_LIGHT)
	# ears
	px(img, int(hx - 1), int(cy - 3), Palette.FUR_SHADOW)
	px(img, int(hx - 1), int(cy + 3), Palette.FUR_SHADOW)
	px(img, int(hx - 2), int(cy - 4), Palette.ROSETTE)
	px(img, int(hx - 2), int(cy + 4), Palette.ROSETTE)
	# eyes + muzzle
	px(img, int(hx + 1), int(cy - 2), Palette.EYE)
	px(img, int(hx + 1), int(cy + 2), Palette.EYE)
	px(img, int(hx + 3), int(cy), Palette.EYE)

	# rosettes — fixed offsets, not random, so the coat is stable across frames
	var spots := [
		Vector2(-4, -2), Vector2(-1, -3), Vector2(2, -2), Vector2(5, -1),
		Vector2(-3, 1), Vector2(0, 2), Vector2(3, 1), Vector2(-5, 2),
		Vector2(1, -1), Vector2(4, 2)
	]
	for s in spots:
		var sx := int(cx + s.x * scale_body)
		var sy := int(cy + s.y * scale_body)
		if get_px(img, sx, sy).a > 0.0:
			px(img, sx, sy, Palette.ROSETTE)
			# broken ring = rosette, not a solid dot
			if get_px(img, sx + 1, sy).a > 0.0:
				px(img, sx + 1, sy, Palette.FUR_SHADOW)
			if get_px(img, sx, sy + 1).a > 0.0:
				px(img, sx, sy + 1, Palette.FUR_SHADOW)

	outline(img, Palette.OUTLINE)
	return finish(img)

static func leopard_frames(scale_body: float = 1.0) -> Array:
	var frames := []
	for i in range(4):
		frames.append(leopard(i, scale_body))
	return frames

# Cub — rounder, bigger head, no tail sweep. stage: 0 newborn, 1 juvenile, 2 independent
static func cub(stage: int) -> ImageTexture:
	var sizes := [10, 14, 20]
	var size: int = sizes[int(clamp(stage, 0, 2))]
	var img := new_image(size + 6, size)
	img.lock()
	var cx := (size + 6) * 0.5
	var cy := size * 0.5
	var body_r := size * 0.26
	ellipse(img, cx - 1, cy, body_r * 1.5, body_r, Palette.FUR_BASE)
	ellipse(img, cx - 1, cy - 0.5, body_r, body_r * 0.5, Palette.FUR_LIGHT)
	# head is oversized for young stages — reads as "cub" at a glance
	var head_r := body_r * (1.15 if stage == 0 else (0.95 if stage == 1 else 0.8))
	circle(img, cx + body_r * 1.5, cy, head_r, Palette.FUR_BASE)
	px(img, int(cx + body_r * 1.5 + 1), int(cy - 1), Palette.EYE)
	px(img, int(cx + body_r * 1.5 + 1), int(cy + 1), Palette.EYE)
	for s in [Vector2(-2, -1), Vector2(0, 1), Vector2(1, -1)]:
		var sx := int(cx + s.x)
		var sy := int(cy + s.y)
		if get_px(img, sx, sy).a > 0.0:
			px(img, sx, sy, Palette.ROSETTE)
	outline(img, Palette.OUTLINE)
	return finish(img)

# ===========================================================================
#  PREY
# ===========================================================================

static func hare(frame: int) -> ImageTexture:
	var img := new_image(14, 12)
	img.lock()
	var hop := 1 if frame % 2 == 1 else 0
	ellipse(img, 6.0, 7.0 - hop, 3.5, 2.5, Palette.HARE)
	ellipse(img, 6.0, 6.5 - hop, 2.5, 1.5, Palette.HARE)
	circle(img, 9.5, 6.0 - hop, 2.0, Palette.HARE)
	# ears
	line(img, 9, int(4 - hop), 8, int(1 - hop), Palette.HARE)
	line(img, 10, int(4 - hop), 10, int(1 - hop), Palette.HARE)
	px(img, 11, int(6 - hop), Palette.EYE)
	# hind legs
	rect(img, 3, int(9 - hop), 2, 2, Palette.HARE_SHADE)
	px(img, 2, int(8 - hop), Palette.HARE_SHADE)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func deer(frame: int) -> ImageTexture:
	var img := new_image(24, 20)
	img.lock()
	var step := 1 if frame % 2 == 1 else 0
	# legs
	rect(img, 6, 12, 2, 5 - step, Palette.DEER)
	rect(img, 15, 12, 2, 4 + step, Palette.DEER)
	rect(img, 9, 12, 2, 4 + step, Palette.DEER)
	rect(img, 13, 12, 2, 5 - step, Palette.DEER)
	# body
	ellipse(img, 11.0, 9.0, 6.0, 3.5, Palette.DEER)
	ellipse(img, 11.0, 8.0, 4.5, 2.0, Palette.DEER_LIGHT)
	# neck + head
	line(img, 16, 8, 18, 5, Palette.DEER)
	line(img, 17, 8, 19, 5, Palette.DEER)
	ellipse(img, 19.5, 4.0, 2.0, 1.5, Palette.DEER)
	px(img, 21, 4, Palette.EYE)
	# antlers
	line(img, 19, 3, 18, 0, Palette.BARK)
	line(img, 20, 3, 22, 0, Palette.BARK)
	px(img, 17, 1, Palette.BARK)
	px(img, 23, 1, Palette.BARK)
	# tail
	px(img, 5, 7, Palette.DEER_LIGHT)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func carcass(kind: int) -> ImageTexture:
	# kind 0 = hare, 1 = deer. Limp, flattened silhouette.
	var img := new_image(20, 12)
	img.lock()
	var body := Palette.HARE if kind == 0 else Palette.DEER
	var w := 4.5 if kind == 0 else 7.0
	ellipse(img, 10.0, 7.0, w, 2.5, body)
	line(img, int(10 - w), 7, int(10 - w - 3), 9, body)
	# legs splayed
	px(img, 8, 4, body)
	px(img, 12, 4, body)
	px(img, 7, 3, body)
	px(img, 13, 3, body)
	rect(img, 9, 9, 3, 1, Palette.BLOOD)
	outline(img, Palette.OUTLINE)
	return finish(img)

# ===========================================================================
#  ENVIRONMENT
# ===========================================================================

static func pine_tree(size: int, dark: bool) -> ImageTexture:
	var w := size
	var h := int(size * 1.6)
	var img := new_image(w, h)
	img.lock()
	var trunk_w := max(2, int(w * 0.16))
	rect(img, int(w * 0.5 - trunk_w * 0.5), int(h * 0.82), trunk_w, int(h * 0.18), Palette.BARK)
	var body := Palette.PINE_DARK if dark else Palette.PINE
	var lit := Palette.PINE if dark else Palette.PINE_LIGHT
	# three stacked tiers, widening downward into a proper conifer
	for tier in range(3):
		var ty := h * (0.04 + tier * 0.26)
		var tw := w * (0.48 + tier * 0.26)
		var th := h * 0.34
		for j in range(int(th)):
			var frac := float(j) / max(th, 1.0)
			var half := tw * 0.5 * frac
			var y := int(ty + j)
			for i in range(int(-half), int(half) + 1):
				var x := int(w * 0.5 + i)
				px(img, x, y, lit if i < -half * 0.35 else body)
	# snow caps
	for tier in range(3):
		var ty := int(h * (0.04 + tier * 0.26)) + 1
		px(img, int(w * 0.5), ty, Palette.SNOW)
		px(img, int(w * 0.5) - 1, ty + 1, Palette.SNOW)
		px(img, int(w * 0.5) + 1, ty + 1, Palette.SNOW)
	return finish(img)

static func den() -> ImageTexture:
	var img := new_image(56, 40)
	img.lock()
	# rock outcrop with a dark mouth
	ellipse(img, 28.0, 26.0, 24.0, 13.0, Palette.DEN_ROCK)
	ellipse(img, 24.0, 22.0, 16.0, 8.0, Palette.DEN_ROCK.lightened(0.12))
	ellipse(img, 28.0, 30.0, 10.0, 7.0, Palette.DEN_DARK)
	ellipse(img, 28.0, 32.0, 7.0, 4.5, Color("14181d"))
	# snow on top
	for x in range(6, 50):
		var yy := 15 + int(sin(x * 0.35) * 1.5)
		px(img, x, yy, Palette.SNOW)
		px(img, x, yy + 1, Palette.SNOW_DEEP)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func rock(size: int) -> ImageTexture:
	var img := new_image(size, size)
	img.lock()
	ellipse(img, size * 0.5, size * 0.55, size * 0.45, size * 0.35, Palette.DEN_ROCK)
	ellipse(img, size * 0.42, size * 0.45, size * 0.28, size * 0.2, Palette.DEN_ROCK.lightened(0.18))
	outline(img, Palette.OUTLINE)
	return finish(img)

# A cut stump — the visual receipt of the logging zones.
static func stump(size: int) -> ImageTexture:
	var img := new_image(size, size)
	img.lock()
	var c := size * 0.5
	ellipse(img, c, c + 1, size * 0.42, size * 0.30, Palette.BARK)
	ellipse(img, c, c, size * 0.40, size * 0.28, Palette.MUD_LIGHT)
	ellipse(img, c, c, size * 0.26, size * 0.18, Palette.BARK.lightened(0.22))
	ellipse(img, c, c, size * 0.10, size * 0.07, Palette.MUD_LIGHT)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func grass_tuft(w: int, h: int) -> ImageTexture:
	var img := new_image(w, h)
	img.lock()
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 7919 + h * 104729  # deterministic per size
	for i in range(int(w * 1.4)):
		var bx := rng.randi_range(1, w - 2)
		var bh := rng.randi_range(int(h * 0.45), h - 1)
		var lean := rng.randi_range(-1, 1)
		for j in range(bh):
			var y := h - 1 - j
			var x := bx + int(round(lean * (float(j) / max(bh, 1)) * 2.0))
			px(img, x, y, Palette.GRASS_TIP if j > bh * 0.7 else Palette.GRASS_TALL)
	return finish(img)

# ===========================================================================
#  ACT 2 — industrial
# ===========================================================================

static func car(color_index: int, length: int = 34) -> ImageTexture:
	var img := new_image(length, 18)
	img.lock()
	var body: Color = Palette.CAR_COLORS[color_index % Palette.CAR_COLORS.size()]
	rect(img, 2, 3, length - 4, 12, body)
	rect(img, 0, 5, 2, 8, body.darkened(0.25))
	rect(img, length - 2, 5, 2, 8, body.darkened(0.25))
	# cabin glass
	rect(img, int(length * 0.32), 5, int(length * 0.34), 8, Color("2c3a4a"))
	# roof highlight
	rect(img, 4, 4, length - 8, 1, body.lightened(0.35))
	# headlights point right (rotated by the node to match travel direction)
	rect(img, length - 3, 4, 2, 2, Color("fff2b0"))
	rect(img, length - 3, 12, 2, 2, Color("fff2b0"))
	rect(img, 1, 4, 1, 2, Color("d94f3d"))
	rect(img, 1, 12, 1, 2, Color("d94f3d"))
	# wheels
	rect(img, 5, 1, 4, 2, Color("1a1d22"))
	rect(img, 5, 15, 4, 2, Color("1a1d22"))
	rect(img, length - 9, 1, 4, 2, Color("1a1d22"))
	rect(img, length - 9, 15, 4, 2, Color("1a1d22"))
	outline(img, Palette.OUTLINE)
	return finish(img)

static func blade() -> ImageTexture:
	var img := new_image(40, 40)
	img.lock()
	circle(img, 20.0, 20.0, 18.0, Palette.STEEL_DARK)
	circle(img, 20.0, 20.0, 15.0, Palette.STEEL)
	# teeth
	for i in range(12):
		var a := i * TAU / 12.0
		var x := int(20 + cos(a) * 17)
		var y := int(20 + sin(a) * 17)
		px(img, x, y, Palette.CAUTION)
		px(img, int(20 + cos(a) * 16), int(20 + sin(a) * 16), Palette.CAUTION)
	circle(img, 20.0, 20.0, 4.0, Palette.RUST)
	circle(img, 20.0, 20.0, 2.0, Palette.STEEL_DARK)
	# spokes so rotation is legible
	for i in range(4):
		var a := i * TAU / 4.0
		line(img, 20, 20, int(20 + cos(a) * 14), int(20 + sin(a) * 14), Palette.STEEL_DARK)
	return finish(img)

static func log_pile(w: int, h: int) -> ImageTexture:
	var img := new_image(w, h)
	img.lock()
	rect(img, 0, 0, w, h, Palette.MUD)
	var rows := int(h / 6)
	for r in range(rows):
		for c in range(int(w / 8)):
			var x := c * 8 + (4 if r % 2 == 1 else 0)
			var y := r * 6
			ellipse(img, x + 4.0, y + 3.0, 3.5, 2.5, Palette.BARK)
			ellipse(img, x + 4.0, y + 3.0, 2.0, 1.4, Palette.MUD_LIGHT)
	return finish(img)

static func fallen_tree(length: int) -> ImageTexture:
	var img := new_image(length, 12)
	img.lock()
	rect(img, 0, 3, length, 6, Palette.BARK)
	rect(img, 0, 3, length, 2, Palette.MUD_LIGHT)
	ellipse(img, 2.0, 6.0, 2.0, 3.0, Palette.MUD_LIGHT)
	for i in range(0, length, 7):
		px(img, i, 6, Palette.MUD)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func human(alerted: bool) -> ImageTexture:
	# Top-down human: shoulders + head, facing right.
	var img := new_image(16, 14)
	img.lock()
	var coat := Palette.ALERT_DIM if alerted else Palette.HUMAN_COAT
	ellipse(img, 7.0, 7.0, 4.0, 4.5, coat)
	circle(img, 8.5, 7.0, 2.6, Palette.HUMAN_SKIN)
	# cap brim points the facing direction
	rect(img, 10, 5, 3, 4, coat.darkened(0.3))
	# arms / held object
	px(img, 11, 4, Palette.STEEL_DARK)
	px(img, 12, 4, Palette.STEEL_DARK)
	outline(img, Palette.OUTLINE)
	return finish(img)

static func fence_post() -> ImageTexture:
	var img := new_image(6, 22)
	img.lock()
	rect(img, 2, 0, 2, 22, Palette.STEEL_DARK)
	rect(img, 0, 4, 6, 1, Palette.WIRE)
	rect(img, 0, 11, 6, 1, Palette.WIRE)
	rect(img, 0, 18, 6, 1, Palette.WIRE)
	return finish(img)

# ===========================================================================
#  ACT 3 — traps, water
# ===========================================================================

static func wire_trap(revealed: bool) -> ImageTexture:
	var img := new_image(22, 22)
	img.lock()
	var c := Palette.TRAP_HOT if revealed else Palette.WIRE.darkened(0.45)
	# snare loop
	for i in range(24):
		var a := i * TAU / 24.0
		px(img, int(11 + cos(a) * 8), int(11 + sin(a) * 8), c)
		px(img, int(11 + cos(a) * 7.2), int(11 + sin(a) * 7.2), c.darkened(0.2))
	# anchor line
	line(img, 11, 19, 11, 21, c)
	# stakes
	px(img, 10, 21, Palette.BARK)
	px(img, 12, 21, Palette.BARK)
	return finish(img)

static func spotlight_gradient(radius: int) -> ImageTexture:
	# Soft radial falloff for spotlight pools — built as real pixels, no shader.
	var d := radius * 2
	var img := new_image(d, d)
	img.lock()
	for y in range(d):
		for x in range(d):
			var dist := Vector2(x - radius, y - radius).length() / float(radius)
			if dist <= 1.0:
				var a := (1.0 - dist)
				a = a * a * 0.55
				img.set_pixel(x, y, Color(1.0, 0.96, 0.72, a))
	return finish(img)

static func water_tile(w: int, h: int, phase: int) -> ImageTexture:
	var img := new_image(w, h)
	img.lock()
	rect(img, 0, 0, w, h, Palette.RIVER_DARK)
	for y in range(h):
		for x in range(w):
			var v := sin((x * 0.25) + (y * 0.13) + phase * 0.8)
			if v > 0.72:
				px(img, x, y, Palette.RIVER_ICE)
			elif v > 0.45:
				px(img, x, y, Palette.RIVER_DARK.lightened(0.18))
	return finish(img)

# ===========================================================================
#  MISC
# ===========================================================================

static func scent_dot() -> ImageTexture:
	var img := new_image(5, 5)
	img.lock()
	circle(img, 2.0, 2.0, 2.0, Color(0.55, 0.95, 0.75, 0.55))
	circle(img, 2.0, 2.0, 1.0, Color(0.80, 1.0, 0.90, 0.95))
	return finish(img)

static func snowflake() -> ImageTexture:
	var img := new_image(3, 3)
	img.lock()
	px(img, 1, 1, Palette.SNOW)
	px(img, 0, 1, Palette.SNOW_DEEP)
	px(img, 2, 1, Palette.SNOW_DEEP)
	px(img, 1, 0, Palette.SNOW_DEEP)
	px(img, 1, 2, Palette.SNOW_DEEP)
	return finish(img)

static func petal() -> ImageTexture:
	var img := new_image(4, 4)
	img.lock()
	ellipse(img, 2.0, 2.0, 1.8, 1.2, Palette.BLOSSOM)
	px(img, 1, 1, Palette.BLOSSOM_LT)
	return finish(img)

static func solid(w: int, h: int, c: Color) -> ImageTexture:
	var img := new_image(w, h)
	img.lock()
	rect(img, 0, 0, w, h, c)
	return finish(img)

# A 1x1 white texture — tint + scale it for cheap solid quads.
static func white_pixel() -> ImageTexture:
	return solid(1, 1, Color(1, 1, 1, 1))

# Node2D has no theme lookup, so borrow the default Label font for _draw()
# based screens (menu, epilogue).
static func default_font() -> Font:
	var l := Label.new()
	var f: Font = l.get_font("font")
	l.free()
	return f
