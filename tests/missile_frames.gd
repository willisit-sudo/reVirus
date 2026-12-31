extends SceneTree

# Advance the same three seconds of flight at a requested presentation rate.
# A missile's world position must progress between PAL ticks, including
# during the mouse preview that reuses the current scene.
func _initialize(): run.call_deferred()

func run():
	var hz:=int(OS.get_cmdline_user_args()[0])
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_process_input(false)
	game.motion=Vector2.ZERO
	for i in 540: VirusCore.step(4,0,0,int(i>=200),0,0)
	game.pending=[55,183]
	var previous:=Vector3.ZERO
	var samples:=0
	var stalls:=0
	var jumps:=0
	var max_speed:=0.
	for frame in 3*hz:
		game._process(1./hz)
		var c:PackedFloat32Array=game.hud.contacts
		for j in range(0,c.size(),7):
			if (int(c[j+6])&15)!=8: continue
			var point:=Vector3(c[j],c[j+1],c[j+2])
			if samples:
				var delta:=point-previous
				delta.x=wrapf(delta.x,-32768,32768)
				delta.z=wrapf(delta.z,-32768,32768)
				var speed:=delta.abs()[delta.abs().max_axis_index()]*hz
				max_speed=maxf(max_speed,speed)
				if speed<.01: stalls+=1
				# Maximum component 160 guest units per six PAL periods.
				if speed>160./(6.*game.PERIOD)+1.: jumps+=1
			previous=point
			samples+=1
	print(hz," Hz samples ",samples," stalls ",stalls," jumps ",jumps," peak ",max_speed," final ",previous)
	if samples<2*hz or stalls or jumps: quit(1); return
	game.close_game.call_deferred()
