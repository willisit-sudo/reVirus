extends SceneTree

# Take off and cut thrust on each life. Skip explosion waits with Space.
func _initialize():
	var launches:=0
	var until:=0
	var flying:=false
	var press:=-1
	var ending:=false
	var stage:=-1
	for i in 3400:
		var args:=[4,0,0,int(i>=200 and ((not flying and launches<3) or i<until) and not ending),0,0]
		if i==press: args.append(64)
		if i==press+5 and press>=0: args.append(192)
		VirusCore.step.callv(args)
		if i<480: continue
		var info:=VirusCore.step(8,0,0,0,0,0).to_int32_array()
		if info[0]!=stage:
			stage=info[0]
			print(i," state ",info," launches ",launches)
		if stage==5:
			if info[5] and not ending:
				if info[1]!=1 or launches!=3: quit(1); return
				ending=true
				press=i+5
			continue
		if stage==6 and info[5]:
			var table:=VirusCore.step(10,0,0,0,0,0)
			quit(0 if ending and table.size()==280 else 2)
			return
		var active:=VirusCore.step(6,0,0,0,0,0).decode_float(16)>0.
		if active and not flying and i>until:
			launches+=1
			until=i+46
		if not active and flying and i>until and launches<3: press=i+8
		flying=active
	quit(3)
