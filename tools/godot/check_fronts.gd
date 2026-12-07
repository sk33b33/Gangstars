extends SceneTree
## Dev: does every game house of a district stand on a real house with a front door? godot --headless --path . -s tools/godot/check_fronts.gd -- res://data/houses/lentegeur_houses.json
func _initialize() -> void:
	var file := "res://data/houses/lentegeur_houses.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("res://"):
			file = a
	var data := RealDistrictData.new()
	data.load_meta()
	var reg := HouseRegistry.load_file(file)
	var bad := []
	for id in reg.order:
		var h := reg.get_house(id)
		if data.house_front(h.real_id).is_empty():
			bad.append(id)
	print("FRONTS errors ", reg.errors, " houses ", reg.order.size(), " without a front: ", bad)
	quit()
