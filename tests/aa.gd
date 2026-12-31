extends SceneTree

# Graphical test in an isolated user profile. Pass renderer, scale index,
# AA index and optional --look-test after the user argument separator.
func _initialize(): run.call_deferred()

func run():
	var args:=OS.get_cmdline_user_args()
	var method:=args[0]
	var quality:=int(args[1])
	var smoothing:=int(args[2])
	var vr:="--look-test" in args
	if vr:
		var config:=ConfigFile.new()
		config.load("user://display.cfg")
		config.set_value("vr","quality",quality)
		config.set_value("vr","aa",smoothing)
		if config.save("user://display.cfg")!=OK: quit(1); return
	else:
		var menu=load("res://launcher.tscn").instantiate()
		root.add_child(menu)
		menu.select_device(vr)
		menu.scale3d.select(quality)
		menu.aa.select(smoothing)
		if menu.render_method()!=method or not menu.save(): quit(1); return
		menu.select_device(not vr)
		menu.select_device(vr)
		if menu.scale3d.selected!=quality or menu.aa.selected!=smoothing: quit(2); return
		menu.free()
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_process_input(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	game.motion=Vector2.ZERO
	var actual:=RenderingServer.get_current_rendering_method()
	print(actual," scale ",root.scaling_3d_scale," mode ",root.scaling_3d_mode," MSAA ",root.msaa_3d," post ",root.screen_space_aa)
	if actual!=method or not is_equal_approx(root.scaling_3d_scale,game.settings.SCALES[quality]): quit(3); return
	if (root.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR)!=(quality>=game.settings.FSR_START): quit(4); return
	if root.msaa_3d!=(2 if smoothing==4 else smoothing) or (root.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA)!=(smoothing==4): quit(5); return
	for i in 523: VirusCore.step(4,0,0,int(i>=200),0,0)
	game._process(.001)
	if vr: game.vr.view.rotation_degrees=Vector3(-20,0,0)
	if game.capture_tick<0: quit(6); return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if OS.has_environment("CAP"):
		root.get_texture().get_image().save_png(OS.get_environment("CAP").path_join(method+str(quality)+str(smoothing)+".png"))
	game.close_game.call_deferred()
