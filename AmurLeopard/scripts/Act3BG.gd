extends Node2D

# ---------------------------------------------------------------------------
# Act 3 ground: dark border earth, a frozen river band, and the first hint of
# the sanctuary's green at the very top of the map.
# ---------------------------------------------------------------------------

var _size := Vector2.ZERO
var _y0 := 0.0
var _y1 := 0.0
var _scatter := []
var _ice := []

func setup(world_size: Vector2, river_y0: float, river_y1: float) -> void:
	_size = world_size
	_y0 = river_y0
	_y1 = river_y1
	z_index = -1000
	z_as_relative = false

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	for i in range(1500):
		var p := Vector2(rng.randf_range(0, _size.x), rng.randf_range(_y1, _size.y))
		_scatter.append({
			"p": p.floor(),
			"c": Palette.NIGHT_MID.lightened(rng.randf_range(0.02, 0.16)),
			"s": rng.randi_range(1, 2),
		})

	# cracked ice plates on the river
	for i in range(70):
		_ice.append({
			"p": Vector2(rng.randf_range(0, _size.x), rng.randf_range(_y0, _y1)),
			"r": rng.randf_range(10, 34),
		})

	update()

func _draw() -> void:
	# south: dead ground
	draw_rect(Rect2(0, _y1, _size.x, _size.y - _y1), Palette.NIGHT_MID)
	for s in _scatter:
		draw_rect(Rect2(s["p"], Vector2(s["s"], s["s"])), s["c"])

	# the river itself
	draw_rect(Rect2(0, _y0, _size.x, _y1 - _y0), Palette.RIVER_DARK)
	for i in range(int(_y0), int(_y1), 3):
		var f := float(i - _y0) / max(_y1 - _y0, 1.0)
		var c: Color = Palette.RIVER_DARK.linear_interpolate(Palette.RIVER_ICE, 0.35 + 0.3 * sin(f * PI))
		draw_rect(Rect2(0, i, _size.x, 2), c)
	for p in _ice:
		var pts := PoolVector2Array()
		var cols := PoolColorArray()
		for k in range(6):
			var a := k * TAU / 6.0
			pts.append(p["p"] + Vector2(cos(a), sin(a) * 0.45) * p["r"])
			cols.append(Palette.RIVER_ICE)
		draw_polygon(pts, cols)
		# crack outline
		for k in range(6):
			var a1 := k * TAU / 6.0
			var a2 := (k + 1) * TAU / 6.0
			draw_line(
				p["p"] + Vector2(cos(a1), sin(a1) * 0.45) * p["r"],
				p["p"] + Vector2(cos(a2), sin(a2) * 0.45) * p["r"],
				Palette.RIVER_DARK, 1.0)

	# banks
	draw_rect(Rect2(0, _y1 - 5, _size.x, 5), Palette.NIGHT_DEEP)
	draw_rect(Rect2(0, _y0, _size.x, 4), Palette.NIGHT_DEEP)

	# north: the reserve — the payoff, visible from across the water
	draw_rect(Rect2(0, 0, _size.x, _y0), Palette.PINE_DARK)
	var bands := 14
	for i in range(bands):
		var f := float(i) / (bands - 1)
		var c: Color = Palette.SPRING_MID.linear_interpolate(Palette.PINE_DARK, f)
		draw_rect(Rect2(0, _y0 * f, _size.x, _y0 / bands + 1), c)
	for x in range(0, int(_size.x), 9):
		var h := 6 + int(abs(sin(x * 0.11)) * 7)
		draw_rect(Rect2(x, _y0 - h, 5, h), Palette.SPRING_GRND)
