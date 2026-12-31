extends SceneTree

# Graphical test. Place the same spark behind and in front of the real hull.
func _initialize():
	call_deferred("run")

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	for i in 580:
		VirusCore.step(4,0,0,int(i>=200),0,0)
	game.display(VirusCore.step(3,0,0,0,0,0))
	var spark=game.sparks
	var y:=86.-256./14.
	var colours:=[]
	for depth in [0.,17.,11.]:
		spark.motion=PackedVector3Array()
		if depth:
			spark.motion=PackedVector3Array([Vector3(159.5,y-.5,0xff9900),Vector3(0,0,depth*256.),Vector3.ZERO])
		spark.project_motion(0.,Vector3.ZERO)
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		colours.append(img.get_pixel(img.get_width()/2,roundi(img.get_height()*y/200.)))
	print("Hull / behind / in front ",colours)
	quit(0 if colours[0]==colours[1] and colours[2].r>colours[0].r+.2 else 1)
