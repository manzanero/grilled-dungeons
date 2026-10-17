class_name RoomCapture
extends Node
## Run room_capture.tscn with F6 to regenerate the catalog PNGs.
## This is an authoring tool, not part of the game's UI.

const CATALOG = preload("res://data/room_catalog.gd")
@export_dir var output_directory: String = "res://resources/rooms/previews"
@export_range(64, 2048, 1) var image_size: int = 512

func _ready() -> void:
	var status: Label = Label.new()
	status.text = "Generando capturas de celdas…"
	add_child(status)
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	if directory_error != OK:
		push_error("No se pudo crear el directorio de capturas: %s" % error_string(directory_error))
		return
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(image_size, image_size)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var model: MeshInstance3D = MeshInstance3D.new()
	viewport.add_child(model)
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	viewport.add_child(camera)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_energy = 1.5
	viewport.add_child(light)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 135, 0)
	fill.light_energy = 0.65
	viewport.add_child(fill)
	var saved: int = 0
	for index: int in range(CATALOG.types.size()):
		var mesh_path: String = str(CATALOG.types[index][3])
		model.mesh = load(mesh_path) as Mesh
		if model.mesh == null:
			push_error("No se pudo cargar %s" % mesh_path)
			continue
		var bounds: AABB = model.mesh.get_aabb()
		model.position = -bounds.get_center()
		var span: float = maxf(maxf(bounds.size.x, bounds.size.z), 1.0)
		camera.size = span * 1.15
		camera.position = Vector3.UP * maxf(span, bounds.size.y) * 2.0
		camera.far = maxf(100.0, camera.position.y * 3.0)
		# North (-Z) is screen-up; UP would be parallel to the viewing axis.
		camera.look_at(Vector3.ZERO, Vector3.FORWARD)
		# Allow scene changes to reach the renderer before reading the texture.
		await get_tree().process_frame
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		if image == null or image.is_empty():
			push_error("Captura vacía: %s" % mesh_path)
			continue
		var output_path: String = output_directory.path_join(mesh_path.get_file().get_basename() + ".png")
		var save_error: Error = image.save_png(ProjectSettings.globalize_path(output_path))
		if save_error != OK:
			push_error("No se pudo guardar %s: %s" % [output_path, error_string(save_error)])
			continue
		saved += 1
		print("RoomCapture: ", output_path)
	status.text = "%d PNG generados en %s\nPuedes cerrar esta ventana." % [saved, output_directory]
	print(status.text)
	if OS.get_cmdline_user_args().has("--room-capture-quit"):
		get_tree().quit(0 if saved == CATALOG.types.size() else 1)
