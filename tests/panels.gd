extends SceneTree

func _initialize():
	var stages:=[]
	var model:=VirusCore.step(9,0,0,0,0,0).to_vector3_array()
	if model.size()!=18: quit(1); return
	for k in range(9,18):
		for axis in 3:
			if model[k][axis]<0 or model[k][axis]>=9: quit(2); return
	for i in 620:
		var args:=[4,0,0,0,0,0]
		if i==510: args.append(64)
		if i==516: args.append(192)
		VirusCore.step.callv(args)
		var info:=VirusCore.step(8,0,0,0,0,0).to_int32_array()
		if stages.is_empty() or stages[-1]!=info[0]: stages.append(info[0])
	print("Title, prompt, start and gameplay ",stages)
	quit(0 if stages==[1,2,3,0] else 3)
