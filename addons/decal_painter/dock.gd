@tool
extends VBoxContainer

signal selection_changed

const EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg", "tga"]
const NORMAL_SUFFIX := "_normal"

var list: ItemList
var paint_button: Button
var erase_button: Button
var info_label: Label
var folder_dialog: EditorFileDialog
var size_box: SpinBox
var depth: SpinBox
var random_rotation: SpinBox
var random_size: SpinBox
var spacing: SpinBox
var folder := ""
var _normal_maps := {}


func _ready() -> void:
	custom_minimum_size = Vector2(230, 0)

	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	_add_button(toolbar, "Folder...", func(): folder_dialog.popup_file_dialog())
	_add_button(toolbar, "Refresh", func(): load_folder(folder))

	info_label = Label.new()
	info_label.text = "Choose your image folder."
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info_label)

	list = ItemList.new()
	list.select_mode = ItemList.SELECT_MULTI
	list.max_columns = 0
	list.fixed_icon_size = Vector2i(72, 72)
	list.fixed_column_width = 84
	list.icon_mode = ItemList.ICON_MODE_TOP
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size = Vector2(0, 150)
	list.multi_selected.connect(func(_i, _s): selection_changed.emit())
	add_child(list)

	size_box = _add_setting("Size (m)", 0.05, 50, 0.05, 1.0)
	depth = _add_setting("Depth (m)", 0.02, 10, 0.02, 0.2)
	random_rotation = _add_setting("Random rotation (°)", 0, 180, 1, 0)
	random_size = _add_setting("Random size (%)", 0, 90, 1, 0)
	spacing = _add_setting("Drag spacing (m)", 0, 20, 0.1, 0)

	paint_button = Button.new()
	paint_button.text = "Paint"
	paint_button.toggle_mode = true
	paint_button.tooltip_text = "Click: place. Ctrl+wheel: size. Shift+wheel: rotate. Esc: stop."
	add_child(paint_button)

	erase_button = Button.new()
	erase_button.text = "Eraser"
	erase_button.toggle_mode = true
	erase_button.tooltip_text = "Click or drag: erase the highlighted decal. Esc: stop."
	add_child(erase_button)

	# Only one tool at a time; clicking it again turns it off.
	var tools := ButtonGroup.new()
	tools.allow_unpress = true
	paint_button.button_group = tools
	erase_button.button_group = tools

	folder_dialog = EditorFileDialog.new()
	folder_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	folder_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	folder_dialog.dir_selected.connect(load_folder)
	add_child(folder_dialog)

	var saved: String = EditorInterface.get_editor_settings() \
			.get_project_metadata("decal_painter", "folder", "")
	if saved != "":
		load_folder.call_deferred(saved)


func load_folder(path: String) -> void:
	if path == "":
		return
	folder = path
	list.clear()
	_normal_maps.clear()
	_scan(path)
	info_label.text = "%d image(s). Ctrl+click to mix several." % list.item_count
	EditorInterface.get_editor_settings() \
			.set_project_metadata("decal_painter", "folder", path)
	selection_changed.emit()


func _scan(path: String) -> void:
	for subfolder in DirAccess.get_directories_at(path):
		_scan(path.path_join(subfolder))
	for file in DirAccess.get_files_at(path):
		if file.get_extension().to_lower() not in EXTENSIONS:
			continue
		var title := file.get_basename()
		if title.ends_with(NORMAL_SUFFIX):
			continue
		var texture := load(path.path_join(file)) as Texture2D
		if texture == null:
			continue
		var i := list.add_item(title, texture)
		list.set_item_metadata(i, texture)
		list.set_item_tooltip(i, path.path_join(file))
		# "stain.png" + "stain_normal.png": the normal map is paired automatically.
		var normal := path.path_join(title + NORMAL_SUFFIX + "." + file.get_extension())
		if ResourceLoader.exists(normal):
			_normal_maps[texture] = load(normal)


func random_texture() -> Texture2D:
	var selected := list.get_selected_items()
	if selected.is_empty():
		return null
	return list.get_item_metadata(selected[randi() % selected.size()])


func normal_map(texture: Texture2D) -> Texture2D:
	return _normal_maps.get(texture)


func is_painting() -> bool:
	return paint_button.button_pressed


func is_erasing() -> bool:
	return erase_button.button_pressed


func stop() -> void:
	paint_button.button_pressed = false
	erase_button.button_pressed = false


func _add_button(parent: Node, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)


func _add_setting(title: String, min_value_: float, max_value_: float, step_: float, value_: float) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var s := SpinBox.new()
	s.min_value = min_value_
	s.max_value = max_value_
	s.step = step_
	s.value = value_
	s.value_changed.connect(func(_v): selection_changed.emit())
	row.add_child(s)
	add_child(row)
	return s
