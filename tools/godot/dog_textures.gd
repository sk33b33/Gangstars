extends SceneTree
## Step 1 of the dog build (see tools/godot/build_dogs.gd): saves each supplied dog's colour texture, shrunk to 1024, as a PNG in
## assets/models/animals/dogs/ so Godot imports it (VRAM-compressed) before step 2 builds the skinned scenes.
const SOURCES := {"lab": "res://art/source/dog_supplied.glb", "rottweiler": "res://art/source/rottweiler_supplied.glb", "lab_lying": "res://art/source/lab_lying_supplied.glb"}
const SIZE := 1024


func _initialize() -> void:
	for key: String in SOURCES:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(SOURCES[key], st) != OK:
			printerr("T cannot read ", SOURCES[key])
			continue
		var root3 := doc.generate_scene(st)
		for mi in root3.find_children("*", "MeshInstance3D", true, false):
			var mat := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
			if mat == null or mat.albedo_texture == null:
				continue
			var img := mat.albedo_texture.get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGB8)
			img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			print("T ", key, " ", img.save_png("res://assets/models/animals/dogs/%s.png" % key))
			break
		root3.free()
	quit()
