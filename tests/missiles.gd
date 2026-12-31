extends SceneTree

func _initialize():
	var stock:=[]
	var launched:=0
	for i in 660:
		var args:=[4,0,0,int(i>=200),0,0]
		# Two short taps (one entirely within a tick), a long hold,
		# then another attempt with the magazine empty.
		if i in [540,576,612,650]: args.append(55)
		if i in [542,576,638,651]: args.append(183)
		VirusCore.step.callv(args)
		if i<510 or i%6: continue
		var d:=VirusCore.step(3,0,0,0,0,0)
		var n:=d.decode_u32(12)
		if n==0: continue
		var pos:=20+320*200*4+40*n+12
		var ammo:=d.decode_u32(pos+16)
		if stock.is_empty() or stock[-1]!=ammo: stock.append(ammo)
		var active:=0
		for j in d.decode_u32(pos+24):
			if d.decode_float(pos+36+262144+j*28+24)==8.: active+=1
		launched=maxi(launched,active)
	print("Missile stock ",stock," live missiles ",launched)
	quit(0 if stock==[3,2,1,0] and launched==3 else 1)
