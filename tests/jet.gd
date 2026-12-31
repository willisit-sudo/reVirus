extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var spark=load("res://sparks.gd").new()
	root.add_child(spark)
	for axis in [Vector3.UP,Vector3.RIGHT,Vector3(1,1,1).normalized()]:
		spark.nozzle=axis
		var origin:=Vector3(0,-256,3584)
		spark.motion=PackedVector3Array()
		for distance in [-60,70,190,190]:
			spark.motion.append_array(PackedVector3Array([Vector3(160,70,-0xff9900),origin+axis*distance,Vector3.ZERO]))
		spark.project_motion(0,Vector3.ZERO,-256)
		if spark.multimesh.visible_instance_count!=1:
			quit(1)
			return
	print("Nozzle clearance and duplicate glow suppression passed")
	quit()
