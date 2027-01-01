extends RefCounted
## A thin line around a still thing (an item on the ground, a dropped pack): a second copy of each mesh, swollen along
## its corners and showing only its far side. The corners are averaged first, or a box would come apart at its edges.

const ITEM := Color(0.93, 0.89, 0.7)  # items lying about
const ITEM_GROW := 0.014

static var _shells := {}  # mesh -> its swollen copy
static var _mats := {}


## Rims every mesh under `node` (and `node` itself).
static func add(node: Node3D, color: Color, grow: float) -> void:
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m: MeshInstance3D in meshes:
		var line := MeshInstance3D.new()
		line.name = "Outline"
		line.mesh = _shell(m.mesh)
		line.material_override = _material(color, grow)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(line)


static func _material(color: Color, grow: float) -> StandardMaterial3D:
	var key := "%s:%f" % [color.to_html(), grow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = grow
		m.albedo_color = color
		_mats[key] = m
	return _mats[key]


static func _shell(mesh: Mesh) -> ArrayMesh:
	if not _shells.has(mesh):
		var out := ArrayMesh.new()
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var sums := {}  # corner -> the faces' normals there, each once
			for i in pts.size():
				var at := pts[i].snapped(Vector3.ONE * 0.0005)
				if not sums.has(at):
					sums[at] = []
				if not sums[at].any(func(n: Vector3): return n.dot(nrm[i]) > 0.99):
					sums[at].append(nrm[i])
			var smooth := PackedVector3Array()
			smooth.resize(pts.size())
			for i in pts.size():
				var total := Vector3.ZERO
				for n: Vector3 in sums[pts[i].snapped(Vector3.ONE * 0.0005)]:
					total += n
				smooth[i] = total.normalized() if total.length() > 0.001 else nrm[i]
			var bare := []
			bare.resize(Mesh.ARRAY_MAX)
			bare[Mesh.ARRAY_VERTEX] = pts
			bare[Mesh.ARRAY_NORMAL] = smooth
			bare[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
		_shells[mesh] = out
	return _shells[mesh]
