class_name IntroScreen
extends CanvasLayer
## The opening splash: black, then the pictures in `assets/intro/` fade in and out one after another while the game loads
## behind it. The last picture (the title art) then holds with "tap to enter" until the player taps or presses a key; only
## then does the picture fade out and the black fade away on the player at their gate. With no pictures it shows a title card.
## The game's sound is off until that tap, and the 3D scene is not drawn behind the black (so the fades are smooth).
## It eats every input until it is gone, so nothing happens behind it.
## Timing: IntroPlan; tuning: data/ui/intro.json. Design: design/gdd/intro_screen.md.

signal finished
## The tap was taken: the game is about to show (sound comes on).
signal entered

const DATA_PATH := "res://data/ui/intro.json"
const EXTENSIONS := ["png", "jpg", "jpeg", "webp"]

var plan: IntroPlan
var textures: Array[Texture2D] = []
var scales: Array[float] = []   # per picture, how big it is drawn (1 = the whole screen)
var _black: ColorRect
var _picture: TextureRect
var _title: Label
var _status: Label
var _prompt: Label
## Silence the whole game until the tap (turn off in tests).
var mute_audio := true
var _data: Dictionary = {}
var _shown := -1


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	var d: Variant = DataFiles.load_json(DATA_PATH)
	_data = d if d is Dictionary else {}
	for path in find_images(str(_data.get("images_dir", "res://assets/intro"))):
		var tex := load(path) as Texture2D
		if tex != null:
			textures.append(tex)
			scales.append(scale_for(_data, path))
	plan = IntroPlan.from_data(_data, textures.size())
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_black)
	_picture = TextureRect.new()
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_title = _label(54)
	_title.text = "%s\n%s" % [str(_data.get("title", "GANGSTARS")), str(_data.get("subtitle", ""))]
	_title.visible = textures.is_empty()
	_status = _label(18)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_status.offset_right = -24.0
	_status.offset_bottom = -20.0
	_prompt = _label(38)
	_prompt.add_theme_constant_override("outline_size", 14)
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_prompt.offset_bottom = -34.0
	_prompt.text = "TAP TO ENTER" if DisplayServer.is_touchscreen_available() else "PRESS ANY KEY OR CLICK TO ENTER"
	if mute_audio:
		AudioServer.set_bus_mute(0, true)
	_apply()


func _label(size: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## The game has finished loading: the splash can end (after its minimum time and the slide on screen).
func mark_loaded() -> void:
	if plan != null:
		plan.mark_loaded()


func _process(delta: float) -> void:
	advance(delta)


func _exit_tree() -> void:
	_restore()


## The sound comes back and the 3D scene is drawn again.
func _restore() -> void:
	if mute_audio:
		AudioServer.set_bus_mute(0, false)
	if get_viewport() != null:
		get_viewport().disable_3d = false


func fading() -> bool:
	return plan != null and plan.is_fading()


func advance(delta: float) -> void:
	if plan == null or plan.is_done():
		return
	plan.advance(delta)
	if plan.is_done():
		finished.emit()
		queue_free()
		return
	_apply()


## Sizes the picture box to `s` of the screen (1 = full), centred; the picture keeps its shape inside it.
func _fit(s: float) -> void:
	var half := clampf(s, 0.1, 1.0) * 0.5
	_picture.anchor_left = 0.5 - half
	_picture.anchor_right = 0.5 + half
	_picture.anchor_top = 0.5 - half
	_picture.anchor_bottom = 0.5 + half
	_picture.offset_left = 0.0
	_picture.offset_right = 0.0
	_picture.offset_top = 0.0
	_picture.offset_bottom = 0.0


## How big a picture is drawn, as a share of the screen (data/ui/intro.json "image_scale", by file name without extension; default 1).
static func scale_for(data: Dictionary, path: String) -> float:
	var table: Variant = data.get("image_scale", {})
	if not (table is Dictionary):
		return 1.0
	return clampf(float((table as Dictionary).get(path.get_file().get_basename(), 1.0)), 0.1, 1.0)


func _apply() -> void:
	_black.color.a = plan.black_alpha()
	var a := plan.image_alpha()
	if not textures.is_empty():
		if _shown != plan.slide:
			_shown = plan.slide
			_picture.texture = textures[plan.slide % textures.size()]
			_fit(scales[plan.slide % scales.size()])
		_picture.modulate.a = a
	else:
		_title.modulate.a = a
	var covering := plan.covers_game()
	_picture.visible = plan.phase != IntroPlan.Phase.REVEAL
	_title.visible = textures.is_empty() and plan.phase != IntroPlan.Phase.REVEAL
	_black.mouse_filter = Control.MOUSE_FILTER_STOP if covering else Control.MOUSE_FILTER_IGNORE
	_status.visible = plan.phase == IntroPlan.Phase.SLIDES
	_status.text = "Loading" + ".".repeat(int(plan.elapsed) % 4)
	_prompt.visible = plan.prompt_ready()
	_prompt.modulate.a = 0.55 + 0.45 * sin(plan.elapsed * 3.2)
	if is_inside_tree():
		get_viewport().disable_3d = covering   # nothing behind the black is drawn: the fades stay smooth even on a slow machine


func _input(event: InputEvent) -> void:
	if consume(event):
		get_viewport().set_input_as_handled()


## True when the splash takes this event (every key, button and touch, until it is gone). A press is the tap that enters the
## game, but only once "tap to enter" is showing.
func consume(event: InputEvent) -> bool:
	if plan == null or plan.is_done():
		return false
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton or event is InputEventAction:
		if event.is_pressed() and not event.is_echo() and plan.skip():
			if mute_audio:
				AudioServer.set_bus_mute(0, false)   # the game's sound starts with the tap
			entered.emit()
		return true
	return event is InputEventJoypadMotion or event is InputEventMouseMotion or event is InputEventScreenDrag


## The pictures in a folder, in file-name order: png/jpg/jpeg/webp, and in an exported game the ".import" stubs stand for them.
static func find_images(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for name in clean_names(dir.get_files()):
		out.append(dir_path.path_join(name))
	return out


static func clean_names(files: PackedStringArray) -> PackedStringArray:
	var seen := {}
	for f in files:
		var name := f.trim_suffix(".import")
		if str(name.get_extension()).to_lower() in EXTENSIONS:
			seen[name] = true
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out
