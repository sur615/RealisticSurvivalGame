extends Node3D
## Procedural terrain, water, trees, rocks, bushes and grass.
## Visuals of scattered objects are MultiMesh chunks with distance culling.

const MF = preload("res://scripts/world/material_factory.gd")

const SIZE: int = 128
const HALF: int = 64
const CHUNK: float = 32.0

var water_level: float = -1.2

var heights: PackedFloat32Array = PackedFloat32Array()
var noise: FastNoiseLite
var detail_noise: FastNoiseLite
var rng: RandomNumberGenerator
var buckets: Dictionary = {}
var tree_spots: Array = []
var water_mat: StandardMaterial3D


func generate() -> void:
	rng = RandomNumberGenerator.new()
	rng.randomize()
	noise = FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.011
	noise.fractal_octaves = 4
	detail_noise = FastNoiseLite.new()
	detail_noise.seed = rng.randi()
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail_noise.frequency = 0.09
	detail_noise.fractal_octaves = 2
	_build_terrain()
	_build_water()
	_scatter_all()
	_flush_buckets()


func _process(delta: float) -> void:
	if water_mat != null:
		water_mat.uv1_offset += Vector3(delta * 0.012, delta * 0.008, 0.0)


func get_height(x: float, z: float) -> float:
	return _height_at(x, z)


func get_spawn_position() -> Vector3:
	return Vector3(0.0, _height_at(0.0, 0.0) + 1.0, 0.0)


# ---------------------------------------------------------------- terrain

func _height_at(x: float, z: float) -> float:
	var hills: float = noise.get_noise_2d(x, z) * 6.5
	var detail: float = detail_noise.get_noise_2d(x, z) * 0.5
	var d: float = Vector2(x, z).length()
	var flat_mix: float = smoothstep(10.0, 26.0, d)
	var h: float = lerpf(0.0, hills + detail, flat_mix)
	var edge: float = maxf(absf(x), absf(z))
	h += smoothstep(44.0, 62.0, edge) * 14.0
	return h


func _normal_y_at(x: float, z: float) -> float:
	var hl: float = _height_at(x - 1.0, z)
	var hr: float = _height_at(x + 1.0, z)
	var hd: float = _height_at(x, z - 1.0)
	var hu: float = _height_at(x, z + 1.0)
	return Vector3(hl - hr, 2.0, hd - hu).normalized().y


func _hg(xi: int, zi: int, w: int) -> float:
	var cx: int = clampi(xi, 0, w - 1)
	var cz: int = clampi(zi, 0, w - 1)
	return heights[cz * w + cx]


func _terrain_color(h: float, n: Vector3, x: float, z: float) -> Color:
	var grass: Color = Color(0.3, 0.46, 0.2)
	var grass2: Color = Color(0.4, 0.52, 0.22)
	var dirt: Color = Color(0.42, 0.34, 0.24)
	var sand: Color = Color(0.62, 0.56, 0.4)
	var rock: Color = Color(0.45, 0.45, 0.43)
	var v: float = detail_noise.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5
	var c: Color = grass.lerp(grass2, v)
	var patch: float = smoothstep(0.35, 0.7, noise.get_noise_2d(x * 3.0 + 100.0, z * 3.0))
	c = c.lerp(dirt, patch * 0.7)
	c = c.lerp(sand, 1.0 - smoothstep(water_level + 0.1, water_level + 0.9, h))
	c = c.lerp(rock, maxf(1.0 - smoothstep(0.7, 0.88, n.y), smoothstep(9.0, 15.0, h)))
	return c


