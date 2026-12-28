extends SceneTree
## Takes the pictures that stand in for trees far away, of the very trees that stand close by. It needs a screen:
##   godot --path . -s res://tools/photograph_trees.gd -- <what woods_scans.py wrote> <what woods.py wrote>

const Meshes := preload("res://tools/meshes.gd")
const Woods := preload("res://scripts/woods.gd")
const CELL := Vector2i(256, 384)
const FINER := 4  # taken this much bigger, then shrunk
const ROW := 5
const TO := "res://assets/woods/far.webp"


func _initialize() -> void:
	create_timer(80.0, true, false, true).timeout.connect(quit)
	await process_frame
	var pack := Meshes.new(OS.get_cmdline_user_args()[1])
	var trees: Dictionary = pack.about.trees
	var view := SubViewport.new()
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 1.0
	world.environment.background_mode = Environment.BG_COLOR
	view.add_child(world)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.near = 0.1
	eye.far = 100.0
	view.add_child(eye)
	var sheet := Image.create_empty(CELL.x * ROW, CELL.y * ceili(trees.size() / float(ROW)), false, Image.FORMAT_RGBA8)
	for i in trees.size():
		var called: String = trees.keys()[i]
		var wide: float = trees[called][0]
		var tall: float = trees[called][1]
		var tree := MeshInstance3D.new()
		tree.mesh = pack.mesh(called)
		for part in pack.about.materials[called].size():
			tree.set_surface_override_material(part, _look(pack.about.materials[called][part]))
		view.add_child(tree)
		view.size = Vector2i(int(CELL.y * FINER * wide / tall), CELL.y * FINER)
		eye.size = tall
		eye.position = Vector3(0, tall / 2, 40)
		for wait in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % ROW, i / ROW) * CELL)
		tree.free()
	# What is half see-through has only half of its colour.
	for y in sheet.get_height():
		for x in sheet.get_width():
			var dot := sheet.get_pixel(x, y)
			if dot.a > 0.0:
				sheet.set_pixel(x, y, Color(minf(dot.r / dot.a, 1.0), minf(dot.g / dot.a, 1.0), minf(dot.b / dot.a, 1.0), dot.a))
	sheet.fix_alpha_edges()
	sheet.save_webp(TO, true, 0.8)
	print(sheet.get_size(), " ", FileAccess.get_file_as_bytes(TO).size() / 1024, " KB")
	Woods.forget()
	quit()


func _look(called: String) -> ShaderMaterial:
	if Woods.LEAVES.has(called):
		Woods._unpack([called])
		return Woods._look(Woods.LEAFY, {"picture": Woods._pictures[called]}.merged(Woods.LEAVES[called]))
	var settings: Dictionary = Woods.SOLIDS[called].duplicate()
	settings.erase("bumps")
	Woods._unpack([called])
	return Woods._look(Woods.SOLID, settings.merged({"picture": Woods._pictures[called], "bumpy": 0.0}))
