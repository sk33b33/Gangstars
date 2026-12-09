class_name QualityGovernor
extends RefCounted
## Lowers the graphics one step at a time while the game stays under its target frame rate (design/gdd/performance.md).
## Plain logic: Main feeds it the frame time and applies whatever settings it returns. It never raises anything again.

## The steps, cheapest to lose first. A step that would not lower anything (the player already has it lower) is skipped.
const STEPS: Array[Dictionary] = [
	{"video/effects": false},
	{"video/shadows": false},
	{"video/msaa": 0},
	{"video/view_distance": 600.0},
	{"video/render_scale": 0.75},
	{"video/view_distance": 450.0, "video/render_scale": 0.6},
]

var target_fps := 30.0
## Seconds of frames averaged before judging, seconds to leave alone after the start and after each step.
var window := 4.0
var warmup := 8.0
var settle := 3.0
## A frame longer than this is loading or a pause, not slowness: it is not counted.
var hitch := 1.0
var enabled := true
var step := 0   # how many steps have been used

var _wait := 0.0
var _time := 0.0
var _frames := 0


func _init() -> void:
	_wait = warmup


## Call every frame. `current` is a Callable(key: String) giving a setting's present value (only asked when a step is due).
## Returns the settings to change ({} most of the time).
func feed(delta: float, current: Callable) -> Dictionary:
	if not enabled or step >= STEPS.size():
		return {}
	if _wait > 0.0:
		_wait -= delta
		return {}
	if delta > hitch:
		return {}
	_time += delta
	_frames += 1
	if _time < window:
		return {}
	var average := _frames / _time
	_time = 0.0
	_frames = 0
	if average >= target_fps:
		return {}
	while step < STEPS.size():
		var next := STEPS[step]
		step += 1
		if _lowers(next, current):
			_wait = settle
			return next
	return {}


func _lowers(change: Dictionary, current: Callable) -> bool:
	for key: String in change:
		if float(current.call(key)) > float(change[key]):
			return true
	return false
