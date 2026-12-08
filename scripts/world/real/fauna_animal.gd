class_name FaunaAnimal
extends Node3D
## One bird, hen, cat or horse on the map (design/gdd/fauna_flora.md). Cosmetic: no collision, no effect on the simulation.
## It idles (pecks, looks about), wanders a few metres round its home along walks that stay clear of buildings and roads, and when
## the player comes close it flees: birds that fly take off in an arc and land on clear ground away from the player, walkers run.
## The model is one species root of assets/models/animals/fauna.glb whose parts (body, head, wing_l, wing_r, tail, leg_*) are
## turned here; the coat/plumage colour is a per-animal material shared by animals of the same colour.

enum State { IDLE, WALK, RUN, FLY, ROOST }

const MODEL_PATH := "res://assets/models/animals/fauna.glb"
const FLIGHT_SPEED := 5.5
const FLIGHT_HEIGHT := 5.5
const FLAP_RATE := 22.0
const FLEE_MIN := 9.0
const FLEE_MAX := 16.0
const SETTLE_TIME := 2.5       # after a scare an animal ignores the player for a moment so it never flickers between states

static var _template: Node3D
static var _materials: Dictionary = {}

var data: Dictionary = {}
var species := ""
var spec: Dictionary = {}
var ground: FaunaPlan.Ground
var state := State.IDLE
var max_step := 0.0            # largest move seen in one update (tests: no teleporting)
var flights := 0
var runs := 0

var _rng := RandomNumberGenerator.new()
var _pos := Vector2.ZERO       # on the ground plane
var _home := Vector2.ZERO
var _target := Vector2.ZERO
var _from := Vector2.ZERO
var _flight_t := 0.0
var _flight_len := 1.0
var _timer := 1.0
var _phase := 0.0
var _peck := 0.0
var _settle := 0.0
var _yaw := 0.0
var _parts := {}
var _rest := {}
var _clock := 0.0


func setup(p_data: Dictionary, p_ground: FaunaPlan.Ground) -> void:
	data = p_data
	species = str(data.species)
	spec = FaunaPlan.table().species[species]
	ground = p_ground
	name = str(data.id)
	_rng.seed = hash(str(data.id))
	_pos = data.at
	_home = data.home
	_yaw = float(data.yaw)
	_timer = _rng.randf_range(0.5, 4.0)
	_phase = _rng.randf() * TAU
	_build_model()
	_apply()


## The animal's position on the ground plane.
func ground_pos() -> Vector2:
	return _pos


func is_flying() -> bool:
	return state == State.FLY


func _build_model() -> void:
	if _template == null:
		var scene: PackedScene = load(MODEL_PATH)
		_template = scene.instantiate() as Node3D
	var src := _template.get_node_or_null(species)
	if src == null:
		return
	var model: Node3D = src.duplicate()
	model.position = Vector3.ZERO
	var s := float(spec.get("scale", 1.0))
	model.scale = Vector3.ONE * s
	add_child(model)
	for part in ["body", "head", "wing_l", "wing_r", "tail", "leg_l", "leg_r", "leg_fl", "leg_fr", "leg_bl", "leg_br"]:
		var n := model.get_node_or_null(species + "_" + part) as Node3D
		if n != null:
			_parts[part] = n
			_rest[part] = n.rotation
	_recolour(model, data.colour)


func _recolour(node: Node, colour: Color) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				if m != null and m.resource_name == "plumage":
					mi.set_surface_override_material(i, _coat(species, colour, m))
		_recolour(c, colour)


static func _coat(sp: String, colour: Color, base: Material) -> Material:
	var key := sp + colour.to_html(false)
	if not _materials.has(key):
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = colour
		_materials[key] = m
	return _materials[key]


## Who is near: `threat` is the player's position on the ground plane; `night` is 0 by day and 1 at night.
func step(delta: float, threat: Vector2, night: float) -> void:
	_clock += delta
	_settle = maxf(0.0, _settle - delta)
	var before := _pos
	var hidden := str(spec.night) == "roost" and night > 0.55
	if hidden != (state == State.ROOST):
		state = State.ROOST if hidden else State.IDLE
		visible = not hidden
		_timer = 1.0
	if state == State.ROOST:
		return
	if _settle <= 0.0 and state != State.FLY and state != State.RUN and threat.distance_to(_pos) < float(spec.flee):
		_scare(threat)
	match state:
		State.IDLE:
			_idle(delta)
		State.WALK:
			_move_to(delta, float(spec.walk), State.IDLE)
		State.RUN:
			_move_to(delta, float(spec.run), State.IDLE)
		State.FLY:
			_fly(delta)
	max_step = maxf(max_step, before.distance_to(_pos))
	_apply()


func _idle(delta: float) -> void:
	_timer -= delta
	_peck = maxf(0.0, _peck - delta)
	if _timer > 0.0:
		return
	if _rng.randf() < 0.45:
		_peck = _rng.randf_range(1.0, 2.5)
		_timer = _peck + _rng.randf_range(0.5, 2.0)
		return
	var to := pick_wander(_home, _pos, float(spec.range), ground, _rng)
	if to.x == INF:
		_timer = _rng.randf_range(2.0, 5.0)
		return
	_target = to
	_timer = _rng.randf_range(2.0, 6.0)
	state = State.WALK


