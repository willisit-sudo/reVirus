extends SceneTree
func _initialize():
	if "vr" in OS.get_cmdline_user_args(): VirusCore.step(11,1,0,0,0,0)
	var serial:=-1
	var total:=0
	var missing:=0
	var farthest:=0.
	var surround:="vr" in OS.get_cmdline_user_args()
	for i in 640:
		var args:=[4,0,0,int(i>=200 and i<546),0,0]
		VirusCore.step.callv(args)
		if i<570 or i%12!=7:continue
		var d:=VirusCore.step(5,0,serial,0,0,0)
		var n:=d.decode_u32(12)
		if not n:continue
		var pos:=256020+n*40
		var eye:=d.slice(pos,pos+12).to_vector3_array()[0]
		var count:=d.decode_u32(pos+36)
		serial=d.decode_u32(pos+40)
		pos+=48+262144
		var a:=d.slice(pos,pos+28*count).to_float32_array()
		pos+=28*count+4
		var travel:=d.slice(pos,pos+count*12).to_vector3_array()
		pos+=count*12
		var vertices:=d.slice(256020,256020+n*12).to_vector3_array()
		var moves:=d.slice(pos,pos+n*12).to_vector3_array()
		var moving:={}
		for j in n:
			if moves[j]==Vector3.ZERO: continue
			if not moving.has(moves[j]): moving[moves[j]]=[]
			moving[moves[j]].append(vertices[j])
		for j in count:
			var k:=7*j
			var kind:=int(a[k+6])&15
			var delta:=Vector3(a[k],a[k+1],a[k+2])-eye
			delta.z=wrapf(delta.z,-32768,32768)
			delta.x=wrapf(delta.x,-32768,32768)
			var point:=delta*Vector3(1,-1,-1)/256.
			if kind!=int(OS.get_cmdline_user_args()[1]): continue
			if surround:
				if Vector2(point.x,point.z).length()>46.: continue
			else:
				if -point.z>74 or -point.z<2 or abs(point.x)>-.60*point.z or point.y>-.26*point.z or point.y<.43*point.z: continue
			var movement:=travel[j]*Vector3(1,-1,-1)/256.
			if movement==Vector3.ZERO: continue
			var nv:=0
			for v in moving.get(movement,[]):
				if v.distance_to(point)<2: nv+=1
			total+=1
			farthest=maxf(farthest,Vector2(point.x,point.z).length() if surround else -point.z)
			if nv<3:
				print("Missing ",kind," at ",point," motion ",movement)
				missing+=1
	print("total ",total," missing ",missing," farthest ",farthest)
	quit(0 if missing==0 and total>0 else 1)
