extends Node

# ---------------------------------------------------------------------------
# Autoload singleton. Owns all cross-act state, the master clock, and scoring.
# ---------------------------------------------------------------------------

signal act_changed(act)

# --- tracked global state (per the design doc) ---
var current_act: int = 0            # 0 menu, 1..3 acts, 4 epilogue
var cub_mortality: bool = false
var traps_destroyed: int = 0
var population_score: int = 40      # starts at 40, targets 150
var time_elapsed: float = 0.0       # seconds across the whole run

# --- act 1 detail carried into the epilogue text ---
var hunts_completed: int = 0
var cub_stage: int = 0              # 0 newborn, 1 juvenile, 2 independent
var days_survived: int = 0

# --- timing constants ---
const DAY_LENGTH := 300.0           # 1 in-game day = 5 real minutes
const ACT1_DAYS := 7                # Act 1 lasts exactly 7 days = 35 min
const ACT1_LIMIT := DAY_LENGTH * ACT1_DAYS
const ACT2_LIMIT := 35.0 * 60.0
const ACT3_LIMIT := 35.0 * 60.0
# The time bonus is measured against the full 120-minute playtime budget, not
# the 105-minute act total. Against 105 a flawless run that used every act's
# full timer would still score 140 and lose, which made the 150 threshold
# unreachable for a thorough player. Against 120, a complete 105-minute run
# lands on 155, and dropping either the cub or ~3 snares costs the victory.
const TARGET_SECONDS := 120.0 * 60.0
const TIME_BONUS_CAP := 40
const VICTORY_THRESHOLD := 150

var _clock_running: bool = false
var router = null                   # set by Main.gd

func _ready() -> void:
	_register_input()
	set_process(true)

func _process(delta: float) -> void:
	if _clock_running:
		time_elapsed += delta

func start_clock() -> void:
	_clock_running = true

func stop_clock() -> void:
	_clock_running = false

# ---------------------------------------------------------------------------
# Input actions are registered in code so project.godot stays hand-editable
# and the bindings live next to the game logic that reads them.
# ---------------------------------------------------------------------------
func _register_input() -> void:
	_bind("move_up",    [KEY_W, KEY_UP])
	_bind("move_down",  [KEY_S, KEY_DOWN])
	_bind("move_left",  [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("sprint",     [KEY_SHIFT])
	_bind("scent",      [KEY_Q, KEY_E])
	_bind("interact",   [KEY_SPACE, KEY_F])
	_bind("restart",    [KEY_R])
	_bind("pause",      [KEY_ESCAPE])

func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.scancode = k
		InputMap.action_add_event(action, ev)

# ---------------------------------------------------------------------------
# Scoring
# ---------------------------------------------------------------------------

func remaining_time_bonus() -> int:
	var remaining := TARGET_SECONDS - time_elapsed
	if remaining <= 0.0:
		return 0
	return int(clamp(remaining / 60.0, 0, TIME_BONUS_CAP))

# Final_Population = 40 + (30 * (1 if not cub_mortality else 0))
#                       + (traps_destroyed * 5) + Remaining_Time_Bonus
func final_population() -> int:
	var survival_bonus := 30 * (1 if not cub_mortality else 0)
	population_score = 40 + survival_bonus + (traps_destroyed * 5) + remaining_time_bonus()
	return population_score

func is_victory() -> bool:
	return final_population() >= VICTORY_THRESHOLD

# ---------------------------------------------------------------------------
# Flow
# ---------------------------------------------------------------------------

func reset_run() -> void:
	current_act = 0
	cub_mortality = false
	traps_destroyed = 0
	population_score = 40
	time_elapsed = 0.0
	hunts_completed = 0
	cub_stage = 0
	days_survived = 0
	_clock_running = false

func goto(scene_key: String) -> void:
	if router:
		router.goto(scene_key)

func format_time(t: float) -> String:
	var total := int(max(t, 0.0))
	return "%02d:%02d" % [total / 60, total % 60]
