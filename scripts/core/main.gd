extends Node
## Bootstraps the session: district, player, HUD, debug overlay; wires their signals.
## Optional user args (after `--`) for automated screenshots:
##   --shot=res://tests/output/x.png  --shot-delay=8  --view=player|overview|street
##   --debug  --player=x,z  --yaw=degrees  --pitch=degrees  --interact  --hour=21.5
##   --incident=car_alarm|argument|scuffle (raised at the player 2 s before the shot)
##   --safehouse-menu (open the safehouse menu)  --turf-map (open the turf map)
##   --load=user://file.json (start from that save; goes through normal save validation)
##   --profile (print rendering/frame stats after the delay and quit)  --no-lod
##   --day=N  --weather=clear|cloudy|windy|rain  --drive=<vehicle id>  --pause-menu  --edit-controls[ --edit-select=<id> --edit-remove=<id> --edit-picker] (with --touch: the button editor)
##   --cam=x,y,z,tx,ty,tz (fixed camera at x,y,z looking at tx,ty,tz)
##   --no-intro (skip the opening splash screens; they are also skipped in screenshots and profiles unless --intro)

@onready var district: District = $Westridge
@onready var player: Player = $Player
@onready var hud: Hud = $Hud
@onready var debug_overlay: DebugOverlay = $DebugOverlay

## Load the save on start (if one exists). Tests turn this off; `--new-game` also skips it.
@export var auto_load := true
@export var save_path := "user://savegame.json"

var session: GameSession
var settings := SettingsStore.new()
var pause_menu: PauseMenu
var waypoint: Waypoint
var touch: TouchControls
var tutorial: Tutorial
var intro: IntroScreen

var _args := {}


