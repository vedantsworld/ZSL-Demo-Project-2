extends Node2D
class_name Watcher

# ---------------------------------------------------------------------------
# A human threat with a light cone. Used for Act 2 guards/searchlights and
# Act 3 poacher patrols. Handles its own patrol, sweep, chase, and cone draw.
#
# Modes:
#   MODE_SWEEP  — fixed post, cone oscillates across `sweep_arc`
#   MODE_PATROL — walks `path`, cone points along travel
# ---------------------------------------------------------------------------

enum { MODE_SWEEP, MODE_PATROL }

var mode: int = MODE_SWEEP
var path := []                  # Array[Vector2] for MODE_PATROL
var speed := 42.0
var sweep_arc := 1.5            # radians, total
var sweep_speed := 0.55
var base_angle := 0.0
var cone_range := 150.0
var cone_half := 0.42           # radians
var chase_speed := 96.0

var alerted := false
var facing := 0.0

var _sprite: Sprite
var _tex_calm: ImageTexture
var _tex_alert: ImageTexture
var _cone: Node2D
var _t := 0.0
var _path_i := 0
var _pause_t := 0.0
var _chase_target := Vector2.ZERO
var _chase_t := 0.0

func _ready() -> void:
	add_to_group("watchers")
	_tex_calm = Art.human(false)
	_tex_alert = Art.human(true)

	_cone = Node2D.new()
	_cone.z_index = -1          # cone sits under the body
	_cone.connect("draw", self, "_draw_cone")
	add_child(_cone)

	_sprite = Sprite.new()
	_sprite.texture = _tex_calm
	add_child(_sprite)

	if mode == MODE_PATROL and path.size() > 0:
		position = path[0]
	facing = base_angle
	set_process(true)

func _process(delta: float) -> void:
	_t += delta
	if alerted:
		_chase_t -= delta
		if _chase_t <= 0.0:
			set_alerted(false)
		else:
			_move_toward_target(delta)
	else:
		match mode:
			MODE_SWEEP:
				facing = base_angle + sin(_t * sweep_speed) * (sweep_arc * 0.5)
			MODE_PATROL:
				_patrol(delta)

	_sprite.rotation = facing
	_sprite.flip_v = abs(facing) > PI * 0.5
	_cone.update()

func _patrol(delta: float) -> void:
	if path.size() < 2:
		return
	if _pause_t > 0.0:
		_pause_t -= delta
		# glance around while paused — a static cone is trivially readable
		facing += sin(_t * 2.2) * delta * 1.4
		return
	var target: Vector2 = path[_path_i]
	var to := target - position
	if to.length() < 5.0:
		_path_i = (_path_i + 1) % path.size()
		_pause_t = 1.1
		return
	var dir := to.normalized()
	position += dir * speed * delta
	facing = lerp_angle(facing, dir.angle(), clamp(delta * 4.0, 0.0, 1.0))

func _move_toward_target(delta: float) -> void:
	var to := _chase_target - position
	if to.length() > 6.0:
		var dir := to.normalized()
		position += dir * chase_speed * delta
		facing = lerp_angle(facing, dir.angle(), clamp(delta * 6.0, 0.0, 1.0))

func set_alerted(v: bool) -> void:
	alerted = v
	_sprite.texture = _tex_alert if v else _tex_calm
	if not v:
		_pause_t = 0.6

func chase(target: Vector2, duration: float = 4.0) -> void:
	_chase_target = target
	_chase_t = max(_chase_t, duration)
	if not alerted:
		set_alerted(true)

# --- detection --------------------------------------------------------------

# Returns 0..1 — how strongly this watcher currently sees `p`.
# `conceal` (0..1) is subtracted by the caller's cover/stealth modifiers.
func sees(p: Vector2, conceal: float = 0.0) -> float:
	var to := p - position
	var dist := to.length()
	var reach := cone_range * (1.0 - clamp(conceal, 0.0, 0.95))
	if dist > reach or dist < 0.001:
		return 0.0
	var diff: float = abs(wrapf(to.angle() - facing, -PI, PI))
	if diff > cone_half:
		return 0.0
	# strongest dead-centre and up close
	var ang_f := 1.0 - (diff / cone_half)
	var dist_f := 1.0 - (dist / reach)
	return clamp(ang_f * 0.5 + dist_f * 0.5, 0.0, 1.0)

func _draw_cone() -> void:
	var c := _cone
	var col: Color = Palette.LIGHT_CONE
	var core: Color = Palette.LIGHT_CORE
	if alerted:
		col = Color(0.95, 0.35, 0.28, 0.26)
		core = Color(1.0, 0.45, 0.35, 0.38)

	# The cone is drawn in local space, so rotate the fan by `facing`.
	var steps := 16
	var pts := PoolVector2Array()
	var cols := PoolColorArray()
	pts.append(Vector2.ZERO)
	cols.append(core)
	for i in range(steps + 1):
		var f := float(i) / steps
		var a := facing - cone_half + f * (cone_half * 2.0)
		pts.append(Vector2(cos(a), sin(a)) * cone_range)
		cols.append(Color(col.r, col.g, col.b, 0.0))
	c.draw_polygon(pts, cols)

	# a brighter inner throw so the dangerous centre line is obvious
	var pts2 := PoolVector2Array()
	var cols2 := PoolColorArray()
	pts2.append(Vector2.ZERO)
	cols2.append(core)
	for i in range(steps + 1):
		var f := float(i) / steps
		var a := facing - cone_half * 0.45 + f * (cone_half * 0.9)
		pts2.append(Vector2(cos(a), sin(a)) * cone_range * 0.7)
		cols2.append(Color(core.r, core.g, core.b, 0.0))
	c.draw_polygon(pts2, cols2)
