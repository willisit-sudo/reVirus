extends SceneTree

# Continuous vertical thrust. Check old position checkpoints, 60 Hz clock
# and sub-frame motion at 120 FPS, independent of how often we draw.
func _initialize():
	var reference:={521:785, 527:715, 551:335, 557:215, 569:-55, 797:-11157, 1049:-24250}
	var last:=0.
	var first:=-1
	var count:=0
	var worst:=0.
	var speed:=0.
	var frame:=0
	for i in 1049:
		VirusCore.step(4,0,0,int(i>=200),0,0)
		if i+1<521: continue
		var state:PackedByteArray=VirusCore.step(6,0,0,0,0,0)
		var p:=state.to_float32_array()
		if p.size()!=6 or p[4]!=1.: quit(1); return
		if reference.has(i+1) and absf(p[1]-reference[i+1])>.01:
			print("Altitude mismatch ",i+1," ",p)
			quit(2)
			return
		if first<0: first=int(p[3])
		count=int(p[3])-first
		while frame*1000000<(i+2-521)*19968*120:
			var fraction:=roundi((frame*1000000.-(i+1-521)*19968*120)/(19968*120)*1000000.)
			var y:float=VirusCore.step(6,fraction,0,0,0,0).decode_float(4)
			var dy:=last-y
			if frame>1: worst=maxf(worst,absf(dy-speed))
			if frame>0 and dy<=0: print("Stall ",i," ",dy); quit(3); return
			speed=dy
			last=y
			frame+=1
		if VirusCore.step(6,0,0,0,0,0)!=state: quit(4); return
	print("Steps ",count," frames ",frame," peak change in frame displacement ",worst)
	quit(0 if absf(count-528*.019968*60)<1 and worst<1. else 5)
