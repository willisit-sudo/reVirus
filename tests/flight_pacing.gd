extends SceneTree

# Run a fresh process for each climb, crash, fire, turn and boundary replay.
# Mode 5 returns just the tick header when the renderer can reuse the mesh.
func hull(d:PackedByteArray)->PackedVector3Array:
	var result:=PackedVector3Array()
	var n:=d.decode_u32(12)
	if n==0: return result
	var start:=20+320*200*4
	var vs:=d.slice(start,start+12*n).to_vector3_array()
	var cs:=d.slice(start+n*24,start+n*40).to_color_array()
	for j in n:
		if abs(cs[j].a-.84)<.01: result.append(vs[j])
	if result.size():
		var origin:=result[0]
		for j in result.size(): result[j]-=origin
	return result

func _initialize():
	var style:=OS.get_cmdline_user_args()[0]
	var turn:=525 if style=="turn" else (527 if style=="boundary" else -1)
	var serial:=-1
	var events:=[]
	var samples:=0
	var first:=PackedVector3Array()
	var prior:=PackedVector3Array()
	for i in (548 if turn>=0 else 1050):
		var buttons:=int(i>=200 and (i<530 or style!="crash"))
		if style=="fire" and i>540: buttons=3
		var tick:PackedByteArray=VirusCore.step(4,40 if i==turn else 0,0,buttons,0,0)
		if tick.size()<20 or tick.decode_u32(16)!=i+1:
			quit(1)
			return
		samples+=tick.decode_u32(8)
		if i<460: continue
		var d:PackedByteArray=VirusCore.step(5,0,serial,0,0,0)
		if d.size()<20 or d.decode_u32(8)!=0 or d.decode_u32(16)!=i+1:
			quit(2)
			return
		var n:=d.decode_u32(12)
		if n==0:
			if i==turn: quit(3); return
			continue
		var stamp:=d.decode_u32(20+320*200*4+n*40+40)
		if serial!=stamp:
			events.append(i)
			serial=stamp
		if turn<0: continue
		if i<turn: prior=hull(d)
		if i==turn:
			first=hull(d)
			if first.is_empty() or first==prior: quit(4); return
		if i==529:
			var accepted:=hull(d)
			if accepted.size()!=first.size(): quit(5); return
			# Normalizing translated float vertices loses a few low bits.
			for j in first.size():
				if first[j].distance_to(accepted[j])>0.000002: quit(5); return
	print(style," samples ",samples," scenes ",events.size()," response vertices ",first.size())
	quit(0 if events.size()>= (7 if turn>=0 else 90) else 6)
