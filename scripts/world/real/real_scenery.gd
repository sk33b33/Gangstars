class_name RealScenery
extends Node3D
## Scenery a car can knock down: street trees and shrubs, street lights, bollards, bins, benches. They are MultiMesh
## instances of the chunk builder (no physics bodies), so the check is one circle-against-car-footprint test per
## nearby item for the car the player drives. Fast enough: the item goes down (a tree or pole falls away from the car,
## small things tumble), the car loses speed and gets a dent, a crash sounds. Slower than the item's smash speed the
## item holds and stops the car (a thud) instead. Destroyed items stay destroyed when their map piece is rebuilt and in saves.
## Data: data/world/scenery.json. Design: design/gdd/destructible_scenery.md.

signal smashed(prop: String, at: Vector3, id: String)
signal thudded(prop: String, at: Vector3)
## A street lamp went out for good (the light pool drops it).
signal lamp_destroyed(at: Vector3)

enum Hit { NONE, SMASH, THUD }

const DATA_PATH := "res://data/world/scenery.json"
const CELL := 8.0                  # the lookup grid: a car only looks at the cells round it
const MIN_SPEED := 0.4             # m/s: a car that is not moving touches nothing
const WIRE_TOUCH := 0.5            # m: a wire span belongs to the pole it starts or ends within this distance of
const REACH := 6.0                 # items farther than this from the car are skipped

static var _table: Dictionary = {}

var player: Player
## The street traffic (set by the district): its cars knock scenery down too, whatever it is.
var traffic: RealTraffic
var destroyed := {}                # id -> true
var smashes := 0
var thuds := 0
var wires_cut := 0                 # spans of power line that came down with a pole
var _grid := {}                    # Vector2i -> Array of entries
var _chunks := {}                  # chunk key -> Array of entries
var _debris: Array[Node3D] = []
## The game's sound (AudioDirector), set by GameSession; a crash is silent without it.
var audio: Node


static func table() -> Dictionary:
	if _table.is_empty():
		var d: Variant = DataFiles.load_json(DATA_PATH)
		_table = d if d is Dictionary else {"props": {}, "car": {"half_length": 2.1, "half_width": 0.95}, "debris": {"seconds": 10.0, "max": 24, "fall_seconds": 0.75}}
	return _table


static func spec(prop: String) -> Dictionary:
	return table().props.get(prop, {})


## A stable name for an item: its kind of prop and where it stands, to the decimetre.
static func item_id(prop: String, at: Vector2) -> String:
	return "%s@%d,%d" % [prop, roundi(at.x * 10.0), roundi(at.y * 10.0)]


## Does a car at `speed_kmh` break this prop (SMASH), bounce off it (THUD) or ignore it (NONE, not moving)?
static func outcome(prop: String, speed_kmh: float) -> int:
	var s := spec(prop)
	if s.is_empty() or absf(speed_kmh) < MIN_SPEED * 3.6:
		return Hit.NONE
	return Hit.SMASH if absf(speed_kmh) >= float(s.smash_kmh) else Hit.THUD


## How far the car must move to be clear of a round item at `at` (radius r): zero if they do not touch, else the
## shortest push (a Vector2 in map metres). The car is a rectangle `hl` long and `hw` wide (half sizes) facing `fwd`.
static func push_out(car_at: Vector2, fwd: Vector2, hl: float, hw: float, at: Vector2, r: float) -> Vector2:
	var side := Vector2(-fwd.y, fwd.x)
	var d := at - car_at
	var lf := d.dot(fwd)
	var ls := d.dot(side)
	var cf := clampf(lf, -hl, hl)
	var cs := clampf(ls, -hw, hw)
	var off := Vector2(lf - cf, ls - cs)
	var dist := off.length()
	if dist >= r:
		return Vector2.ZERO
	if dist > 0.0001:   # the item's centre is outside the car: slide the car away from the nearest point
		var n := (fwd * off.x + side * off.y) / dist
		return -n * (r - dist)
	# the centre is inside the car: leave by the nearest side
	var gaps := [hl - lf, hl + lf, hw - ls, hw + ls]
	var best := 0
	for i in 4:
		if gaps[i] < gaps[best]:
			best = i
	var dirs := [-fwd, fwd, -side, side]
	return dirs[best] * (float(gaps[best]) + r)


func _ready() -> void:
	name = "Scenery"