## A clear spot within `reach` of `home` that can be walked to in a straight line from `from`; (INF, INF) when none is found.
static func pick_wander(home: Vector2, from: Vector2, reach: float, g: FaunaPlan.Ground, rng: RandomNumberGenerator) -> Vector2:
	for tries in 6:
		var p := home + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(1.0, reach)
		if g.is_clear(p) and g.walk_clear(from, p):
			return p
	return Vector2(INF, INF)


## Where a scared animal goes: for a flyer, a clear landing spot 9-16 m away roughly opposite the threat; for a walker, a spot 5-9 m
## away it can run to in a straight line. (INF, INF) when every try is blocked.
static func flee_target(at: Vector2, threat: Vector2, flies: bool, g: FaunaPlan.Ground, rng: RandomNumberGenerator) -> Vector2:
	var away := (at - threat).normalized()
	if away == Vector2.ZERO:
		away = Vector2.RIGHT.rotated(rng.randf() * TAU)
	for tries in 8:
		var dir := away.rotated(rng.randf_range(-1.0, 1.0) * (0.5 + 0.12 * tries))
		var dist := rng.randf_range(FLEE_MIN, FLEE_MAX) if flies else rng.randf_range(5.0, 9.0)
		var p := at + dir * dist
		if g.is_clear(p) and (flies or g.walk_clear(at, p)) and p.distance_to(threat) > at.distance_to(threat):
			return p
	return Vector2(INF, INF)


func _scare(threat: Vector2) -> void:
	var flies := bool(spec.fly)
	var to := flee_target(_pos, threat, flies, ground, _rng)
	_settle = SETTLE_TIME
	if to.x == INF:
		return
	_target = to
	_from = _pos
	if flies:
		state = State.FLY
		_flight_t = 0.0
		_flight_len = maxf(1.0, _pos.distance_to(to))
		flights += 1
	else:
		state = State.RUN
		runs += 1


func _move_to(delta: float, speed: float, then: State) -> void:
	var to := _target - _pos
	var d := to.length()
	var stride := speed * delta
	if d <= stride + 0.05:
		_pos = _target
		state = then
		_timer = _rng.randf_range(1.0, 4.0)
		return
	_pos += to / d * stride
	_yaw = lerp_angle(_yaw, atan2(to.x, to.y), minf(1.0, delta * 8.0))
	_phase += stride * (3.2 if species != "horse" else 1.6)


func _fly(delta: float) -> void:
	_flight_t += delta * FLIGHT_SPEED / _flight_len
	var t := minf(_flight_t, 1.0)
	_pos = _from.lerp(_target, t)
	var to := _target - _from
	_yaw = lerp_angle(_yaw, atan2(to.x, to.y), minf(1.0, delta * 10.0))
	if _flight_t >= 1.0:
		state = State.IDLE
		_timer = _rng.randf_range(2.0, 5.0)


func _height() -> float:
	if state != State.FLY:
		return 0.0
	return sin(minf(_flight_t, 1.0) * PI) * FLIGHT_HEIGHT


func _apply() -> void:
	position = Vector3(_pos.x, _height(), _pos.y)
	rotation.y = _yaw
	_pose()


func _pose() -> void:
	var flying := state == State.FLY
	var moving := state == State.WALK or state == State.RUN
	var swing := sin(_phase * 2.0) * (0.75 if state == State.RUN else 0.45)
	for leg in ["leg_l", "leg_r"]:
		_set_rot(leg, Vector3((swing if leg == "leg_l" else -swing) if moving else (0.9 if flying else 0.0), 0.0, 0.0))
	if _parts.has("leg_fl"):
		var s := swing if moving else 0.0
		_set_rot("leg_fl", Vector3(s, 0, 0))
		_set_rot("leg_br", Vector3(s, 0, 0))
		_set_rot("leg_fr", Vector3(-s, 0, 0))
		_set_rot("leg_bl", Vector3(-s, 0, 0))
	var flap := 0.9 + 0.7 * sin(_clock * FLAP_RATE) if flying else 0.0
	_set_rot("wing_l", Vector3(0, 0, flap))
	_set_rot("wing_r", Vector3(0, 0, -flap))
	var head := 0.0
	if state == State.IDLE and _peck > 0.0:
		head = 0.55 * maxf(0.0, sin(_clock * 7.0 + _phase))
	elif moving and not _parts.has("leg_fl"):
		head = 0.12 * sin(_phase * 2.0)
	_set_rot("head", Vector3(head, 0, 0))
	var tail_up := 0.15 if flying else 0.0
	var tail_sway := 0.12 * sin(_clock * 1.7 + _phase) if (_parts.has("leg_fl") and not flying) else 0.0
	_set_rot("tail", Vector3(tail_up, 0.0, tail_sway))


func _set_rot(part: String, add: Vector3) -> void:
	if _parts.has(part):
		(_parts[part] as Node3D).rotation = (_rest[part] as Vector3) + add
