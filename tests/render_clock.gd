extends SceneTree
func _initialize():
	var audio:=PackedByteArray()
	var view:PackedByteArray
	var extra:=int(OS.get_cmdline_user_args()[0])
	var changed:=0
	for i in 630:
		var tick:PackedByteArray=VirusCore.step(4,0,0,int(i>=200),0,0)
		audio.append_array(tick.slice(20))
		if i<520: continue
		view=VirusCore.step(3,0,0,0,0,0)
		for j in extra:
			var tmp:PackedByteArray=VirusCore.step(3,(j+1)*300000,0,0,0,0)
			if tmp.decode_u32(16)!=i+1 or tmp.decode_u32(8)!=0:
				quit(1)
				return
			if tmp!=view:changed+=1
	print("ticks ",view.decode_u32(16)," samples ",audio.size()/8," audio ",hash(audio)," frame ",hash(view)," fractional differences ",changed)
	quit()
