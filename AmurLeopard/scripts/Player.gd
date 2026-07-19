extends KinematicBody2D
class_name LeopardPlayer

# ---------------------------------------------------------------------------
# Shared top-down leopard controller. All three acts use this same body; only
# the tuning constants and `carrying` change between them.
# ---------------------------------------------------------------------------

const WALK_SPEED := 112.0
const SPRINT_SPEED := 196.0
const CARRY_MULT := 0.62          # hauling a carcass is deliberately costly
const ACCEL := 1400.0
const FRICTION := 1600.0

const STAMINA_MAX := 1.0
const STAMINA_DRAIN := 0.30       # per second while sprinting
const STAMINA_REGEN := 0.22
const STAMINA_MIN_TO_SPRINT := 0.12

var velocity := Vector2.ZERO
var stamina := STAMINA_MAX
var carrying := false
var can_sprint := true
var sprinting := false
var input_locked := false
var body_scale := 1.0

var _sprite: Sprite
var _frames: Array = []
var _frame_t := 0.0
var _frame_i := 0
var _facing := Vector2.RIGHT

signal moved(pos)

func _ready() -> void:
	add_to_group("player")
	_frames = Art.leopard_frames(body_scale)
	_sprite = Sprite.new()
	_sprite.texture = _frames[0]
	_sprite.centered = true
	add_child(_sprite)

	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 6.0
	shape.shape = circ
	add_child(shape)

func rebuild_sprite(scale_body: float) -> void:
	# Act 2 takes over the grown cub — same controller, bigger silhouette.
	body_scale = scale_body
	_frames = Art.leopard_frames(scale_body)
	_sprite.texture = _frames[0]

func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO
	if not input_locked:
		dir.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		dir.y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
		if dir.length() > 1.0:
			dir = dir.normalized()

	# --- sprint + stamina ---
	var want_sprint: bool = can_sprint and not input_locked \
		and Input.is_action_pressed("sprint") and dir.length() > 0.1
	if want_sprint and stamina > STAMINA_MIN_TO_SPRINT:
		sprinting = true
		stamina = max(0.0, stamina - STAMINA_DRAIN * delta)
	else:
		sprinting = false
		stamina = min(STAMINA_MAX, stamina + STAMINA_REGEN * delta)

	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	if carrying:
		speed *= CARRY_MULT

	if dir.length() > 0.01:
		velocity = velocity.move_toward(dir * speed, ACCEL * delta)
		_facing = dir
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)

	velocity = move_and_slide(velocity)
	emit_signal("moved", global_position)
	_animate(delta)

func _animate(delta: float) -> void:
	# Rotating one right-facing texture covers all 8 directions.
	if velocity.length() > 6.0:
		_sprite.rotation = _facing.angle()
		var rate := 0.10 if sprinting else 0.16
		_frame_t += delta
		if _frame_t >= rate:
			_frame_t = 0.0
			_frame_i = (_frame_i + 1) % _frames.size()
			_sprite.texture = _frames[_frame_i]
	else:
		_sprite.rotation = _facing.angle()
		_sprite.texture = _frames[0]

	# Flip vertically when facing left so the leopard never walks upside-down.
	_sprite.flip_v = abs(_facing.angle()) > PI * 0.5

func is_moving() -> bool:
	return velocity.length() > 12.0

# Stealth profile: standing still in cover reads as much smaller to a cone.
func noise_level() -> float:
	if sprinting:
		return 1.0
	if is_moving():
		return 0.55
	return 0.15