func _ready() -> void:
	_args = _parse_args(OS.get_cmdline_user_args())
	if _intro_wanted():   # the splash goes up first and covers the loading; the player cannot act until it has faded away
		intro = IntroScreen.new()
		intro.name = "Intro"
		add_child(intro)
		player.input_enabled = false
		intro.finished.connect(func():
			if district.real != null:
				district.real.hold_builds = false
			# (a new game's crew choice is open behind the splash: the player stays still until they choose)
			var choosing: bool = session != null and is_instance_valid(session.crew_picker) and session.crew_picker.visible
			player.input_enabled = not choosing
			intro = null)
	if _args.has("no-lod"):
		district.use_lod = false
	hud.set_district_name(district.display_name())
	player.interaction_target_changed.connect(hud.set_prompt)
	player.interacted.connect(hud.show_message)
	debug_overlay.setup(district, hud)
	district.director.observer = player
	session = GameSession.new()
	session.name = "Session"
	if save_path == "user://savegame.json":
		save_path = "user://savegame_real.json"   # (named for the real Westridge: a save from the old made-up districts is a different world)
	var start := _start_spot()
	if not start.is_empty():   # a new game starts on the pavement in front of Remy's house, his car at the kerb (data/districts/starter.json "start")
		player.global_position = Vector3(start.position.x, 0.15, start.position.y)
		player.snap_camera()
		player.pivot.rotation.y = deg_to_rad(float(start.yaw))
	else:
		var home: HousePlot = district.plots.get(GameSession.SAFEHOUSE_ID)   # no start in the data: at your own gate
		if home:
			player.global_position = home.gate_position() + Vector3(0, 0.15, 0)
			player.snap_camera()
	district.player = player
	session.save_path = _args.get("load", save_path)
	add_child(session)
	var fresh_settings := not FileAccess.file_exists(settings.path)
	settings.load_settings()
	InputRebinder.apply(settings.bindings)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	hud.add_child(pause_menu)
	pause_menu.setup(settings)
	pause_menu.quit_requested.connect(func(): get_tree().quit())
	pause_menu.resumed.connect(func():
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	settings.changed.connect(apply_settings)
	district.events.message.connect(hud.show_message)
	player.shouted.connect(func(pos: Vector3): district.events.raise("whistle", pos))
	if not district.is_navigation_ready:
		await district.navigation_ready
	session.setup(district, player, hud)
	if session.audio:
		session.audio.sound_heard.connect(_on_sound_heard)
	player.view_changed.connect(func(on: bool):   # the V key / VIEW button: remember the choice
		if _args.has("top-down"):
			return   # a screenshot switch, not the player's choice
		if bool(settings.get_value("controls/top_down")) != on:
			settings.set_value("controls/top_down", on)
			settings.save_settings())
	touch = TouchControls.new()
	touch.name = "TouchControls"
	add_child(touch)
	touch.setup(player, _args.has("touch"))
	touch.apply_layout(settings.get_value("touch/layout"))
	touch.edit_finished.connect(func(saved: Dictionary):   # Done: keep the layout, back to the menu
		settings.set_value("touch/layout", saved)
		settings.save_settings()
		pause_menu.return_from_editor())
	pause_menu.touch_available = func() -> bool: return touch != null and touch.enabled
	pause_menu.edit_controls_requested.connect(func():
		pause_menu.visible = false   # the game stays paused behind the editor
		touch.begin_edit())
	InputHints.touch = touch.enabled
	hud.refresh_hints()
	if not touch.enabled and fresh_settings and RenderingServer.get_video_adapter_type() in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]:
		for key in {"video/effects": false, "video/msaa": 0, "video/view_distance": 700.0}:   # a PC with an integrated GPU (or none): lighter from the first start
			settings.set_value(key, {"video/effects": false, "video/msaa": 0, "video/view_distance": 700.0}[key])
		settings.save_settings()
	if touch.enabled and fresh_settings:   # a phone's first start: lighter settings so it runs
		var light: Dictionary = {"video/shadows": false, "video/effects": false, "video/msaa": 0, "video/render_scale": 0.7, "video/crowd_range": 0, "video/fog": true}
		for key in light:
			settings.set_value(key, light[key])
		settings.save_settings()
	waypoint = Waypoint.new()
	district.add_child(waypoint)
	tutorial = Tutorial.new()
	tutorial.name = "Tutorial"
	add_child(tutorial)
	tutorial.setup(hud, player, session)
	hud.hints_refreshed.connect(tutorial.refresh)
	pause_menu.replay_tutorial.connect(func():
		pause_menu.close()
		settings.set_value("gameplay/tips", true)   # replaying them means you want them
		settings.save_settings()
		tutorial.restart())
	apply_settings()
	hud.show_message("Welcome to Westridge. You've just moved into 1 Excelsior Street.")
	if district.real != null and district.real.data != null:
		hud.setup_minimap(district.real.data, player, session.minimap_markers)
	session.begin(_args.has("load") or (auto_load and not _args.has("new-game") and not _args.has("shot")))
	if session.progression.crew_id.is_empty():
		if _args.has("crew"):
			session.choose_crew(str(_args.crew))
		elif (_args.has("shot") or _args.has("profile")) and not _args.has("crew-picker"):
			session.choose_crew("vlakte_vipers")   # screenshots: skip the choice
		else:
			session.open_crew_picker()
	if _args.has("hour"):
		district.director.clock.set_hour(float(_args.hour))  # after loading, so it wins over the save
	if _args.has("shot"):
		_run_screenshot.call_deferred()
	elif _args.has("profile"):
		_run_profile.call_deferred()


## The opening splash shows in a normal run; not in tests (headless), in screenshots and profiles (unless --intro) or with --no-intro.
func _intro_wanted() -> bool:
	if _args.has("no-intro") or DisplayServer.get_name() == "headless":
		return false
	return _args.has("intro") or not (_args.has("shot") or _args.has("profile"))


func _on_sound_heard(label: String, pos: Vector3) -> void:
	if not bool(settings.get_value("access/captions")):
		return
	var to := (pos - player.camera.global_position).normalized()
	hud.show_caption(label, to.dot(player.camera.global_transform.basis.x))


