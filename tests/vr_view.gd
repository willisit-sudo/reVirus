extends SceneTree

# Run with -- --look-test in a graphical build. No runtime or headset required.
func _initialize(): call_deferred("run")

func capture(label:String):
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if OS.has_environment("VIRUS_CAPTURE_DIR"):
		root.get_texture().get_image().save_png(OS.get_environment("VIRUS_CAPTURE_DIR").path_join(label+".png"))

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_process_input(false)
	game.motion=Vector2.ZERO
	if not game.vr or not game.vr.simulated: quit(1); return
	game._process(.02)
	await capture("vrTitle")
	for i in 522: VirusCore.step(4,0,0,int(i>=200),0,0)
	game._process(.001)
	var rig=game.vr
	var pose:=VirusCore.step(6,0,0,0,0,0)
	var shot:=VirusCore.step(7,0,0,0,0,0)
	var mesh:Mesh=game.surface
	var bounds:=mesh.get_aabb()
	print("Surround bounds ",bounds," pilot ",pose.to_float32_array())
	if bounds.position.z> -45. or bounds.end.z<45. or bounds.size.x<96.: quit(2); return
	for yaw in [0,90,180,270]:
		rig.view.rotation_degrees=Vector3(-14,yaw,0)
		game._process(0.)
		await capture("vr%d"%yaw)
		if pose!=VirusCore.step(6,0,0,0,0,0) or shot!=VirusCore.step(7,0,0,0,0,0):
			print("State difference ",pose.to_float32_array(),VirusCore.step(6,0,0,0,0,0).to_float32_array(),shot.to_float32_array(),VirusCore.step(7,0,0,0,0,0).to_float32_array(),game.motion)
			quit(3)
			return
	rig.recenter()
	if not rig.view.transform.is_equal_approx(Transform3D.IDENTITY): quit(4); return
	rig.toggle_pause()
	game._process(.1)
	if pose!=VirusCore.step(6,0,0,0,0,0): quit(5); return
	print("View independence and pause passed")
	game.close_game.call_deferred()
