extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_process_input(false)
	game.motion=Vector2.ZERO
	for i in 570: VirusCore.step(4,0,0,int(i>=200),0,0)
	game._process(.001)
	var hud=game.hud
	var y:float=hud.player_y
	var pose:=VirusCore.step(6,int(game.elapsed/game.PERIOD*1000000),0,0,0,0).to_float32_array()
	if not pose[4] or not is_equal_approx(y,pose[1]): quit(1); return
	for kind in 9:
		for offset in [-1024,-129,-128,0,128,129,1024]:
			var expected:=0 if kind==8 or absf(offset)<=128 else signi(offset)
			if hud.altitude_direction(y+offset,kind)!=expected: quit(2); return
	for i in 360:
		for radius in [15,22,50,85,92.565]:
			var p:Vector2=hud.CENTER+Vector2.UP.rotated(deg_to_rad(i))*radius
			for direction in [-1,1]:
				for target in [true,false]:
					var c:Vector2=hud.chevron_position(p,direction,target)
					if c.distance_to(hud.CENTER)>93.01 or c.distance_to(hud.CENTER)<17. or c.distance_to(p)<10.9:
						print("Clearance ",p,c)
						quit(3)
						return
	print("Altitude signs, level band, missiles and edge placement passed")
	if OS.has_environment("VIRUS_CAPTURE_DIR"):
		hud.contacts=PackedFloat32Array()
		hud.selected=14
		for item in [[0,110,-600,0],[-24,15,900,1],[16,22,-250,2],[30,-14,0,3],[-15,-33,-900,4],[0,-118,900,5],[-95,-12,500,6],[5,6,950,7],[-6,0,-800,8]]:
			hud.contacts.append_array(PackedFloat32Array([(hud.player.x+item[0])*256,y+item[2],(hud.player.y+item[1])*256,0,0,0,item[3]]))
		hud.get_child(1).queue_redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var view:Viewport=game.vr.board if game.vr else root
		var img:=view.get_texture().get_image()
		var side:=roundi(256.*hud.scale.x*img.get_width()/1280.)
		var crop:=img.get_region(Rect2i(img.get_width()-side,0,side,side))
		crop.save_png(OS.get_environment("VIRUS_CAPTURE_DIR").path_join("headset.png" if game.vr else "desktop.png"))
	game.close_game.call_deferred()
