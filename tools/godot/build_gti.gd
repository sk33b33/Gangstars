extends SceneTree
## Builds Remy's car, assets/models/vehicles/gti.glb, from the 1976 Volkswagen Golf GTI Mk1 the owner supplied
## (art/source/vw_golf_gti_mk1.glb, 131 meshes / 49 000 triangles, CC BY-NC-SA, see docs/THIRD_PARTY.md).
##
## Run headless:  godot --headless --path . --script tools/godot/build_gti.gd
## (Blender is not needed: the source is plain triangles and Godot can write glTF.)
##
## The model "gti" follows the conventions of VehicleLibrary (the Sierra's): one body mesh "gti" with a surface per ROLE material
## (paint, glass, headlight, taillight, indicator_L/R: VehicleLibrary swaps these; trim, chrome, interior are fixed), one wheel "gti_tyre"
## (tyre, disc, brake and rim; axle along X, outer face +X), and empties under the body: gti_axle_0..3 (front pair first, +X first),
## gti_plate_front/rear, gti_seat_0..3 (driver first, -X: right-hand drive), gti_steer, gti_wiper_0/1. Front is +Z, ground is y = 0,
## the wheelbase is centred on z = 0. The engine, underside and steering wheel (Godot turns its own) are left out.
## It prints the numbers VehicleDetail.DIMS needs.

const SRC := "res://art/source/vw_golf_gti_mk1.glb"
const OUT := "res://assets/models/vehicles/gti.glb"
const NAME := "gti"

const DROP := ["vM_Engine_Max1", "vM_Chassis_Max1"]
const TRIM := ["vM_Opaque_PlasticRoughBlack_Max1", "vM_Opaque_PlasticSmoothBlack_Max1", "vM_CarPaint_Trim_CarbonA_Max1",
	"vM_CarPaint_Trim_PlasticRoughBlack_Max1", "vM_CarPaint_Trim_PlasticSmoothBlack_Max1"]
const CHROME := ["vM_Opaque_ChromeSmooth_Max1", "vM_Opaque_AluminumSmooth_Max1", "vM_Opaque_NickelSmooth_Max1", "vM_Opaque_NickelRough_Max1",
	"vM_Badge_Max1", "vM_LightBucket_Max_002", "vM_GlassOpaque_Mirror_Max1"]
const WHEEL_PARTS := ["tire", "disk", "breaks"]
const RIM_PARTS := ["vM_Rim_Main_Max1", "vM_Rim_Secondary_Max1"]


class Tri:
	var v: PackedVector3Array
	var n: PackedVector3Array
	var uv: PackedVector2Array


