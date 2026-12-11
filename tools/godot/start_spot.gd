extends SceneTree
## Works out where a new game puts Remy and his car for data/districts/starter.json ("start" and the "car_player" parked car):
## on the pavement of the street in front of his house, facing the house, his car in the parking lane beside him.
## Run:  godot --headless --path . --script tools/godot/start_spot.gd
## It prints the numbers to paste into the data. Remy's house is the real building "h_-1_-1_47" (the house with the gate number 1).

const HOUSE := "h_-1_-1_47"
const CAR_LANE := 1.75        # metres from the road's centreline to the car's middle (a 6 m street: the car's far side is 0.35 m inside the kerb)
const PAVEMENT := 3.4         # from the centreline to where Remy stands: just over the kerb (a 6 m street is 3.0 m from its centre to the kerb)
const CAR_BACK := 3.2         # how far along the street the car is, behind Remy's spot


func _initialize() -> void:
	var data := RealDistrictData.new()
	data.load_meta()
	data.story[HOUSE] = 1
	var front := data.house_front(HOUSE)
	var mid: Vector2 = front.mid
	var road := data.nearest_street(mid)
	var best: float = road.d
	var t: Vector2 = road.t      # along the street
	var u: Vector2 = (mid - road.c).normalized()         # from the street to the house
	var remy: Vector2 = road.c + u * PAVEMENT
	var car: Vector2 = road.c + u * CAR_LANE - t * CAR_BACK
	var yaw := rad_to_deg(atan2(-u.x, -u.y))
	var rot := rad_to_deg(atan2(t.x, t.y)) - 90.0
	print("START street %s (%.1f m wide, %.1f m pavement), house %.2f m from it" % [road.name, road.w, road.s, best])
	print("START remy position [%.2f, %.2f] yaw %.1f" % [remy.x, remy.y, yaw])
	print("START car position [%.2f, %.2f] rot %.1f (it faces along the street, on the house side: traffic here keeps left)" % [car.x, car.y, rot])
	quit()