func _build_terrain() -> void:
	var w: int = SIZE + 1
	heights.resize(w * w)
	for zi in range(w):
		for xi in range(w):
			heights[zi * w + xi] = _height_at(float(xi - HALF), float(zi - HALF))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi in range(w):
		for xi in range(w):
			var x: float = float(xi - HALF)
			var z: float = float(zi - HALF)
			var h: float = heights[zi * w + xi]
			var hl: float = _hg(xi - 1, zi, w)
			var hr: float = _hg(xi + 1, zi, w)
			var hd: float = _hg(xi, zi - 1, w)
			var hu: float = _hg(xi, zi + 1, w)
			var n: Vector3 = Vector3(hl - hr, 2.0, hd - hu).normalized()
			st.set_color(_terrain_color(h, n, x, z))
			st.set_normal(n)
			st.set_uv(Vector2(x, z) / 5.0)
			st.add_vertex(Vector3(x, h, z))
	for zi in range(SIZE):
		for xi in range(SIZE):
			var i00: int = zi * w + xi
			var i10: int = i00 + 1
			var i01: int = i00 + w
			var i11: int = i01 + 1
			st.add_index(i00)
			st.add_index(i10)
			st.add_index(i01)
			st.add_index(i10)
			st.add_index(i11)
			st.add_index(i01)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, MF.get_material("terrain"))
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	add_child(mi)

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = w
	shape.map_depth = w
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _build_water() -> void:
	water_mat = MF.get_material("water")
	var pm := PlaneMesh.new()
	pm.size = Vector2(float(SIZE), float(SIZE))
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = pm
	mi.material_override = water_mat
	mi.position = Vector3(0.0, water_level, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var wb := StaticBody3D.new()
	wb.name = "WaterBody"
	wb.collision_layer = 2
	wb.collision_mask = 0
	wb.set_meta("kind", "water")
	wb.set_meta("label", "Water - tap USE to drink")
	var bs := BoxShape3D.new()
	bs.size = Vector3(float(SIZE), 0.2, float(SIZE))
	var cs := CollisionShape3D.new()
	cs.shape = bs
	wb.add_child(cs)
	wb.position = Vector3(0.0, water_level - 0.1, 0.0)
	add_child(wb)


# ---------------------------------------------------------------- meshes

func _merge_mesh(groups: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for g in groups:
		var group: Dictionary = g
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var parts: Array = group["parts"]
		for p in parts:
			var part: Array = p
			var m: Mesh = part[0]
			var xf: Transform3D = part[1]
			st.append_from(m, 0, xf)
		st.generate_tangents()
		st.commit(mesh)
		var mat: Material = group["mat"]
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _cyl(top: float, bottom: float, height: float, segs: int, cap_bottom: bool = true) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segs
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = cap_bottom
	return c


func _sphere(radius: float, segs: int = 8, rings: int = 5) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


func _make_pine_mesh() -> ArrayMesh:
	var trunk_parts: Array = [[_cyl(0.16, 0.3, 4.5, 8, false), Transform3D(Basis.IDENTITY, Vector3(0.0, 2.25, 0.0))]]
	var leaf_parts: Array = []
	for i in range(4):
		var cone: CylinderMesh = _cyl(0.0, 2.0 - 0.38 * float(i), 2.2, 8)
		leaf_parts.append([cone, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.6 + 1.05 * float(i), 0.0))])
	return _merge_mesh([
		{"mat": MF.get_material("bark"), "parts": trunk_parts},
		{"mat": MF.get_material("leaf_pine"), "parts": leaf_parts},
	])


func _make_oak_mesh() -> ArrayMesh:
	var trunk_parts: Array = [[_cyl(0.2, 0.34, 3.2, 8, false), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))]]
	var leaf_parts: Array = [
		[_sphere(1.7), Transform3D(Basis.IDENTITY, Vector3(0.0, 4.0, 0.0))],
		[_sphere(1.2), Transform3D(Basis.IDENTITY, Vector3(1.1, 3.4, 0.5))],
		[_sphere(1.3), Transform3D(Basis.IDENTITY, Vector3(-1.0, 3.6, -0.6))],
		[_sphere(1.1), Transform3D(Basis.IDENTITY, Vector3(0.2, 4.9, -0.2))],
	]
	return _merge_mesh([
		{"mat": MF.get_material("bark"), "parts": trunk_parts},
		{"mat": MF.get_material("leaf_oak"), "parts": leaf_parts},
	])


func _make_rock_mesh() -> ArrayMesh:
	var sph: SphereMesh = _sphere(0.5, 10, 6)
	var arrays: Array = sph.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rn := FastNoiseLite.new()
	rn.seed = 7
	rn.frequency = 1.8
	for i in range(verts.size()):
		var v: Vector3 = verts[i]
		var k: float = 1.0 + rn.get_noise_3dv(v * 2.0) * 0.45
		v = v * k
		v.y = maxf(v.y, -0.28)
		verts[i] = v
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, MF.get_material("rock"))
	return mesh


