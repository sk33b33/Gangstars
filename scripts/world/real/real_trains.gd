class_name RealTrains
extends Node3D
## Trains on the real railway (rails.json "lines"): now and then a train of 4-7 carriages comes along the nearest track,
## dips through the cuttings under the road bridges, slows through stations, blows its horn as it nears the player and sounds
## the station chime as it passes a platform. Only trains near the player exist (they are built when they start and freed when
## they are far or have run off the track). They do not collide: the line is mostly out of the way.
## Rules in TrainPlan (data/world/trains.json). Design: design/gdd/trains.md.

signal horn_blown(at: Vector3)
signal chime_rang(at: Vector3)

const BODY := Vector3(2.9, 3.0, 1.0)   # x across, y high; z (length) comes from the data
const BODIES := ["#c9ccd1", "#b9bcc2", "#c4c7cc"]
const STRIPE := "#2f5fa8"
const ENDS := "#e0b625"
const GLASS := "#262b33"

var player: Node3D
var audio: Node
var enabled := true
var lines: Array = []
var lens: Array = []
var stations := PackedVector2Array()
var sites: Array = []
var tuning := {}
var trains: Array[Dictionary] = []
var spawned := 0
var rng := RandomNumberGenerator.new()
var _countdown := 0.0
var _stride := 0.0


func setup(rails: Dictionary, p_player: Node3D) -> void:
	player = p_player
	lines = rails.get("lines", [])
	stations = rails.get("stations", PackedVector2Array())
	sites = rails.get("bridges", [])
	tuning = rails.get("tuning", {})
	lens = lines.map(func(l): return TrainPlan.lengths(l))
	rng.seed = 20261207
	_countdown = float(TrainPlan.table().first_after)


func _physics_process(delta: float) -> void:
	if not enabled or player == null or lines.is_empty():
		return
	_countdown -= delta
	if _countdown <= 0.0:
		_countdown = rng.randf_range(float(TrainPlan.table().gap_seconds[0]), float(TrainPlan.table().gap_seconds[1]))
		if trains.size() < int(TrainPlan.table().max_trains):
			spawn_now()
	for i in range(trains.size() - 1, -1, -1):
		if not advance(trains[i], delta):
			_remove(i)


## Starts a train on the track nearest to the player (false when no track is near, or too many trains already run).
func spawn_now() -> bool:
	if trains.size() >= int(TrainPlan.table().max_trains):
		return false
	var at := Vector2(player.global_position.x, player.global_position.z)
	var taken: Array = trains.map(func(t): return t.line)
	var start := TrainPlan.pick(lines, lens, at, rng, taken)
	if start.is_empty():
		return false
	var t := TrainPlan.table()
	var n_cars := rng.randi_range(int(t.cars[0]), int(t.cars[1]))
	var train := {"line": int(start.line), "s": float(start.s), "dir": float(start.dir), "speed": 0.0, "cruise": rng.randf_range(float(t.speed[0]), float(t.speed[1])),
		"cars": [], "horn": false, "chimed": {}, "node": Node3D.new(), "length": n_cars * (float(t.car_length) + float(t.car_gap))}
	var root: Node3D = train.node
	root.name = "Train_%d" % spawned
	add_child(root)
	for k in n_cars:
		var car := _build_car(k == 0, k == n_cars - 1)
		root.add_child(car)
		(train.cars as Array).append(car)
	var p := _rumble()
	root.add_child(p)
	train["rumble"] = p
	trains.append(train)
	spawned += 1
	place(train)
	return true


## Moves a train along its track. False when it has gone: run off the end, or far from the player.
func advance(train: Dictionary, delta: float) -> bool:
	var line: PackedVector2Array = lines[train.line]
	var l: PackedFloat32Array = lens[train.line]
	var head := TrainPlan.at(line, l, float(train.s))[0] as Vector2
	var target := TrainPlan.target_speed(float(train.cruise), stations, line, l, head)
	train.speed = move_toward(float(train.speed), target, (2.5 if target < float(train.speed) else 1.2) * delta)
	train.s = float(train.s) + float(train.dir) * float(train.speed) * delta
	var total := l[l.size() - 1]
	var tail: float = float(train.s) - float(train.dir) * float(train.length)
	var off_end: bool = (float(train.dir) > 0.0 and tail > total) or (float(train.dir) < 0.0 and tail < 0.0)
	var from_player := Vector2(player.global_position.x, player.global_position.z).distance_to(head)
	if off_end or from_player > float(TrainPlan.table().keep_range):
		return false
	place(train)
	_signals(train, head, from_player)
	return true