## The gold marker in the world and its label on screen: "◆ Name 42 m" when the target is in view,
## an arrow at the screen edge pointing the way when it isn't.
func _update_waypoint() -> void:
	if waypoint == null or session == null:
		return
	var picking := (session.crew_picker != null and session.crew_picker.visible) or (session.turf_map != null and session.turf_map.visible)   # nothing over the crew choice or the map
	var info: Dictionary = session.waypoint_info() if session.missions != null and bool(settings.get_value("gameplay/waypoint")) and not picking else {}
	if info.is_empty():
		waypoint.set_target(null)
		hud.set_waypoint("", Vector2.ZERO)
		return
	waypoint.set_target(info.pos)
	var dist := int(player.global_position.distance_to(info.pos))
	if dist < 6:
		hud.set_waypoint("", Vector2.ZERO)
		return
	var cam := player.camera
	var p: Vector3 = info.pos + Vector3(0, 3.4, 0)
	var size := get_viewport().get_visible_rect().size
	var behind := cam.is_position_behind(p)
	var sp := cam.unproject_position(p)
	var margin := 80.0
	var label := "%s  %d m" % [info.text, dist]
	if not behind and sp.x > margin and sp.x < size.x - margin and sp.y > 130.0 and sp.y < size.y - margin:
		hud.set_waypoint("◆ " + label, sp)
		return
	var centre := size * 0.5
	var dir := sp - centre
	if behind:
		dir = -dir
	dir = dir.normalized() if dir.length() > 1.0 else Vector2(0, -1)
	var half := Vector2(size.x * 0.5 - margin * 2.0, size.y * 0.5 - margin)
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var arrow := ("▶" if dir.x > 0.0 else "◀") if absf(dir.x) > absf(dir.y) else ("▼" if dir.y > 0.0 else "▲")
	hud.set_waypoint("%s %s" % [arrow, label], centre + dir * k)


var _governor := QualityGovernor.new()
var _read_setting := func(key: String) -> Variant: return settings.get_value(key)


## The opening splash waits for the streets round the player to be built (or a minute at most), and keeps the world's building
## out of its fades.
const INTRO_AREA_RADIUS := 200.0
const INTRO_TIMEOUT := 60.0
var _intro_wait := 0.0


func _watch_intro(delta: float) -> void:
	_intro_wait += delta
	var real: RealWorld = district.real
	if real != null:
		real.hold_builds = intro.fading()
	if _intro_wait > INTRO_TIMEOUT or real == null or real.area_ready(player.global_position, INTRO_AREA_RADIUS):
		intro.mark_loaded()


func _process(delta: float) -> void:
	if intro != null:
		_watch_intro(delta)
	_govern_quality(delta)
	_update_waypoint()
	hud.set_clock(district.director.clock)
	var look := -player.camera.global_transform.basis.z
	hud.set_heading(rad_to_deg(atan2(look.x, -look.z)) + district.grid_bearing())
	hud.set_night(district.day_night.night_amount())
	hud.set_weather(district.weather.rain if district.weather.enabled else 0.0,
		district.day_night.heat() if bool(settings.get_value("video/heat_shimmer")) else 0.0)
	if session.police:
		hud.set_combat(player.health.fraction(), session.police.heat.level(), player.aiming)


## A slow game lowers its own graphics one step at a time (QualityGovernor) and says so; the Video settings show what changed.
func _govern_quality(delta: float) -> void:
	_governor.enabled = bool(settings.get_value("video/auto_quality")) and not get_tree().paused and session != null and intro == null
	var change := _governor.feed(delta, _read_setting)
	if change.is_empty():
		return
	for key: String in change:
		settings.set_value(key, change[key])
	settings.save_settings()
	apply_settings()
	hud.show_message("The game was running slowly, so the graphics were lowered a step (Settings > Video to change).")


