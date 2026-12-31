extends SceneTree

func _initialize():
	var legacy:=OS.get_cmdline_user_args().has("baseline")
	if OS.get_cmdline_user_args().has("surround"): VirusCore.step(11,1,0,0,0,0)
	var audio:=PackedByteArray()
	var states:=PackedByteArray()
	var moving:=0
	var dots:=0
	var missiles:=0
	var actors:=0
	var serial:=-1
	for i in 820:
		var args:=[4,0,0,3 if i>=530 else int(i>=200),0,0]
		if i==554: args.append(55)
		if i==572: args.append(183)
		var tick:PackedByteArray=VirusCore.step.callv(args)
		audio.append_array(tick.slice(20))
		if i<490: continue
		var d:PackedByteArray=VirusCore.step(5,0,serial,0,0,0)
		var n:=d.decode_u32(12)
		if not n: continue
		var pos:=20+320*200*4+n*40+12
		serial=d.decode_u32(pos+28)
		var count:=d.decode_u32(pos+24)
		states.append_array(d.slice(pos,pos+36))
		pos+=36+262144
		states.append_array(d.slice(pos,pos+count*28))
		if legacy: continue
		var motion:=pos+count*28+4
		for j in count:
			var v:=d.slice(motion+j*12,motion+j*12+12).to_vector3_array()[0]
			if v.length()>0:
				if d.decode_float(pos+j*28+24)==8.: missiles+=1
				else: actors+=1
		motion+=count*12
		for v in d.slice(motion,motion+n*12).to_vector3_array():
			if v.length()>0: moving+=1
		var traces:=d.slice(motion+n*12).to_vector3_array()
		for k in range(0,traces.size(),3):
			if traces[k+1].z>0 and traces[k+2].length()>0: dots+=1
	print("Audio ",hash(audio)," gameplay ",hash(states)," actors ",actors," missiles ",missiles," vertices ",moving," particles ",dots)
	quit(0 if legacy or (actors and missiles and moving and dots) else 1)
