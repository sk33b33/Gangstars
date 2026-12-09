class_name IntroScreen
extends CanvasLayer
## The opening splash: black, then the pictures in `assets/intro/` fade in and out one after another while the game loads
## behind it, then the black fades away on the player at their gate. With no pictures it shows a title card. Any key
## skips once the game is loaded. It eats every input until it is gone, so nothing happens behind it.
## Timing: IntroPlan; tuning: data/ui/intro.json. Design: design/gdd/intro_screen.md.

signal finished

const DATA_PATH := "res://data/ui/intro.json"
const EXTENSIONS := ["png", "jpg", "jpeg", "webp"]

var plan: IntroPlan
var textures: Array[Texture2D] = []
var _black: ColorRect
var _picture: TextureRect
var _title: Label
var _status: Label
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


func advance(delta: float) -> void:
	if plan == null or plan.is_done():
		return
	plan.advance(delta)
	if plan.is_done():
		finished.emit()
		queue_free()
		return
	_apply()


func _apply() -> void:
	_black.color.a = plan.black_alpha()
	var a := plan.image_alpha()
	if not textures.is_empty():
		if _shown != plan.slide:
			_shown = plan.slide
			_picture.texture = textures[plan.slide % textures.size()]
		_picture.modulate.a = a
	else:
		_title.modulate.a = a
	_picture.visible = plan.phase == IntroPlan.Phase.SLIDES
	_title.visible = textures.is_empty() and plan.phase == IntroPlan.Phase.SLIDES
	_black.mouse_filter = Control.MOUSE_FILTER_STOP if plan.phase == IntroPlan.Phase.SLIDES else Control.MOUSE_FILTER_IGNORE
	_status.visible = plan.phase == IntroPlan.Phase.SLIDES
	_status.text = "Press any key" if plan.loaded else "Loading" + ".".repeat(int(plan.elapsed) % 4)


func _input(event: InputEvent) -> void:
	if consume(event):
		get_viewport().set_input_as_handled()


## True when the splash takes this event (every key, button and touch, until it is gone); a press also skips it once loaded.
func consume(event: InputEvent) -> bool:
	if plan == null or plan.is_done():
		return false
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton or event is InputEventAction:
		if event.is_pressed() and not event.is_echo():
			plan.skip()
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