func _make_bush_mesh() -> ArrayMesh:
	var squash: Basis = Basis.from_scale(Vector3(1.0, 0.8, 1.0))
	var leaf_parts: Array = [
		[_sphere(0.55), Transform3D(squash, Vector3(0.0, 0.42, 0.0))],
		[_sphere(0.4), Transform3D(squash, Vector3(0.4, 0.32, 0.2))],
		[_sphere(0.4), Transform3D(squash, Vector3(-0.35, 0.34, -0.25))],
	]
	var berry_pos: Array = [
		Vector3(0.3, 0.7, 0.3), Vector3(-0.35, 0.6, 0.25), Vector3(0.1, 0.82, -0.2),
		Vector3(0.55, 0.45, -0.1), Vector3(-0.5, 0.42, -0.3), Vector3(0.0, 0.55, 0.52),
	]
	var berry_parts: Array = []
	for bp in berry_pos:
		var pos: Vector3 = bp
		berry_parts.append([_sphere(0.06, 6, 4), Transform3D(Basis.IDENTITY, pos)])
	return _merge_mesh([
		{"mat": MF.get_material("bush"), "parts": leaf_parts},
		{"mat": MF.get_material("berry"), "parts": berry_parts},
	])


func _make_grass_mesh() -> ArrayMesh:
	var parts: Array = []
	for i in range(3):
		var a: float = float(i) * 2.094
		var b: Basis = Basis(Vector3(0.0, 1.0, 0.0), a) * Basis(Vector3(1.0, 0.0, 0.0), 0.22)
		var offset: Vector3 = Vector3(cos(a) * 0.06, 0.27, sin(a) * 0.06)
		parts.append([_cyl(0.0, 0.05, 0.55, 3, false), Transform3D(b, offset)])
	return _merge_mesh([{"mat": MF.get_material("grass"), "parts": parts}])


# ---------------------------------------------------------------- scattering

func _is_good_spot(x: float, z: float, min_center: float, above_water: float) -> bool:
	if Vector2(x, z).length() < min_center:
		return false
	if maxf(absf(x), absf(z)) > 57.0:
		return false
	var h: float = _height_at(x, z)
	if h < water_level + above_water or h > 8.0:
		return false
	return _normal_y_at(x, z) > 0.84


func _far_from_trees(x: float, z: float, d: float) -> bool:
	var p2: Vector2 = Vector2(x, z)
	for p in tree_spots:
		var v: Vector2 = p
		if v.distance_squared_to(p2) < d * d:
			return false
	return true


