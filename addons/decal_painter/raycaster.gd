@tool
extends RefCounted
# Raycast against VISIBLE geometry: no collision shapes needed.
# Handles MeshInstance3D, CSG and GridMap.

static var _cache := {}


static func cast(root: Node, origin: Vector3, direction: Vector3) -> Dictionary:
	var best := {}
	var distance := INF
	for item in _geometries(root):
		var mesh: Mesh = item[0]
		var xf: Transform3D = item[1]
		if is_zero_approx(xf.basis.determinant()):
			continue
		var inv := xf.affine_inverse()
		var o := inv * origin
		var dir := (inv.basis * direction).normalized()
		if mesh.get_aabb().grow(0.01).intersects_ray(o, dir) == null:
			continue
		var tri := _triangles(mesh)
		if tri == null:
			continue
		var res := tri.intersect_ray(o, dir)
		if res.is_empty():
			continue
		var point: Vector3 = xf * res.position
		var d := origin.distance_to(point)
		if d < distance:
			distance = d
			var normal: Vector3 = (inv.basis.transposed() * res.normal).normalized()
			if normal.dot(direction) > 0.0:
				normal = -normal
			best = {"position": point, "normal": normal}
	return best


static func _triangles(mesh: Mesh) -> TriangleMesh:
	var key := mesh.get_instance_id()
	if not _cache.has(key):
		_cache[key] = mesh.generate_triangle_mesh()
		# Rebuild if the mesh changes (CSG, PrimitiveMesh).
		mesh.changed.connect(func(): _cache.erase(key), CONNECT_ONE_SHOT)
	return _cache[key]


static func _geometries(node: Node, list: Array = []) -> Array:
	if node is Node3D and not node.is_visible_in_tree():
		return list
	if node is MeshInstance3D and node.mesh:
		list.append([node.mesh, node.global_transform])
	elif node is CSGShape3D and node.is_root_shape():
		var m: Array = node.get_meshes()
		if m.size() == 2:
			list.append([m[1], node.global_transform * m[0]])
	elif node is GridMap:
		var m: Array = node.get_meshes()
		for i in range(0, m.size(), 2):
			list.append([m[i + 1], node.global_transform * m[i]])
	for child in node.get_children():
		_geometries(child, list)
	return list
