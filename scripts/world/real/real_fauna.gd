class_name RealFauna
extends Node3D
## The animals of the whole Mitchells Plain map (design/gdd/fauna_flora.md). Each map piece that loads gets a deterministic plan
## (FaunaPlan: which animals live where); only animals within `spawn_radius` of the player exist as nodes, and at most `active_cap`
## of them (less on the phone). Animals far from the player update every third frame; hidden roosting birds cost nothing.

signal spawned(animal: FaunaAnimal)

const FAR_DISTANCE := 35.0
const FAR_EVERY := 3
const SCAN_EVERY := 0.5

var real: RealWorld
var focus: Node3D
var day_night: DayNight
var density := 1.0
var cap := 48
var spawn_radius := 90.0
var despawn_radius := 125.0

var plans := {}            # piece key -> {animals: Array, ground: FaunaPlan.Ground}
var active := {}           # animal id -> FaunaAnimal
var _queue: Array[Vector2i] = []
var _since_scan := 0.0
var _frame := 0
var _carry := {}           # animal id -> delta skipped while it was far


func setup(p_real: RealWorld, p_focus: Node3D, p_day_night: DayNight, phone: bool) -> void:
	real = p_real
	focus = p_focus
	day_night = p_day_night
	var t := FaunaPlan.table()
	var tier := "phone" if phone else "desktop"
	cap = int((t.get("active_cap", {}) as Dictionary).get(tier, cap))
	density = float((t.get("density", {}) as Dictionary).get(tier, density))
	spawn_radius = float(t.get("spawn_radius", spawn_radius))
	despawn_radius = float(t.get("despawn_radius", despawn_radius))
	real.chunk_loaded.connect(_on_chunk_loaded)
	real.chunk_unloaded.connect(_on_chunk_unloaded)
	for key: Vector2i in real.loaded:
		_queue.append(key)


func _on_chunk_loaded(key: Vector2i) -> void:
	if not _queue.has(key):
		_queue.append(key)


func _on_chunk_unloaded(key: Vector2i) -> void:
	_queue.erase(key)
	var plan: Dictionary = plans.get(key, {})
	for a: Dictionary in plan.get("animals", []):
		_despawn(str(a.id))
	plans.erase(key)


## Plans one queued piece now; false when the queue is empty. (One per frame in the game; tests call it in a loop.)
func plan_next() -> bool:
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		if not real.loaded.has(key) or plans.has(key):
			continue
		var ground := FaunaPlan.ground_of(real.data, key)
		plans[key] = {"animals": FaunaPlan.plan(key, real.data.load_chunk(key), ground, density), "ground": ground}
		return true
	return false


func planned_count() -> int:
	var n := 0
	for k: Vector2i in plans:
		n += (plans[k].animals as Array).size()
	return n


func _process(delta: float) -> void:
	plan_next()
	if focus == null:
		return
	_since_scan += delta
	if _since_scan >= SCAN_EVERY:
		_since_scan = 0.0
		scan()
	update(delta)


## Brings animals near the player to life and sends those left behind away.
func scan() -> void:
	var at := Vector2(focus.global_position.x, focus.global_position.z)
	for id: String in active.keys():
		var a: FaunaAnimal = active[id]
		if a.ground_pos().distance_to(at) > despawn_radius:
			_despawn(id)
	if active.size() >= cap:
		return
	for k: Vector2i in plans:
		for rec: Dictionary in plans[k].animals:
			if active.size() >= cap:
				return
			if active.has(rec.id) or (rec.at as Vector2).distance_to(at) > spawn_radius:
				continue
			_spawn(rec, plans[k].ground)


func _spawn(rec: Dictionary, ground: FaunaPlan.Ground) -> FaunaAnimal:
	var a := FaunaAnimal.new()
	add_child(a)
	a.setup(rec, ground)
	active[str(rec.id)] = a
	spawned.emit(a)
	return a


func _despawn(id: String) -> void:
	var a: FaunaAnimal = active.get(id)
	if a == null:
		return
	active.erase(id)
	_carry.erase(id)
	a.queue_free()


func update(delta: float) -> void:
	_frame += 1
	var at := Vector2(focus.global_position.x, focus.global_position.z)
	var night := day_night.night_amount() if day_night != null else 0.0
	var i := 0
	for id: String in active:
		var a: FaunaAnimal = active[id]
		i += 1
		if a.ground_pos().distance_to(at) > FAR_DISTANCE and (_frame + i) % FAR_EVERY != 0:
			_carry[id] = float(_carry.get(id, 0.0)) + delta
			continue
		a.step(delta + float(_carry.get(id, 0.0)), at, night)
		_carry.erase(id)
