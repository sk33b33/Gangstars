class_name SettingsStore
extends RefCounted
## Player-facing settings, persisted to a ConfigFile. `apply(...)` pushes them into the
## engine and game objects. Unknown or bad values fall back to defaults.

signal changed

const DEFAULTS := {
	"audio/master": 0.9, "audio/sfx": 0.9, "audio/ambient": 0.7, "audio/ui": 0.8, "audio/music": 0.7,
	"controls/mouse_sensitivity": 0.0025, "controls/stick_sensitivity": 2.6, "controls/invert_y": false,
	"controls/vibration": true, "controls/top_down": false,
	"video/fov": 70.0, "video/shadows": true, "video/effects": true, "video/msaa": 2, "video/fog": true, "video/heat_shimmer": false,
	"video/render_scale": 1.0, "video/view_distance": 1000.0, "video/auto_quality": true, "video/crowd_range": 2, "video/fullscreen": false, "video/resolution": "1280x720", "video/vsync": true, "video/show_fps": false,
	"gameplay/weather": true, "gameplay/traffic": true, "gameplay/autosave": true, "gameplay/waypoint": true, "gameplay/tips": true, "gameplay/survival": true,
	"access/captions": true, "access/speech_bubbles": true,
	"touch/layout": {},   # the on-screen buttons the player moved, removed or added (TouchLayout.to_dict)
}
## Window sizes the Video menu offers (windowed play; fullscreen uses the screen's own size). Lower ones are for slow PCs.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(640, 360), Vector2i(854, 480), Vector2i(960, 540), Vector2i(1024, 576), Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1366, 768),
	Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160),
]
const RANGES := {
	"audio/master": [0.0, 1.0], "audio/sfx": [0.0, 1.0], "audio/ambient": [0.0, 1.0], "audio/ui": [0.0, 1.0], "audio/music": [0.0, 1.0],
	"controls/mouse_sensitivity": [0.0005, 0.008], "controls/stick_sensitivity": [1.0, 6.0], "video/fov": [55.0, 95.0], "video/render_scale": [0.5, 1.0], "video/view_distance": [400.0, 1500.0],
	"video/msaa": [0, 3], "video/crowd_range": [0, 2],
}

var path := "user://settings.cfg"
var values: Dictionary = DEFAULTS.duplicate()
## Re-bound keys: action -> [{"k": keycode} or {"m": mouse button}] (see InputRebinder).
var bindings: Dictionary = {}


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key):
		return
	values[key] = _sanitize(key, value)
	changed.emit()


func _sanitize(key: String, value: Variant) -> Variant:
	var def: Variant = DEFAULTS[key]
	if key == "video/resolution":
		return resolution_text(parse_resolution(str(value), parse_resolution(str(def), Vector2i(1280, 720))))
	if def is bool:
		return bool(value)
	if def is int:
		var r: Array = RANGES.get(key, [-1000000, 1000000])
		return clampi(int(value), int(r[0]), int(r[1]))
	if def is float:
		var r2: Array = RANGES.get(key, [-1e9, 1e9])
		return clampf(float(value), float(r2[0]), float(r2[1]))
	return value


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: String in DEFAULTS:
		var parts := key.split("/")
		if cfg.has_section_key(parts[0], parts[1]):
			values[key] = _sanitize(key, cfg.get_value(parts[0], parts[1]))
	if cfg.has_section("bindings"):
		for action in cfg.get_section_keys("bindings"):
			var v: Variant = cfg.get_value("bindings", action)
			if v is Array and InputRebinder.action_ids().has(action):
				bindings[action] = v


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	for key: String in values:
		var parts := key.split("/")
		cfg.set_value(parts[0], parts[1], values[key])
	for action in bindings:
		cfg.set_value("bindings", action, bindings[action])
	return cfg.save(path)


## Records a re-bind (from InputRebinder.bind) so it survives a restart.
func note_bindings(changed: Dictionary) -> void:
	for action in changed:
		bindings[action] = changed[action]
	changed_bindings()


func reset_bindings() -> void:
	bindings.clear()
	InputRebinder.reset_all()
	changed_bindings()


func changed_bindings() -> void:
	save_settings()
	changed.emit()


static func resolution_text(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


## "1920x1080" -> Vector2i(1920, 1080); anything unreadable or outside 320x180..7680x4320 gives `fallback`.
static func parse_resolution(text: String, fallback: Vector2i) -> Vector2i:
	var parts := text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return fallback
	var size := Vector2i(int(parts[0]), int(parts[1]))
	if size.x < 320 or size.y < 180 or size.x > 7680 or size.y > 4320:
		return fallback
	return size


## The sizes worth offering on a screen of `screen` pixels: every listed size that fits, plus `current` so it never vanishes from the list.
static func resolutions_for(screen: Vector2i, current: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			out.append(r)
	if not out.has(current):
		out.append(current)
		out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	return out


## Applies everything that doesn't need game objects (audio buses, window).
func apply_engine() -> void:
	for pair in [["Master", "audio/master"], ["SFX", "audio/sfx"], ["Ambient", "audio/ambient"], ["UI", "audio/ui"], ["Music", "audio/music"]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.0001, float(get_value(pair[1])))))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if get_value("video/fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED)
		if not get_value("video/fullscreen"):
			var want := parse_resolution(str(get_value("video/resolution")), Vector2i(1280, 720))
			if DisplayServer.window_get_size() != want:
				DisplayServer.window_set_size(want)
				var screen := DisplayServer.screen_get_size()
				DisplayServer.window_set_position(DisplayServer.screen_get_position() + (screen - want) / 2)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("video/vsync") else DisplayServer.VSYNC_DISABLED)
