@tool
extends EditorPlugin

const DockScript := preload("dock.gd")
const Raycaster := preload("raycaster.gd")

var panel: DockScript
var dock: EditorDock
var preview: Decal
var current_texture: Texture2D
var angle := 0.0
var angle_offset := 0.0
var size_factor := 1.0
var last_point := Vector3.INF
var target: Decal
var highlight: GradientTexture2D


func _enter_tree() -> void:
	panel = DockScript.new()
	panel.selection_changed.connect(_pick_next)
	dock = EditorDock.new()
	dock.title = "Decals"
	dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	dock.add_child(panel)
	add_dock(dock)
	set_input_event_forwarding_always_enabled()
	scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	_remove_preview()
	remove_dock(dock)
	dock.queue_free()


func _on_scene_changed(_root: Node) -> void:
	_remove_preview()


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not panel.is_painting() and not panel.is_erasing():
		_remove_preview()
		return AFTER_GUI_INPUT_PASS
	# Right button held = freelook: leave the input alone.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return AFTER_GUI_INPUT_PASS

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		panel.stop()
		_remove_preview()
		return AFTER_GUI_INPUT_STOP

	if event is InputEventMouseButton:
		var wheel: int = 0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			wheel = 1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			wheel = -1
		if wheel != 0 and panel.is_painting() and (event.ctrl_pressed or event.shift_pressed):
			if event.pressed:
				if event.ctrl_pressed:
					panel.size_box.value *= 1.1 if wheel > 0 else 1.0 / 1.1
				else:
					angle = wrapf(angle + wheel * 15.0, -180.0, 180.0)
				_update_preview(camera, event.position)
			return AFTER_GUI_INPUT_STOP
		if event.button_index == MOUSE_BUTTON_LEFT and not event.alt_pressed:
			if event.pressed:
				_update_preview(camera, event.position)
				if panel.is_erasing():
					_erase()
				else:
					_place()
			else:
				last_point = Vector3.INF
			return AFTER_GUI_INPUT_STOP

	if event is InputEventMouseMotion:
		_update_preview(camera, event.position)
		# Dragging with the eraser removes everything under the mouse.
		if panel.is_erasing():
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_erase()
				_update_preview(camera, event.position)
		# Dragging with the left button: one decal every X meters.
		elif event.button_mask & MOUSE_BUTTON_MASK_LEFT and panel.spacing.value > 0.0 \
				and preview and preview.visible \
				and preview.global_position.distance_to(last_point) >= panel.spacing.value:
			_place()

	return AFTER_GUI_INPUT_PASS


func _pick_next() -> void:
	current_texture = panel.random_texture()
	var r: float = panel.random_rotation.value
	angle_offset = randf_range(-r, r)
	var t: float = panel.random_size.value / 100.0
	size_factor = randf_range(1.0 - t, 1.0 + t)


