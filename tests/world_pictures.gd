extends SceneTree
## Not a test: saves a picture of the whole map for each seed, as the map screen
## shows it once everything is explored. Needs a window, so run it without
## --headless: godot --path . -s res://tests/world_pictures.gd -- <folder> <seed> <seed> ...

const SIZE := Vector2i(2048, 1024)


func _initialize() -> void:
	_run()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for text: String in args.slice(1):
		var started: int = Time.get_ticks_msec()
		var world: GeneratedWorld = GeneratedWorld.create(int(text))
		var viewport := SubViewport.new()
		viewport.size = SIZE
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var runner := SimulationRunner.new()
		runner.simulation = Simulation.new(world)
		runner.simulation.exploration.reveal(world.start_tile, world.size.x)
		runner.process_mode = Node.PROCESS_MODE_DISABLED
		var picture := MapPicture.new()
		picture.runner = runner
		var view := MapView.new()
		view.runner = runner
		view.picture = picture
		view.size = SIZE
		view.small_marker_side = 22.0
		viewport.add_child(runner)
		viewport.add_child(picture)
		viewport.add_child(view)
		root.add_child(viewport)
		for frame: int in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = args[0].path_join("world_%s.png" % text)
		var error: Error = viewport.get_texture().get_image().save_png(path)
		print("%s  %s  %d patches, %d ruins, %d ms" % [error_string(error), path, world.patches.size(), world.ruins.size(), Time.get_ticks_msec() - started])
		viewport.free()
	quit()