## Pushes settings into the engine and game objects (called at start and on every change).
func apply_settings() -> void:
	settings.apply_engine()
	if tutorial:
		tutorial.enabled = bool(settings.get_value("gameplay/tips"))
		if not tutorial.enabled and tutorial.active:
			tutorial.skip()
	session.autosave_user = bool(settings.get_value("gameplay/autosave"))
	if session.survival:
		session.survival.needs.enabled = bool(settings.get_value("gameplay/survival"))
	district.director.dormant_distance = [150.0, 320.0, INF][int(settings.get_value("video/crowd_range"))]
	if District.is_phone():   # beyond the phone's navigation nobody could walk anyway
		district.director.dormant_distance = minf(district.director.dormant_distance, District.PHONE_DORMANT)
	Resident.bubbles_on = bool(settings.get_value("access/speech_bubbles"))
	player.mouse_sensitivity = float(settings.get_value("controls/mouse_sensitivity"))
	player.invert_y = bool(settings.get_value("controls/invert_y"))
	player.stick_sensitivity = float(settings.get_value("controls/stick_sensitivity"))
	player.vibration = bool(settings.get_value("controls/vibration"))
	player.top_down = bool(settings.get_value("controls/top_down"))
	player.camera.fov = float(settings.get_value("video/fov"))
	player.camera.far = float(settings.get_value("video/view_distance"))   # the engine's own 4 km draws every piece of the suburb that is built (design/gdd/performance.md)
	var vp := get_viewport()
	vp.msaa_3d = int(settings.get_value("video/msaa")) as Viewport.MSAA
	vp.scaling_3d_scale = float(settings.get_value("video/render_scale"))
	var env: Environment = district.get_node("WorldEnvironment").environment
	env.fog_enabled = bool(settings.get_value("video/fog"))
	RenderQuality.apply(env, district.get_node("Sun"), bool(settings.get_value("video/effects")))
	district.day_night.shadows_allowed = bool(settings.get_value("video/shadows"))
	hud.set_fps_visible(bool(settings.get_value("video/show_fps")))
	if district.real_traffic:
		district.real_traffic.set_enabled(bool(settings.get_value("gameplay/traffic")))
	if district.weather:
		district.weather.enabled = bool(settings.get_value("gameplay/weather"))


## The Android back key: finishes the button editor, closes the menu, or else opens the menu.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or session == null or session.turf_map == null:
		return
	if touch != null and touch.editing:
		touch.end_edit()
	elif pause_menu.visible:
		pause_menu.close()
	elif not hud.is_menu_open() and not session.turf_map.visible:
		pause_menu.open()


func _unhandled_input(event: InputEvent) -> void:
	if session == null or session.turf_map == null:   # still loading (the navigation bake takes a while)
		return
	if touch != null and touch.editing and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		touch.end_edit()   # Esc (or B) finishes editing: it must not open the menu on top of the editor
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") and not pause_menu.visible and not hud.is_menu_open() \
			and not session.turf_map.visible:
		pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("debug_incident"):
		district.events.raise("argument", player.global_position + Vector3(2, 0, 0), "you")
	elif event.is_action_pressed("debug_danger"):
		district.events.raise("scuffle", player.global_position + Vector3(2, 0, 0), "you")
	elif event.is_action_pressed("debug_time"):
		var clock := district.director.clock
		clock.set_hour(clock.hour() + 1.0)
	elif event.is_action_pressed("toggle_debug"):
		debug_overlay.toggle()
	elif event.is_action_pressed("debug_reachability"):
		var text := debug_overlay.run_reachability()
		print(text)
		hud.show_message(text)


## The new-game start from the first area's data: {position: Vector2, yaw: degrees}, or {} when it has none.
func _start_spot() -> Dictionary:
	for area in district.areas:
		var s: Variant = area.get("start")
		if s is Dictionary and (s as Dictionary).has("position"):
			return {"position": DataFiles.to_vec2(s.position), "yaw": float(s.get("yaw", 0.0))}
	return {}


