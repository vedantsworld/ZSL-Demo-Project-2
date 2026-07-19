extends Node2D

# ---------------------------------------------------------------------------
# Static snow-field ground for Act 1. Built once and never redrawn — the
# animated weather lives in a screen-space layer instead, so this can be
# as detailed as we like without costing anything per frame.
# ---------------------------------------------------------------------------

var _drifts := []
var _speckles := []
var _tracks := []
var _size := Vector2.ZERO

func setup(world_size: Vector2, den_pos: Vector2) -> void:
	_size = world_size
	z_index = -1000
	z_as_relative = false

	var rng := RandomNumberGenerator.new()
	rng.seed = 5150

	# wind-carved drifts
	for i in range(160):
		_drifts.append({
			"p": Vector2(rng.randf_range(0, _size.x), rng.randf_range(0, _size.y)),
			"r": Vector2(rng.randf_range(22, 64), rng.randf_range(5, 13)),
			"c": Palette.SNOW_DEEP if rng.randf() > 0.25 else Palette.SNOW_SHADOW,
		})

	# frozen ground speckle
	for i in range(1400):
		_speckles.append({
			"p": Vector2(int(rng.randf_range(0, _size.x)), int(rng.randf_range(0, _size.y))),
			"c": Palette.SNOW_SHADOW if rng.randf() > 0.75 else Palette.SNOW_DEEP,
		})

	# a few old animal tracks leading away from the den, for flavour
	for i in range(14):
		var ang := rng.randf() * TAU
		var start: Vector2 = den_pos + Vector2(cos(ang), sin(ang)) * rng.randf_range(60, 140)
		var dir := Vector2(cos(ang), sin(ang))
		for step in range(rng.randi_range(6, 18)):
			_tracks.append(start + dir * step * 13.0
				+ dir.rotated(PI * 0.5) * (3.0 if step % 2 == 0 else -3.0))

	update()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _size), Palette.SNOW)

	for d in _drifts:
		# flattened ellipse via a scaled circle-ish polygon
		var pts := PoolVector2Array()
		for i in range(14):
			var a := i * TAU / 14.0
			pts.append(d["p"] + Vector2(cos(a) * d["r"].x, sin(a) * d["r"].y))
		var cols := PoolColorArray()
		for i in range(14):
			cols.append(d["c"])
		draw_polygon(pts, cols)

	for s in _speckles:
		draw_rect(Rect2(s["p"], Vector2(1, 1)), s["c"])

	for t in _tracks:
		draw_rect(Rect2(t.floor(), Vector2(2, 2)), Palette.SNOW_SHADOW)

	# ice patches at the map edges to imply a wider frozen basin
	for i in range(0, int(_size.x), 220):
		draw_rect(Rect2(i, 4, 140, 10), Palette.ICE)
		draw_rect(Rect2(i + 40, _size.y - 16, 140, 10), Palette.ICE)