## Puts each carriage on the track: the lead at the train's distance, the others behind it, tilted to follow the bends.
func place(train: Dictionary) -> void:
	var line: PackedVector2Array = lines[train.line]
	var l: PackedFloat32Array = lens[train.line]
	var t := TrainPlan.table()
	var pitch := float(t.car_length) + float(t.car_gap)
	var cars: Array = train.cars
	for k in cars.size():
		var mid := float(train.s) - float(train.dir) * (pitch * k + float(t.car_length) * 0.5)
		var here := TrainPlan.at(line, l, mid)
		var p: Vector2 = here[0]
		var d: Vector2 = here[1] * float(train.dir)
		var car: Node3D = cars[k]
		car.position = Vector3(p.x, -TrainPlan.depth(sites, p, tuning), p.y)
		car.rotation = Vector3(0.0, atan2(d.x, d.y), 0.0)
	var head: Vector2 = TrainPlan.at(line, l, float(train.s))[0]
	(train.node as Node3D).set_meta("head", head)


func _signals(train: Dictionary, head: Vector2, from_player: float) -> void:
	var t := TrainPlan.table()
	if not train.horn and from_player < float(t.horn_range):
		train.horn = true
		_play("train_horn", Vector3(head.x, 3.0, head.y), -2.0)
		horn_blown.emit(Vector3(head.x, 3.0, head.y))
	for i in stations.size():
		if not train.chimed.has(i) and stations[i].distance_to(head) < float(t.station_range) * 0.6 and float(TrainPlan.nearest(lines[train.line], lens[train.line], stations[i])[1]) < float(t.station_off_line):
			train.chimed[i] = true
			_play("station_chime", Vector3(stations[i].x, 3.0, stations[i].y), 0.0)
			chime_rang.emit(Vector3(stations[i].x, 3.0, stations[i].y))


func _play(sound: String, at: Vector3, volume: float) -> void:
	if audio != null and audio.has_method("play_at"):
		audio.play_at(sound, at, volume, 1.0)


func _remove(i: int) -> void:
	var train: Dictionary = trains[i]
	trains.remove_at(i)
	if is_instance_valid(train.node):
		(train.node as Node3D).queue_free()


func clear() -> void:
	for i in range(trains.size() - 1, -1, -1):
		_remove(i)


func _rumble() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = AudioBank.get_stream("train_rumble")
	p.unit_size = 25.0
	p.max_distance = float(TrainPlan.table().rumble_range)
	p.volume_db = -3.0
	p.autoplay = true
	if AudioServer.get_bus_index(&"SFX") >= 0:
		p.bus = &"SFX"
	return p


## One carriage: silver body with a blue stripe and dark windows, yellow ends (the lead and the last one are the cab cars).
func _build_car(lead: bool, last: bool) -> Node3D:
	var len := float(TrainPlan.table().car_length)
	var car := Node3D.new()
	var body_color: String = BODIES[rng.randi() % BODIES.size()]
	_box(car, Vector3(BODY.x, BODY.y, len), Vector3(0, 0.9 + BODY.y * 0.5, 0), body_color)
	_box(car, Vector3(BODY.x + 0.02, 0.35, len + 0.02), Vector3(0, 1.45, 0), STRIPE)
	for sx: float in [-1.0, 1.0]:
		_box(car, Vector3(0.04, 0.8, len - 2.0), Vector3(sx * (BODY.x * 0.5 + 0.01), 3.0, 0), GLASS)
	_box(car, Vector3(BODY.x - 0.5, 0.25, len - 1.0), Vector3(0, 0.9 + BODY.y + 0.12, 0), "#9fa3a9")   # roof
	_box(car, Vector3(BODY.x - 0.4, 0.6, len - 1.0), Vector3(0, 0.55, 0), "#3a3d42")   # undercarriage
	if lead or last:
		var z := len * 0.5 * (1.0 if lead else -1.0)
		_box(car, Vector3(BODY.x, BODY.y, 0.1), Vector3(0, 0.9 + BODY.y * 0.5, z), ENDS)
		_box(car, Vector3(1.2, 0.8, 0.12), Vector3(0, 3.1, z + (0.05 if lead else -0.05)), GLASS)
	return car


func _box(parent: Node3D, size: Vector3, at: Vector3, color: String) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = PixelMaterials.flat(Color(color))
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