func _make_body(kind: String, label: String, hp: int, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("kind", kind)
	body.set_meta("label", label)
	body.set_meta("hp", hp)
	return body


func _add_instance(group: String, mesh: Mesh, xf: Transform3D, body: Node, range_end: float, shadows: bool) -> void:
	var cx: int = clampi(int(floor((xf.origin.x + float(HALF)) / CHUNK)), 0, 3)
	var cz: int = clampi(int(floor((xf.origin.z + float(HALF)) / CHUNK)), 0, 3)
	var key: String = "%s_%d_%d" % [group, cx, cz]
	if not buckets.has(key):
		buckets[key] = {"mesh": mesh, "items": [], "bodies": [], "cx": cx, "cz": cz, "range": range_end, "shadow": shadows}
	var b: Dictionary = buckets[key]
	var items: Array = b["items"]
	var bodies: Array = b["bodies"]
	items.append(xf)
	bodies.append(body)


func _scatter_all() -> void:
	var pine_mesh: ArrayMesh = _make_pine_mesh()
	var oak_mesh: ArrayMesh = _make_oak_mesh()
	var rock_mesh: ArrayMesh = _make_rock_mesh()
	var bush_mesh: ArrayMesh = _make_bush_mesh()
	var grass_mesh: ArrayMesh = _make_grass_mesh()

	# Trees
	var tree_count: int = 0
	for i in range(380):
		if tree_count >= 170:
			break
		var x: float = rng.randf_range(-58.0, 58.0)
		var z: float = rng.randf_range(-58.0, 58.0)
		if not _is_good_spot(x, z, 7.0, 0.4):
			continue
		if not _far_from_trees(x, z, 3.0):
			continue
		var h: float = _height_at(x, z)
		var s: float = rng.randf_range(0.8, 1.45)
		var yaw: float = rng.randf_range(0.0, TAU)
		var is_pine: bool = rng.randf() < 0.62
		var pos: Vector3 = Vector3(x, h - 0.1, z)
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos)
		var label: String = "Pine Tree" if is_pine else "Oak Tree"
		var body: StaticBody3D = _make_body("tree", label, 6, 1)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.32 * s
		cyl.height = 4.0 * s
		cs.shape = cyl
		cs.position = Vector3(0.0, 2.0 * s, 0.0)
		body.add_child(cs)
		add_child(body)
		body.position = pos
		if is_pine:
			_add_instance("pine", pine_mesh, xf, body, 85.0, true)
		else:
			_add_instance("oak", oak_mesh, xf, body, 85.0, true)
		tree_spots.append(Vector2(x, z))
		tree_count += 1

	# Mossy rocks
	var rock_count: int = 0
	for i in range(120):
		if rock_count >= 45:
			break
		var x: float = rng.randf_range(-58.0, 58.0)
		var z: float = rng.randf_range(-58.0, 58.0)
		if not _is_good_spot(x, z, 5.0, 0.0):
			continue
		var h: float = _height_at(x, z)
		var s: float = rng.randf_range(0.7, 1.8)
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: Vector3 = Vector3(s * rng.randf_range(0.9, 1.3), s * rng.randf_range(0.65, 0.95), s * rng.randf_range(0.9, 1.3))
		var pos: Vector3 = Vector3(x, h + 0.1 * s, z)
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(sc), pos)
		var body: StaticBody3D = _make_body("rock", "Mossy Rock", 5 + int(s * 2.0), 1)
		var cs := CollisionShape3D.new()
		var ss := SphereShape3D.new()
		ss.radius = 0.5 * s * 0.9
		cs.shape = ss
		body.add_child(cs)
		add_child(body)
		body.position = pos
		_add_instance("rock", rock_mesh, xf, body, 85.0, true)
		rock_count += 1

	# Berry bushes (walk-through, interactable)
	var bush_count: int = 0
	for i in range(160):
		if bush_count >= 40:
			break
		var x: float = rng.randf_range(-58.0, 58.0)
		var z: float = rng.randf_range(-58.0, 58.0)
		if not _is_good_spot(x, z, 6.0, 0.3):
			continue
		var h: float = _height_at(x, z)
		var s: float = rng.randf_range(0.8, 1.3)
		var yaw: float = rng.randf_range(0.0, TAU)
		var pos: Vector3 = Vector3(x, h, z)
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos)
		var body: StaticBody3D = _make_body("bush", "Berry Bush - tap USE to eat", 1, 2)
		body.set_meta("uses", 3)
		var cs := CollisionShape3D.new()
		var ss := SphereShape3D.new()
		ss.radius = 0.6 * s
		cs.shape = ss
		cs.position = Vector3(0.0, 0.45 * s, 0.0)
		body.add_child(cs)
		add_child(body)
		body.position = pos
		_add_instance("bush", bush_mesh, xf, body, 70.0, false)
		bush_count += 1

	# Grass tufts (visual only, short draw distance)
	for i in range(420):
		var cx: float = rng.randf_range(-58.0, 58.0)
		var cz: float = rng.randf_range(-58.0, 58.0)
		var n_tufts: int = rng.randi_range(2, 4)
		for j in range(n_tufts):
			var x: float = cx + rng.randf_range(-1.3, 1.3)
			var z: float = cz + rng.randf_range(-1.3, 1.3)
			if not _is_good_spot(x, z, 0.0, 0.25):
				continue
			var h: float = _height_at(x, z)
			var s: float = rng.randf_range(0.7, 1.4)
			var xf: Transform3D = Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s)), Vector3(x, h, z))
			_add_instance("grass", grass_mesh, xf, null, 38.0, false)


func _flush_buckets() -> void:
	for key in buckets.keys():
		var b: Dictionary = buckets[key]
		var items: Array = b["items"]
		var bodies: Array = b["bodies"]
		var center: Vector3 = Vector3(-float(HALF) + (float(b["cx"]) + 0.5) * CHUNK, 0.0, -float(HALF) + (float(b["cz"]) + 0.5) * CHUNK)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b["mesh"]
		mm.instance_count = items.size()
		for i in range(items.size()):
			var xf: Transform3D = items[i]
			xf.origin -= center
			mm.set_instance_transform(i, xf)
			var body: Object = bodies[i]
			if body != null:
				body.set_meta("mm", mm)
				body.set_meta("idx", i)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = str(key)
		mmi.multimesh = mm
		mmi.position = center
		mmi.visibility_range_end = float(b["range"])
		mmi.visibility_range_end_margin = 6.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if not bool(b["shadow"]):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	buckets.clear()
