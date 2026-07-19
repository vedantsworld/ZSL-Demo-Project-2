extends Node

# ---------------------------------------------------------------------------
# Root scene + router. Acts are built entirely in code, so instead of
# change_scene() we swap child nodes and fade with a Tween.
# ---------------------------------------------------------------------------

const SCENES := {
	"menu":     preload("res://scripts/MainMenu.gd"),
	"act1":     preload("res://scripts/Act1.gd"),
	"act2":     preload("res://scripts/Act2.gd"),
	"act3":     preload("res://scripts/Act3.gd"),
	"epilogue": preload("res://scripts/Epilogue.gd"),
}

var _current: Node = null
var _fade: ColorRect
var _fade_layer: CanvasLayer
var _tween: Tween
var _busy := false

func _ready() -> void:
	GameManager.router = self

	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_WIDE)
	_fade_layer.add_child(_fade)

	_tween = Tween.new()
	add_child(_tween)

	var shot := Node.new()
	shot.set_script(preload("res://scripts/Shot.gd"))
	add_child(shot)

	goto(_start_scene())

# Dev entry point: `godot --act=act2` boots straight into an act instead of
# replaying the earlier ones. Defaults to the menu.
func _start_scene() -> String:
	for a in OS.get_cmdline_args():
		if a.begins_with("--act="):
			var key: String = a.split("=")[1]
			if SCENES.has(key):
				return key
	return "menu"

func goto(key: String) -> void:
	if _busy:
		return
	if not SCENES.has(key):
		push_error("Router: unknown scene '%s'" % key)
		return
	_busy = true
	_swap(key)

func _swap(key: String) -> void:
	# fade out
	if _current != null:
		_do_fade(1.0, 0.45)
		yield(_tween, "tween_all_completed")
		_current.queue_free()
		# let the free actually land before building the next act
		yield(get_tree(), "idle_frame")
		_current = null
	else:
		_fade.color.a = 1.0

	var node := Node2D.new()
	node.set_script(SCENES[key])
	node.name = key
	add_child(node)
	_current = node

	# Give the new act a frame to build its world before revealing it.
	yield(get_tree(), "idle_frame")
	_do_fade(0.0, 0.55)
	yield(_tween, "tween_all_completed")
	_busy = false

func _do_fade(target_a: float, dur: float) -> void:
	_tween.stop_all()
	_tween.interpolate_property(_fade, "color:a", _fade.color.a, target_a,
		dur, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_tween.start()

func restart_run() -> void:
	GameManager.reset_run()
	goto("menu")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and Input.is_key_pressed(KEY_CONTROL):
		restart_run()