func _run_screenshot() -> void:
	if _args.has("player"):
		var p: PackedStringArray = _args.player.split(",")
		player.global_position = Vector3(float(p[0]), 0.1, float(p[1]))
		player.snap_camera()
	if _args.has("yaw"):
		player.pivot.rotation.y = deg_to_rad(float(_args.yaw))
	if _args.has("city-map"):
		session.turf_map.city_view = true
		session.turf_map.open()
	if _args.has("top-down"):
		player.top_down = true
	if _args.has("pitch"):
		player.pitch.rotation.x = deg_to_rad(float(_args.pitch))
	if _args.has("cam"):
		var c: PackedStringArray = _args.cam.split(",")
		_add_camera(Vector3(float(c[0]), float(c[1]), float(c[2])), Vector3(float(c[3]), float(c[4]), float(c[5])))
	match _args.get("view", "player"):
		"overview":
			_add_camera(Vector3(0, 105, 52), Vector3(0, 0, -30))
		"street":
			_add_camera(Vector3(-36, 9, 12), Vector3(-4, 1, 2))
	if _args.has("debug"):
		debug_overlay.toggle()
	if _args.has("day"):
		district.director.clock.day = int(_args.day)
	if _args.has("weather"):
		district.weather.hold(_args.weather)
		district.weather.rain = float(Weather.KINDS[_args.weather][0])
		district.weather.overcast = float(Weather.KINDS[_args.weather][1])
		district.weather.wind = float(Weather.KINDS[_args.weather][2])
		if _args.weather == "rain" or _args.has("wet"):
			district.weather.wet = 1.0
	if _args.has("drive") and district.vehicles.has(_args.drive):
		player.enter_vehicle(district.vehicles[_args.drive])
	if _args.has("pause-menu"):
		pause_menu.open()
	if _args.has("edit-controls"):   # screenshots of the button editor (with --touch)
		get_tree().paused = true
		touch.begin_edit()
		if _args.has("edit-select"):
			touch._selected = str(_args["edit-select"])
		if _args.has("edit-remove"):
			touch.remove_button(str(_args["edit-remove"]))
		if _args.has("edit-picker"):
			touch._open_picker()
	if _args.has("safehouse-menu"):
		session.open_safehouse_menu()
	if _args.has("turf-map"):
		session.open_turf_map()
	var delay := float(_args.get("shot-delay", "6"))
	if _args.has("incident"):
		await get_tree().create_timer(maxf(delay - 3.0, 0.1)).timeout
		district.events.raise(_args.incident, player.global_position + Vector3(0, 0, -6), "you")
		delay = 3.0
	if _args.has("hustle"):
		await get_tree().create_timer(maxf(delay - 2.0, 0.1)).timeout
		_stage_hustle()
		delay = 1.5
	if _args.has("interior"):
		await get_tree().create_timer(maxf(delay - 1.0, 0.1)).timeout
		var id := str(_args.interior)
		if id != GameSession.SAFEHOUSE_ID and not session.dealing.is_venue(id):
			session.interiors.welcome(id)
		var why := session.interiors.enter(id)
		if not why.is_empty():
			print("interior: ", why)
		if _args.has("yaw"):
			player.pivot.rotation.y = deg_to_rad(float(_args.yaw))
			player.snap_camera()
		delay = 0.6
	if _args.has("tag"):
		await get_tree().create_timer(maxf(delay - 1.0, 0.1)).timeout
		session.turf._refresh_tags()
		for id in session.turf.tags:
			var d: Decal = session.turf.tags[id].decal
			if d and absf(d.global_basis.y.y) < 0.5:
				var n := d.global_basis.y
				_add_camera(d.global_position + n * 4.5 + Vector3(0, 0.4, 0) + d.global_basis.x * 1.5, d.global_position)
				break
		delay = 0.4
	if _args.has("aunty"):
		await get_tree().create_timer(maxf(delay - 1.0, 0.1)).timeout
		_stage_aunty_shot()
		delay = 0.3
	if _args.has("firefight") or _args.has("follow"):
		await get_tree().create_timer(maxf(delay - 3.0, 0.1)).timeout
		await _stage_police_shot(_args.has("firefight"))
		delay = 2.5 if _args.has("firefight") else 0.2
	await get_tree().create_timer(delay).timeout
	if _args.has("interact") and player.current_target:
		hud.show_message(player.current_target.interact(player))
		await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var path: String = _args.shot
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := get_viewport().get_texture().get_image().save_png(path)
	print("screenshot %s -> %s" % [path, error_string(err)])
	get_tree().quit()


## Screenshot staging: some stock, a few clients near the player (different moods), one ringing,
## and the phone open (unless --hustle=street, which shows the mood faces in the world).
func _stage_hustle() -> void:
	var d := session.dealing
	d.state.add_stock("weed", 6)
	d.state.add_stock("drink", 10)
	if not session.progression.completed_mission_ids.has("the_smokkie"):
		session.progression.completed_mission_ids.append("the_smokkie")
	session.missions.active["bankies"] = {"objective": 0, "count": 0.0, "seen": [], "started": d.minutes()}
	var near: Array = district.residents.values().filter(func(r): return not r.is_inside and d._could_be_client(r))
	near.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var moods := [90.0, 62.0, 40.0, 28.0]
	for i in mini(4, near.size()):
		d.on_chat(near[i].data.id)
		d.state.clients[near[i].data.id].mood = moods[i]
	if near.size() > 4:
		d.on_chat(near[4].data.id)
		d.state.clients[near[4].data.id].status = "lost"
		d.state.clients[near[4].data.id].rival = "Dune Cruisers"
	if not near.is_empty():
		var c: Dictionary = d.state.clients[near[0].data.id]
		d.state.call = {"npc": near[0].data.id, "product": c.product, "qty": 1, "place": str(c.home) + ":gate", "rings_until": d.minutes() + 30.0}
	if str(_args.hustle) != "street":
		session.toggle_phone()
	elif near.size() >= 2:
		var c0: Vector3 = near[0].global_position
		player.global_position = c0 + Vector3(2.0, 0.1, 1.5)
		_add_camera(c0 + Vector3(3.0, 2.4, 4.0), c0 + Vector3(0, 1.8, 0))