## Chunk builder output for a built piece: [{prop, idx, at, xf}] (the item is MultiMesh instance `idx` of Props_<prop>).
func register_chunk(key: Vector2i, node: Node3D, list: Array) -> void:
	unregister_chunk(key)
	var entries: Array = []
	for rec: Dictionary in list:
		var mmi := node.get_node_or_null("Props_" + str(rec.prop)) as MultiMeshInstance3D
		if mmi == null:
			continue
		var e := {"id": item_id(rec.prop, rec.at), "prop": rec.prop, "idx": int(rec.idx), "at": rec.at, "xf": rec.xf, "mmi": mmi, "r": float(spec(rec.prop).get("radius", 0.3)), "key": key}
		entries.append(e)
		if bool(spec(rec.prop).get("passive", false)):   # a wire: it goes when its pole does, nothing hits it
			e["passive"] = true
		elif destroyed.has(e.id):
			_hide(e)
		else:
			var cell := _cell(rec.at)
			if not _grid.has(cell):
				_grid[cell] = []
			_grid[cell].append(e)
	_chunks[key] = entries
	for e: Dictionary in entries:
		if e.get("hidden", false) and _is_power_pole(e.prop):
			_sever(e)


func unregister_chunk(key: Vector2i) -> void:
	for e: Dictionary in _chunks.get(key, []):
		var cell := _cell(e.at)
		if _grid.has(cell):
			(_grid[cell] as Array).erase(e)
	_chunks.erase(key)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _hide(e: Dictionary) -> void:
	e["hidden"] = true   # (the renderer cannot be read back in a headless run, so the item remembers)
	var mmi: MultiMeshInstance3D = e.mmi
	if is_instance_valid(mmi) and e.idx < mmi.multimesh.instance_count:
		mmi.multimesh.set_instance_transform(e.idx, Transform3D(Basis.from_scale(Vector3.ZERO), (e.xf as Transform3D).origin))


static func _is_power_pole(prop: String) -> bool:
	return prop == PowerPoleMesh.PREFIX or prop.begins_with(PowerPoleMesh.PREFIX + "_")


## A pole is down: the spans of wire strung from it go too (and any sneaker hanging on them). A span runs from its origin along
## its local z, whose length is its scale.
func _sever(pole: Dictionary) -> void:
	var spans: Array = []
	for e: Dictionary in _chunks.get(pole.key, []):
		if e.prop != PowerPoleMesh.SPAN or e.get("hidden", false):
			continue
		var xf: Transform3D = e.xf
		var a := Vector2(xf.origin.x, xf.origin.z)
		var b := a + Vector2(xf.basis.z.x, xf.basis.z.z)
		if a.distance_to(pole.at) < WIRE_TOUCH or b.distance_to(pole.at) < WIRE_TOUCH:
			_hide(e)
			wires_cut += 1
			spans.append([a, b])
	for e: Dictionary in _chunks.get(pole.key, []):
		if e.prop != PowerPoleMesh.SNEAKER or e.get("hidden", false):
			continue
		for ab: Array in spans:
			if (e.at as Vector2).distance_to((ab[0] + ab[1]) * 0.5) < WIRE_TOUCH:
				_hide(e)
				break


func is_destroyed(id: String) -> bool:
	return destroyed.has(id)


func destroyed_ids() -> Array:
	return destroyed.keys()


## Ids from a saved game: they are hidden as their pieces are built, and the lights of the lamps among them go out.
func load_ids(ids: Array) -> void:
	for id in ids:
		destroyed[str(id)] = true
		if str(id).begins_with("street_lamp@"):
			var xy := str(id).substr(12).split(",")
			if xy.size() == 2:
				lamp_destroyed.emit(Vector3(float(xy[0]) / 10.0, StreetLampMesh.HEAD_Y, float(xy[1]) / 10.0))
	for key: Vector2i in _chunks:
		for e: Dictionary in _chunks[key]:
			if destroyed.has(e.id):
				_hide(e)
				if _is_power_pole(e.prop):
					_sever(e)
				var cell := _cell(e.at)
				if _grid.has(cell):
					(_grid[cell] as Array).erase(e)


func _physics_process(_delta: float) -> void:
	if player != null and player.is_driving() and player.vehicle != null:
		check_car(player.vehicle)
	if traffic != null:
		for car: RealCar in traffic.cars:
			if is_instance_valid(car):
				check_traffic(car)


## A traffic car ploughing into something: it breaks whatever it touches (the AI cars crawl, so no thud) and loses a little speed.
func check_traffic(car: RealCar) -> int:
	if absf(car.speed) < MIN_SPEED:
		return 0
	var c: Dictionary = table().car
	var spares: Array = table().get("traffic_spares", [])   # lamps, poles and posts the AI cars never knock down (they would darken the streets)
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var fwd := Vector2(sin(car.rotation.y), cos(car.rotation.y))
	var cell := _cell(pos)
	var broke := 0
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var list: Array = _grid.get(cell + Vector2i(dx, dz), [])
			for i in range(list.size() - 1, -1, -1):
				var e: Dictionary = list[i]
				if spares.has(str(spec(e.prop).get("kind", ""))) or push_out(pos, fwd, float(c.half_length), float(c.half_width), e.at, e.r) == Vector2.ZERO:
					continue
				_smash(e, car, fwd)
				list.remove_at(i)
				broke += 1
	return broke


