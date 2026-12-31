extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.set_frustum(200.0/256*.05,Vector2(0,-14.0/256*.05),.05,150)
	var sight=load("res://sight.gd").new()
	root.add_child(sight)
	var shot:=PackedFloat32Array([127,0,0,0,0,0,3,1])
	# A moving contact crosses the tenth point in the ballistic path.
	var actors:=PackedFloat32Array([1397,135,3584,0,0,0,8,1397,-3840,3584,0,0,0,1,1197,135,3584,20,0,0,2])
	sight.update_sight(camera,Vector3.ZERO,0,shot,actors)
	if not sight.aligned or sight.selected!=14 or sight.path.size()!=10:
		print("Intercept failed ",sight.selected," ",sight.path.size())
		quit(1)
		return
	sight.update_sight(camera,Vector3.ZERO,0,shot,actors.slice(0,14))
	if sight.selected!=-1 or sight.path.is_empty(): quit(2); return
	shot[7]=0
	sight.update_sight(camera,Vector3.ZERO,0,shot,actors)
	if not sight.path.is_empty(): quit(3); return
	var fuel:=[]
	for i in 700:
		VirusCore.step(4,0,0,int(i>=200 and i<491),0,0)
		if i<490 or i%6: continue
		var d:PackedByteArray=VirusCore.step(3,0,0,0,0,0)
		var n:=d.decode_u32(12)
		if not n: continue
		var offset:=20+320*200*4+n*40+12
		var units:=d.decode_u32(offset+32)
		if fuel.is_empty() or units!=fuel[-1]: fuel.append(units)
		var aim:PackedByteArray=VirusCore.step(7,0,0,0,0,0)
		if aim.size()!=32 or aim!=VirusCore.step(7,0,0,0,0,0): quit(4); return
		if i==510 and aim.decode_float(28)!=1.: quit(5); return
	print("Moving intercept, missile, waiting contact, empty gauge, launch and landing ",fuel)
	quit(0 if fuel.size()>2 and fuel[0]==3581 and fuel[1]==3606 and fuel[-1]==4081 else 6)