func _mat(name: String, c: Color, metal := 0.0, rough := 0.7, alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Every triangle of every surface in the file: {mat, part, tri}.
func _triangles(root: Node) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			var arrays := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var t := mi.get_parent().name if mi.get_parent() else mi.name
			for i in range(0, idx.size(), 3):
				var tr := Tri.new()
				for k in 3:
					var j := idx[i + k]
					tr.v.append(vs[j])
					tr.n.append(ns[j] if j < ns.size() else Vector3.UP)
					tr.uv.append(uvs[j] if j < uvs.size() else Vector2.ZERO)
				out.append({"mat": mat.resource_name if mat else "", "part": String(t), "tri": tr})
	return out


func _centre(t: Tri) -> Vector3:
	return (t.v[0] + t.v[1] + t.v[2]) / 3.0


func _box(tris: Array) -> AABB:
	var box := AABB()
	var first := true
	for d in tris:
		for v: Vector3 in d.tri.v:
			if first:
				box = AABB(v, Vector3.ZERO)
				first = false
			else:
				box = box.expand(v)
	return box


## Moves every vertex by `xf` (a mirror flips the winding so faces still face out).
func _apply(tris: Array, xf: Transform3D) -> void:
	var flip := xf.basis.determinant() < 0.0
	for d in tris:
		var t: Tri = d.tri
		for k in 3:
			t.v[k] = xf * t.v[k]
			t.n[k] = (xf.basis * t.n[k]).normalized()
		if flip:
			t.v = PackedVector3Array([t.v[0], t.v[2], t.v[1]])
			t.n = PackedVector3Array([t.n[0], t.n[2], t.n[1]])
			t.uv = PackedVector2Array([t.uv[0], t.uv[2], t.uv[1]])


## One surface per role, in the order given.
func _mesh(groups: Dictionary, mats: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for role: String in groups:
		var list: Array = groups[role]
		if list.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t: Tri in list:
			for k in 3:
				st.set_normal(t.n[k])
				st.set_uv(t.uv[k])
				st.add_vertex(t.v[k])
		st.index()
		st.set_material(mats[role])
		st.commit(mesh)
	return mesh


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(SRC), state)
	var all := _triangles(doc.generate_scene(state))
	# Orientation: front = +Z (where the headlights are), driver on -X (right-hand drive, like every car here).
	var lamps := all.filter(func(d): return d.part.begins_with("v_HeadLight"))
	var lamp_z := 0.0
	for d in lamps:
		lamp_z += _centre(d.tri).z
	var xf := Transform3D.IDENTITY
	if lamp_z < 0.0:
		xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_apply(all, xf)
	var wheel_tris := all.filter(func(d): return d.mat in WHEEL_PARTS)
	var rim_tris := all.filter(func(d): return d.mat in RIM_PARTS and not String(d.part).begins_with("v_"))
	var steer_tris := all.filter(func(d): return d.part.begins_with("v_SteeringWheel"))
	var steer_box := _box(steer_tris)
	if steer_box.get_center().x > 0.0:   # a left-hand-drive car: mirror it
		var mirror := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		_apply(all, mirror)
		wheel_tris = all.filter(func(d): return d.mat in WHEEL_PARTS)
		rim_tris = all.filter(func(d): return d.mat in RIM_PARTS and not String(d.part).begins_with("v_"))
		steer_tris = all.filter(func(d): return d.part.begins_with("v_SteeringWheel"))
		steer_box = _box(steer_tris)
	var tyre_box := _box(all.filter(func(d): return d.mat == "tire"))
	var ground := tyre_box.position.y
	var zmid := tyre_box.get_center().z
	# The four wheels are baked into one mesh: split them by where each triangle is.
	var wheels := {}   # "fx" -> centre
	var quadrant := func(c: Vector3) -> String:
		return ("f" if c.z > zmid else "r") + ("p" if c.x > 0.0 else "n")
	var per := {}
	for d in wheel_tris:
		per.get_or_add(quadrant.call(_centre(d.tri)), []).append(d)
	for q in per:
		wheels[q] = _box(per[q].filter(func(d): return d.mat == "tire")).get_center()
	print("B wheel centres ", wheels, " ground ", ground)
	var fp: Vector3 = wheels["fp"]
	var tyre_half_w := _box(per["fp"].filter(func(d): return d.mat == "tire")).size.x * 0.5
	var radius := _box(per["fp"].filter(func(d): return d.mat == "tire")).size.y * 0.5
	# Wheelbase centre -> z = 0, ground -> y = 0.
	var zc: float = (wheels["fp"].z + wheels["rp"].z) * 0.5
	var shift := Transform3D(Basis.IDENTITY, Vector3(0.0, -ground, -zc))
	# ---- the wheel mesh: the +X front wheel moved to the origin, with a rim fitted (rims in the file all sit at the origin)
	var wheel_groups := {"tyre": [], "disc": [], "brake": [], "rim": []}
	for d in per["fp"]:
		var t: Tri = d.tri
		var c := Tri.new()
		for k in 3:
			c.v.append(t.v[k] - fp)
			c.n.append(t.n[k])
			c.uv.append(t.uv[k])
		wheel_groups[{"tire": "tyre", "disk": "disc", "breaks": "brake"}[d.mat]].append(c)
	var rim_all: Array = []
	# Rim triangles: the file has the rim 4 times over (identical); take every Nth by grouping on the rim parts of the first copy.
	var by_mat := {}
	for d in rim_tris:
		by_mat.get_or_add(d.mat, []).append(d)
	var rim_tri_count := 0
	for m in by_mat:
		var list: Array = by_mat[m]
		var quarter := list.size() / 4
		var one := list.slice(0, quarter)
		rim_all.append_array(one)
		rim_tri_count += one.size()
	# The rim's hub cap must face +X (outside) on this +X wheel: mirror the rim if the file put it the other way round.
	var cap_x := 0.0
	var cap_n := 0
	var main_x := 0.0
	var main_n := 0
	for d in rim_all:
		if d.mat == "vM_Rim_Secondary_Max1":
			cap_x += _centre(d.tri).x
			cap_n += 1
		elif d.mat == "vM_Rim_Main_Max1":
			main_x += _centre(d.tri).x
			main_n += 1
	if cap_n > 0 and cap_x / cap_n < main_x / maxf(main_n, 1):
		_apply(rim_all, Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO))
		print("B rim mirrored")
	var rim_box := _box(rim_all)
	var tx := (tyre_half_w - 0.02) - rim_box.end.x
	print("B rim box ", rim_box, " tyre half width ", tyre_half_w, " radius ", radius, " rim shift ", tx)
	for d in rim_all:
		var t: Tri = d.tri
		var c := Tri.new()
		for k in 3:
			c.v.append(t.v[k] + Vector3(tx, 0.0, 0.0))
			c.n.append(t.n[k])
			c.uv.append(t.uv[k])
		wheel_groups["rim"].append(c)
	var wheel_mats := {"tyre": _mat("tyre", Color("#151517"), 0.0, 0.9), "disc": _mat("disc", Color("#6b6d72"), 0.7, 0.45),
		"brake": _mat("brake", Color("#2a2a2d"), 0.3, 0.6), "rim": _mat("rim", Color("#b9bdc4"), 0.85, 0.28)}
	# ---- the body
	_apply(all, shift)
	var body_groups := {"paint": [], "glass": [], "trim": [], "chrome": [], "interior": [], "headlight": [], "taillight": [],
		"indicator_L": [], "indicator_R": [], "white": []}
	var dropped := 0
	for d in all:
		var m: String = d.mat
		var role := ""
		if m in WHEEL_PARTS or m in RIM_PARTS or m in DROP or String(d.part).begins_with("v_SteeringWheel") or String(d.part).begins_with("WheelFL6") or String(d.part).begins_with("v_WheelFL6"):
			dropped += 1
			continue
		var c := _centre(d.tri)
		match m:
			"vM_CarPaint_Max1":
				role = "paint"
			"vM_Glass_WindowFront_Low1":
				role = "glass"
			"vM_Interior_Max1":
				role = "interior"
			"vM_LightGlassNormal_Clear_Low1":
				role = "headlight" if c.z > 0.0 else "white"
			"vM_LightGlassNormal_OuterOrange_Low1":
				role = "indicator_L" if c.x > 0.0 else "indicator_R"
			"vM_LightGlassNormal_OuterRed_Low1":
				role = "taillight"
			_:
				role = "trim" if m in TRIM else ("chrome" if m in CHROME else "trim")
		body_groups[role].append(d.tri)
	var body_mats := {"paint": _mat("paint", Color("#c9c9c9"), 0.3, 0.3), "glass": _mat("glass", Color(0.1, 0.14, 0.19, 0.55), 0.6, 0.05, true),
		"trim": _mat("trim", Color("#1a1b1e"), 0.0, 0.6), "chrome": _mat("chrome", Color("#c8ccd2"), 0.9, 0.25),
		"interior": _mat("interior", Color("#2b2b30"), 0.0, 0.85), "headlight": _mat("headlight", Color("#fff6d8")),
		"taillight": _mat("taillight", Color("#b0202a")), "indicator_L": _mat("indicator_L", Color("#e8901c")),
		"indicator_R": _mat("indicator_R", Color("#e8901c")), "white": _mat("white", Color("#f2f0ea"), 0.0, 0.4)}
	var body_mesh := _mesh(body_groups, body_mats)
	var tri_total := 0
	for k in body_groups:
		tri_total += body_groups[k].size()
	var body_all: Array = []
	for k in body_groups:
		for t in body_groups[k]:
			body_all.append({"tri": t})
	var bb := _box(body_all)
	print("B body tris ", tri_total, " dropped ", dropped, " box ", bb, " wheel tris ", per["fp"].size() + rim_all.size())
	# ---- markers (in the final space)
	var f := func(v: Vector3) -> Vector3: return shift * v
	var axle_y := radius
	var half_z := absf(wheels["fp"].z - zc)
	var track := absf(wheels["fp"].x)
	var steer_c: Vector3 = shift * steer_box.get_center()
	var glass_ws := all.filter(func(d): return String(d.part).begins_with("v_Glass6") and String(d.part).ends_with("_Low2"))
	var ws_box := _box(glass_ws)
	var side_glass := all.filter(func(d): return d.part.begins_with("v_DoorL_Glass"))
	var belt := _box(side_glass).position.y
	var top_y := bb.end.y
	var ws_vals := []
	if not glass_ws.is_empty():
		var low_z := 0.0
		var low_y := INF
		var hi_z := 0.0
		var hi_y := -INF
		for d in glass_ws:
			for v: Vector3 in d.tri.v:
				if v.y < low_y:
					low_y = v.y
					low_z = v.z
				if v.y > hi_y:
					hi_y = v.y
					hi_z = v.z
		ws_vals = [snappedf(low_z, 0.01), snappedf(low_y, 0.01), snappedf(hi_z, 0.01), snappedf(hi_y, 0.01)]
	print("B DIMS w=%.2f h=%.2f belt=%.2f roof=%.2f ws=%s wb=%.2f track=%.3f steer=%s" % [bb.size.x, bb.size.z * 0.5, belt, top_y, str(ws_vals), half_z * 2.0, track, str(steer_c.snapped(Vector3.ONE * 0.01))])
	var root := Node3D.new()
	root.name = NAME + "2"
	var body := MeshInstance3D.new()
	body.name = NAME
	body.mesh = body_mesh
	root.add_child(body)
	body.owner = root
	var mark := func(n: String, p: Vector3) -> void:
		var e := Node3D.new()
		e.name = NAME + "_" + n
		e.position = p
		body.add_child(e)
		e.owner = root
	mark.call("axle_0", Vector3(track, axle_y, half_z))
	mark.call("axle_1", Vector3(-track, axle_y, half_z))
	mark.call("axle_2", Vector3(track, axle_y, -half_z))
	mark.call("axle_3", Vector3(-track, axle_y, -half_z))
	mark.call("plate_front", Vector3(0.0, 0.42, bb.end.z - 0.03))
	mark.call("plate_rear", Vector3(0.0, 0.62, bb.position.z + 0.03))
	var sx := steer_c.x
	var sy := 0.5
	var sz := steer_c.z - 0.55
	mark.call("seat_0", Vector3(sx, sy, sz))
	mark.call("seat_1", Vector3(-sx, sy, sz))
	mark.call("seat_2", Vector3(sx, sy, sz - 0.85))
	mark.call("seat_3", Vector3(-sx, sy, sz - 0.85))
	mark.call("steer", steer_c)
	var wz: float = ws_vals[0] if ws_vals.size() == 4 else 0.7
	var wy: float = ws_vals[1] if ws_vals.size() == 4 else 0.95
	mark.call("wiper_0", Vector3(sx + 0.05, wy, wz))
	mark.call("wiper_1", Vector3(sx + 0.55, wy, wz))
	var tyre := MeshInstance3D.new()
	tyre.name = NAME + "_tyre"
	tyre.mesh = _mesh(wheel_groups, wheel_mats)
	tyre.position = Vector3(0, 0, 8)
	root.add_child(tyre)
	tyre.owner = root
	var out_state := GLTFState.new()
	var out_doc := GLTFDocument.new()
	out_doc.append_from_scene(root, out_state)
	var err := out_doc.write_to_filesystem(out_state, ProjectSettings.globalize_path(OUT))
	print("B wrote ", OUT, " err ", err)
	quit()
