extends Node2D

# ---------------------------------------------------------------------------
# Static ground for Act 2. Drawn once: the land degrades from forest floor at
# the bottom of the map to bare asphalt and cleared mud toward the border.
# ---------------------------------------------------------------------------

var _size := Vector2.ZERO
var _roads := []
var _lane_h := 34
var _scatter := []
var _tracks := []

func setup(world_size: Vector2, road_defs: Array, lane_h: int) -> void:
	_size = world_size
	_roads = road_defs
	_lane_h = lane_h
	z_index = -1000
	z_as_relative = false

	var rng := RandomNumberGenerator.new()
	rng.seed = 8080

	for i in range(1800):
		var p := Vector2(rng.randf_range(0, _size.x), rng.randf_range(0, _size.y))
		# further north = more industrial, less organic
		var north := 1.0 - (p.y / _size.y)
		var c: Color
		if rng.randf() < north:
			c = Palette.CONCRETE if rng.randf() > 0.5 else Palette.STEEL_DARK
		else:
			c = Palette.MUD_LIGHT if rng.randf() > 0.4 else Palette.PINE_DARK
		_scatter.append({"p": p.floor(), "c": c, "s": rng.randi_range(1, 2)})

	# tyre ruts through the mud
	for i in range(28):
		var x := rng.randf_range(60, _size.x - 60)
		var y0 := rng.randf_range(0, _size.y)
		_tracks.append({"p": Vector2(x, y0), "h": rng.randf_range(40, 160)})

	update()

func _draw() -> void:
	# base ground, banded from mud (south) to concrete (north)
	var bands := 40
	for i in range(bands):
		var f := float(i) / (bands - 1)
		var y := _size.y * (1.0 - f)
		var c: Color = Palette.MUD.linear_interpolate(Palette.CONCRETE.darkened(0.25), f)
		draw_rect(Rect2(0, y - _size.y / bands, _size.x, _size.y / bands + 1), c)

	for s in _scatter:
		draw_rect(Rect2(s["p"], Vector2(s["s"], s["s"])), s["c"])

	for t in _tracks:
		draw_rect(Rect2(t["p"].x, t["p"].y, 2, t["h"]), Palette.MUD.darkened(0.14))
		draw_rect(Rect2(t["p"].x + 13, t["p"].y, 2, t["h"]), Palette.MUD.darkened(0.14))

	for r in _roads:
		_draw_road(r)

func _draw_road(r: Dictionary) -> void:
	var y0: float = r["y"]
	var h: float = r["lanes"] * _lane_h
	draw_rect(Rect2(0, y0, _size.x, h), Palette.ASPHALT)

	# shoulder kerbs
	draw_rect(Rect2(0, y0 - 4, _size.x, 4), Palette.CONCRETE)
	draw_rect(Rect2(0, y0 + h, _size.x, 4), Palette.CONCRETE)
	# hazard chevrons on the kerb so the road edge pops
	for x in range(0, int(_size.x), 16):
		draw_rect(Rect2(x, y0 - 4, 8, 4), Palette.CAUTION)
		draw_rect(Rect2(x + 8, y0 + h, 8, 4), Palette.CAUTION)

	# dashed lane dividers
	for i in range(1, int(r["lanes"])):
		var ly := y0 + i * _lane_h
		for x in range(0, int(_size.x), 26):
			draw_rect(Rect2(x, ly - 1, 14, 2), Palette.ROAD_LINE)

	# asphalt wear
	for i in range(int(h / 3)):
		var yy := y0 + i * 3
		draw_rect(Rect2(fmod(i * 137.0, _size.x), yy, 9, 1), Palette.ASPHALT_ALT)