## Screenshot staging: frames the outdoor resident in a house dress with the most others nearby.
func _stage_aunty_shot() -> void:
	var outside := district.residents.values().filter(func(r): return not r.is_inside and not r.is_down() \
			and r.data.appearance().get("dress", false))
	var best: Resident = null
	var best_n := -1
	for r: Resident in outside:
		var n := outside.filter(func(o): return o.global_position.distance_to(r.global_position) < 10.0).size()
		if n > best_n:
			best_n = n
			best = r
	if best == null:
		return
	var f := best.global_basis.z
	_add_camera(best.global_position + f * 4.2 + best.global_basis.x * 1.4 + Vector3(0, 1.6, 0), best.global_position + Vector3(0, 1.0, 0))


## Screenshot staging: frames the officer nearest the player. With firefight, the player stands
## off against them at heat 3 (both aiming) and the camera looks across the two.
func _stage_police_shot(firefight: bool) -> void:
	var cop: Resident = null
	var best := INF
	for r: Resident in district.residents.values():
		if r.data.role == "police" and not r.is_inside and not r.is_down():
			var d := r.global_position.distance_to(player.global_position)
			if d < best:
				best = d
				cop = r
	if cop == null:
		return
	var side := cop.global_basis.x
	if firefight:
		player.global_position = cop.global_position + cop.global_basis.z * 8.0 + Vector3(0, 0.1, 0)
		player.snap_camera()
		var to := cop.global_position - player.global_position
		player.pivot.rotation.y = atan2(-to.x, -to.z)
		session.police.heat.add(3.0)
		cop.start_fight(player)
		player.model.set_weapon("pistol")
		player.model.draw_weapon(true)
		player.model.aiming = true
		var mid := (cop.global_position + player.global_position) * 0.5
		_add_camera(mid + side * 7.5 + Vector3(0, 2.4, 0), mid + Vector3(0, 1.0, 0))
	else:
		_add_camera(cop.global_position + cop.global_basis.z * 5.5 + side * 2.0 + Vector3(0, 1.8, 0), cop.global_position + Vector3(0, 1.1, 0))


## Prints frame/render statistics after the world has settled (windowed run needed for
## draw-call numbers; headless reports zeros for rendering).
func _run_profile() -> void:
	if _args.has("player"):
		var p: PackedStringArray = _args.player.split(",")
		player.global_position = Vector3(float(p[0]), 0.1, float(p[1]))
		player.snap_camera()
	if _args.has("yaw"):
		player.pivot.rotation.y = deg_to_rad(float(_args.yaw))
	if _args.has("hour"):
		district.director.clock.set_hour(float(_args.hour))
	await get_tree().create_timer(float(_args.get("shot-delay", "8"))).timeout
	var frames := 120
	var draw := 0
	var objs := 0
	var prims := 0
	var t0 := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		draw += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var frame_ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	print("PROFILE merge=%s" % district.merge_stats)
	print("PROFILE lod=%s lod_instances=%d nodes=%d draw_calls=%d objects=%d primitives=%d frame_ms=%.2f process_ms=%.3f physics_ms=%.3f" % [
		district.use_lod, district.lod_count, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		draw / frames, objs / frames, prims / frames, frame_ms,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	get_tree().quit()


func _add_camera(pos: Vector3, look_at_point: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = pos
	cam.look_at(look_at_point)
	cam.current = true


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var out := {}
	for a in args:
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out
