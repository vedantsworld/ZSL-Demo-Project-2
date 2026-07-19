extends Node

# Dev harness:
#   --shot=path.png --shot-after=90   grab the viewport at frame 90, then quit
#   --quit-after=180                  just run N frames and quit (CI-style check)
#
# --quit-after exists because `--quit` only runs a single frame, which is enough
# to catch parse errors but not enough for an act to finish building and tick.
# Running N frames and exiting on its own means a boot check can actually read
# Godot's output instead of being killed by an external timeout.

var _path := ""
var _after := 60
var _quit_after := 0
var _n := 0

func _ready() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--shot="):
			_path = a.split("=")[1]
		elif a.begins_with("--shot-after="):
			_after = int(a.split("=")[1])
		elif a.begins_with("--quit-after="):
			_quit_after = int(a.split("=")[1])
	set_process(_path != "" or _quit_after > 0)

func _process(_d: float) -> void:
	_n += 1
	if _quit_after > 0 and _n >= _quit_after:
		print("QUIT-AFTER OK: survived ", _n, " frames")
		get_tree().quit()
		return
	if _path == "" or _n < _after:
		return
	var img := get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png(_path)
	print("SHOT SAVED: ", _path)
	get_tree().quit()