## Tests the car against the items round it; breaks or bounces off what it touches. Returns how many it broke.
func check_car(car: DrivableCar) -> int:
	var speed_kmh := car.speed * 3.6
	if absf(car.speed) < MIN_SPEED:
		return 0
	var c: Dictionary = table().car
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var fwd := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
	var cell := _cell(pos)
	var broke := 0
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var list: Array = _grid.get(cell + Vector2i(dx, dz), [])
			for i in range(list.size() - 1, -1, -1):
				var e: Dictionary = list[i]
				var push := push_out(pos, fwd, float(c.half_length), float(c.half_width), e.at, e.r)
				if push == Vector2.ZERO:
					continue
				match outcome(e.prop, speed_kmh):
					Hit.SMASH:
						_smash(e, car, fwd * signf(car.speed))
						list.remove_at(i)
						broke += 1
					Hit.THUD:
						_thud(e, car, push)
						pos += push
	return broke


func _smash(e: Dictionary, car: Node3D, dir: Vector2) -> void:
	var s := spec(e.prop)
	destroyed[e.id] = true
	smashes += 1
	_hide(e)
	car.speed *= float(s.slow)
	VehicleLibrary.hit(car.body, float(s.dent))
	var at3 := Vector3(e.at.x, 0.0, e.at.y)
	_fall(e, Vector3(dir.x, 0.0, dir.y), s)
	if _is_power_pole(e.prop):
		_sever(e)
	if str(e.prop) == "street_lamp":
		lamp_destroyed.emit(Vector3(e.at.x, StreetLampMesh.HEAD_Y, e.at.y))
	_play("crash", at3 + Vector3(0, 1.0, 0), -3.0 if str(s.kind) in ["tree", "pole", "post"] else -8.0, 1.2 if str(s.kind) == "small" else 1.0)
	smashed.emit(e.prop, at3, e.id)


func _thud(e: Dictionary, car: DrivableCar, push: Vector2) -> void:
	thuds += 1
	car.global_position += Vector3(push.x, 0.0, push.y)
	car.speed = 0.0
	VehicleLibrary.hit(car.body, 0.5)
	var at3 := Vector3(e.at.x, 0.0, e.at.y)
	_play("crash", at3 + Vector3(0, 1.0, 0), -12.0, 0.7)
	thudded.emit(e.prop, at3)


func _play(sound: String, at: Vector3, volume: float, pitch: float) -> void:
	if audio != null and audio.has_method("play_at"):
		audio.play_at(sound, at, volume, pitch)


## The knocked-down item: a copy of its mesh that tips over (trees, poles, posts) or tumbles away (small things), then goes.
func _fall(e: Dictionary, dir: Vector3, s: Dictionary) -> void:
	var mmi: MultiMeshInstance3D = e.mmi
	if not is_instance_valid(mmi):
		return
	var d: Dictionary = table().debris
	var piece := Node3D.new()
	piece.name = "Fallen_" + str(e.prop)
	var mi := MeshInstance3D.new()
	mi.mesh = mmi.multimesh.mesh
	piece.add_child(mi)
	add_child(piece)
	piece.transform = e.xf
	if dir.length() < 0.01:
		dir = Vector3.FORWARD
	var axis := Vector3.UP.cross(dir).normalized()
	var base: Basis = (e.xf as Transform3D).basis
	var fall := float(d.fall_seconds)
	var tween := piece.create_tween()
	var kind := str(s.kind)
	if kind == "small" or kind == "shrub":
		var away: Vector3 = piece.position + dir * (3.0 if kind == "small" else 0.6)
		tween.set_parallel(true)
		tween.tween_property(piece, "position", away, fall * 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(piece, "basis", Basis(axis, TAU * (1.0 if kind == "small" else 0.2)) * base, fall)
		if kind == "shrub":
			tween.tween_property(piece, "scale", Vector3(1.0, 0.2, 1.0), fall)
	else:
		tween.tween_property(piece, "basis", Basis(axis, deg_to_rad(86.0)) * base, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_debris.append(piece)
	while _debris.size() > int(d.max):
		var old: Node3D = _debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	get_tree().create_timer(float(d.seconds)).timeout.connect(func():
		_debris.erase(piece)
		if is_instance_valid(piece):
			piece.queue_free())
	_burst(piece.position, kind)


## A puff of leaves (trees and shrubs) or dust and sparks (the rest) where an item went down.
func _burst(at: Vector3, kind: String) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -6.0, 0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#5f9a46") if kind in ["tree", "shrub"] else Color("#c9b99a")
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	p.mesh = quad
	p.position = at + Vector3(0, 1.0, 0)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())


func debris_count() -> int:
	return _debris.size()


func tracked_count() -> int:
	var n := 0
	for k: Vector2i in _chunks:
		n += (_chunks[k] as Array).size()
	return n