func _update_preview(camera: Camera3D, mouse: Vector2) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var erasing: bool = panel.is_erasing()
	if current_texture == null:
		_pick_next()
	target = null
	if root == null or (current_texture == null and not erasing):
		_remove_preview()
		return
	var hit: Dictionary = Raycaster.cast(root,
			camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if hit.is_empty():
		if preview:
			preview.visible = false
		return
	if not is_instance_valid(preview):
		preview = Decal.new()
		# With no "owner", the preview is never saved in the scene.
		root.add_child(preview)
	if erasing:
		_highlight_target(root, hit.position)
		return
	preview.visible = true
	preview.sorting_offset = 1000.0
	_configure(preview)
	preview.global_transform = Transform3D(
			_orient(hit.normal, camera), hit.position)


func _configure(d: Decal) -> void:
	var s: float = panel.size_box.value * size_factor
	var dim := current_texture.get_size()
	d.size = Vector3(s, panel.depth.value, s * dim.y / dim.x)
	d.texture_albedo = current_texture
	d.texture_normal = panel.normal_map(current_texture)
	# Keeps the decal from smearing onto perpendicular faces.
	d.normal_fade = 0.3


# A Decal projects along its -Y axis; the top of the image is its -Z axis.
func _orient(normal: Vector3, camera: Camera3D) -> Basis:
	var up := Vector3.UP
	if absf(normal.dot(Vector3.UP)) > 0.9:
		# Floor or ceiling: the top of the image follows the camera direction.
		up = -camera.global_basis.z
	var z := -up.slide(normal).normalized()
	if z.is_zero_approx():
		z = camera.global_basis.y.slide(normal).normalized() * -1.0
	var result := Basis(normal.cross(z), normal, z)
	return result.rotated(normal, deg_to_rad(angle + angle_offset))


func _place() -> void:
	if not is_instance_valid(preview) or not preview.visible:
		return
	var root := EditorInterface.get_edited_scene_root()
	var folder := root.get_node_or_null("Decals") as Node3D
	var create_folder := folder == null
	if create_folder:
		if root.has_node("Decals"):
			push_warning("Decal Painter: the 'Decals' node must be a Node3D.")
			return
		folder = Node3D.new()
		folder.name = "Decals"

	var d := Decal.new()
	d.name = current_texture.resource_path.get_file().get_basename().validate_node_name()
	_configure(d)
	# The newest decal is drawn above the older ones.
	if not create_folder:
		for other in folder.get_children():
			if other is Decal:
				d.sorting_offset = maxf(d.sorting_offset, other.sorting_offset + 0.01)

	var parent_xform := Transform3D.IDENTITY
	if not create_folder:
		parent_xform = folder.global_transform
	elif root is Node3D:
		parent_xform = root.global_transform
	d.transform = parent_xform.affine_inverse() * preview.global_transform

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Place decal", UndoRedo.MERGE_DISABLE, root)
	if create_folder:
		undo_redo.add_do_method(root, "add_child", folder, true)
		undo_redo.add_do_method(folder, "set_owner", root)
		undo_redo.add_do_reference(folder)
	undo_redo.add_do_method(folder, "add_child", d, true)
	undo_redo.add_do_method(d, "set_owner", root)
	undo_redo.add_do_reference(d)
	undo_redo.add_undo_method(folder, "remove_child", d)
	if create_folder:
		undo_redo.add_undo_method(root, "remove_child", folder)
	undo_redo.commit_action()

	last_point = preview.global_position
	_pick_next()


# Topmost decal of the "Decals" node covering this point.
func _decal_at(root: Node, point: Vector3) -> Decal:
	var folder := root.get_node_or_null("Decals")
	var found: Decal = null
	if folder == null:
		return found
	for d in folder.get_children():
		if not d is Decal or not d.is_visible_in_tree():
			continue
		var local: Vector3 = d.global_transform.affine_inverse() * point
		var half: Vector3 = d.size / 2.0
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
			if found == null or d.sorting_offset >= found.sorting_offset:
				found = d
	return found


# Tints red the decal that the next click will erase.
func _highlight_target(root: Node, point: Vector3) -> void:
	target = _decal_at(root, point)
	preview.visible = target != null
	if target == null:
		return
	if highlight == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(1, 0, 0, 0.6), Color(1, 0, 0, 0.6)])
		highlight = GradientTexture2D.new()
		highlight.gradient = gradient
	preview.texture_albedo = highlight
	preview.texture_normal = null
	preview.sorting_offset = 1000.0
	preview.size = target.size
	preview.global_transform = target.global_transform


func _erase() -> void:
	if not is_instance_valid(target):
		return
	var root := EditorInterface.get_edited_scene_root()
	var folder := target.get_parent()
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Erase decal", UndoRedo.MERGE_DISABLE, root)
	undo_redo.add_do_method(folder, "remove_child", target)
	undo_redo.add_undo_method(folder, "add_child", target, true)
	undo_redo.add_undo_method(folder, "move_child", target, target.get_index())
	undo_redo.add_undo_method(target, "set_owner", root)
	undo_redo.add_undo_reference(target)
	undo_redo.commit_action()
	target = null
	preview.visible = false


func _remove_preview() -> void:
	if is_instance_valid(preview):
		preview.queue_free()
	preview = null
