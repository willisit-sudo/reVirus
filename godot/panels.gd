extends Node2D

const MINT:=Color("77f8c4")
const LIGHT:=Color("e9f6ff")
const MUTED:=Color("a7bfce")
const SUN:=Color("ffaf68")
var scores:=PackedByteArray()
var data:=PackedInt32Array()
var model:=PackedVector3Array()
var age:=0.
var in_headset:=false
var font:=FontVariation.new()

func _ready():
	visible=false
	font.base_font=ThemeDB.fallback_font
	font.variation_embolden=.65

func show_state(values:PackedInt32Array,delta:float):
	visible=values.size()==7 and values[0]!=0
	if not visible: return
	if model.is_empty():
		model=VirusCore.step(9,0,0,0,0,0).to_vector3_array()
	data=values
	if data[0]==6: scores=VirusCore.step(10,0,0,0,0,0)
	age+=delta
	queue_redraw()

func label(x:float,y:float,s:String,sz:int,col:Color):
	draw_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func backdrop():
	for k in 165:
		var u:=k/164.
		var col:=Color("061427").lerp(Color("236281"),u*u)
		col=col.lerp(Color("ff9967"),pow(u,6.))
		draw_rect(Rect2(0,k*3,1280,3),col)
	var rng:=RandomNumberGenerator.new()
	rng.seed=1988
	for i in 128:
		var pt:=Vector2(rng.randf()*1280,rng.randf()*325)
		draw_circle(pt,rng.randf_range(.45,1.45),Color(1.,1.,1.,rng.randf_range(.12,.67)))
	for i in range(15,0,-1):
		draw_circle(Vector2(956,392),118+i*13,Color(1.,.62,.35,.024))
	draw_circle(Vector2(956,392),118,Color("ffe7ad"),true,-1,true)
	for j in 3:
		var ridge:=PackedVector2Array([Vector2(0,495)])
		for k in 35:
			var h:=rng.randf_range(7.,66.)+25.*sin(k*.68+j)
			ridge.append(Vector2(k*40,430.+j*27.-h*(.35+absf(k-24)*.04)))
		ridge.append(Vector2(1360,495))
		draw_colored_polygon(ridge,[Color("925f65"),Color("474461"),Color("192f45")][j])
	draw_rect(Rect2(0,495,1280,255),Color("123d53"))
	for k in 155:
		var u:=rng.randf()
		var x:=rng.randf_range(0.,1280.)
		var y:=495.+u*u*255.
		var glint:=absf(x-956)<rng.randf_range(12.,124.)
		var c:=Color(1.,.66,.35,.64) if glint else Color(.46,.87,.92,.19)
		draw_rect(Rect2(x+4.*sin(age+k),y,6.+u*55.,1.+u*3.),c)
	for side in [0.,1280.]:
		var sign_x:=1. if side==0. else -1.
		var a:=Vector2(side,462.)
		for k in 14:
			var b:=Vector2(side+sign_x*(rng.randf_range(50.,245.)+k*k*2.),490.+k*22.)
			var tip:=Vector2(side,b.y+18.)
			var col:=Color("165458").lerp(Color("08172a"),k/12.)
			draw_colored_polygon(PackedVector2Array([a,b,tip]),col)
			draw_colored_polygon(PackedVector2Array([a,tip,Vector2(side,a.y)]),col.darkened(.28))
			draw_line(a,b,Color("79dac794"),1.6,true)
			a=b
	draw_rect(Rect2(0,634,1280,116),Color("041221ed"))
	draw_line(Vector2(0,634),Vector2(1280,634),Color("6ed4d774"),1.5)

func ship():
	if model.size()!=18: return
	var basis:=Basis(Vector3.UP,-.55+age*.38)*Basis(Vector3.FORWARD,.29)
	basis=Basis(Vector3.RIGHT,.58*cos(age*.55))*basis
	var points:=PackedVector3Array()
	var space:=PackedVector3Array()
	for i in 9:
		var p:=basis*model[i]
		space.append(p)
		var scale_3d:=1.07*1200./(1200.+p.z)
		points.append(Vector3(939.+p.x*scale_3d,230.+sin(age*1.7)*11.+p.y*scale_3d,p.z))
	var faces:=[]
	for i in 9:
		var idx:=model[9+i]
		var a:=points[int(idx.x)]
		var b:=points[int(idx.y)]
		var c:=points[int(idx.z)]
		var v:=space[int(idx.x)]
		var normal:=(space[int(idx.y)]-v).cross(space[int(idx.z)]-v).normalized()
		if normal.dot(v)<0.: normal=-normal
		if normal.dot(v+Vector3(0,0,1200))>=0.: continue
		var poly:=PackedVector2Array([Vector2(a.x,a.y),Vector2(b.x,b.y),Vector2(c.x,c.y)])
		var tint:=Color("52e594") if i<5 else Color("29ad82")
		if i==8: tint=Color("ff7124")
		tint=tint.darkened(clampf(.20+.24*normal.y+.24*normal.x,0.,.58) if i!=8 else 0.)
		faces.append([-500. if i==8 else (a.z+b.z+c.z)/3.,poly,tint,i])
	faces.sort_custom(func(a,b): return a[0]>b[0])
	for face in faces:
		var tri:PackedVector2Array=face[1]
		draw_colored_polygon(tri,face[2])
		if face[3]==0:
			var glass:=PackedVector2Array([tri[0].lerp(tri[2],.4),tri[1].lerp(tri[2],.4),tri[1].lerp(tri[2],.63),tri[0].lerp(tri[2],.63)])
			draw_colored_polygon(glass,Color("0a3049"))
			draw_line(glass[2],glass[3],Color("98eaff"),3.,true)
		tri.append(tri[0])
		draw_polyline(tri,Color("9afad17d"),1.6,true)

func high_scores():
	draw_rect(Rect2(60,48,728,548),Color("061729f2"))
	label(98,121,"High scores",50,LIGHT)
	for i in 10:
		var y:=177.+i*42.
		var offset:=i*28
		var value:=0
		for j in 4: value=(value<<8)|scores[offset+j]
		var editing:=i==data[1]
		var length:=clampi(data[2],0,23) if editing else 24
		var pilot:=scores.slice(offset+4,offset+4+length).get_string_from_ascii()
		if editing:
			draw_rect(Rect2(84,y-29,676,39),Color("124355"))
			if fmod(age,1.)<.6: pilot+="|"
		else:
			pilot=pilot.replace("_"," ").strip_edges()
		label(100,y,"%02d"%(i+1),19,SUN if editing else MUTED)
		label(162,y,pilot,22,LIGHT)
		draw_string(font,Vector2(602,y),str(value),HORIZONTAL_ALIGNMENT_RIGHT,133,23,MINT)
	if data[3]:
		draw_rect(Rect2(844,66,380,132),Color("061729f2"))
		label(866,114,"COMPETITION ENTRY",20,SUN)
		label(866,167,"%d  %d"%[data[3],data[4]],30,LIGHT)
	if data[1]>=0:
		label(76,703,"Type your name and press Enter",26,MINT)
	elif data[5]:
		label(76,703,"SPACE    Continue",26,MINT)

func _draw():
	if data.is_empty(): return
	backdrop()
	if data[0]==6:
		high_scores()
		return
	if data[0]==5:
		draw_rect(Rect2(60,72,638,450),Color("061729f2"))
		draw_rect(Rect2(60,72,638,5),SUN)
		label(104,147,"ATTACK WAVE   %02d"%data[1],23,SUN)
		label(98,252,"Game over",81,LIGHT)
		draw_line(Vector2(104,305),Vector2(650,305),Color("527388"),1.5)
		label(104,374,"FINAL SCORE",23,MUTED)
		label(104,450,str(data[6]),54,MINT)
		label(418,374,"BEST",23,MUTED)
		label(418,450,str(maxi(data[2],data[6])),44,LIGHT)
		if data[5]:
			draw_rect(Rect2(76,666,128,52),MINT)
			label(98,701,"SPACE",23,Color("071e31"))
			label(226,702,"Continue",26,LIGHT)
		return
	if data[0]==4:
		draw_rect(Rect2(60,58,650,512),Color("061729f2"))
		label(102,127,"ATTACK WAVE   %02d"%data[1],23,MINT)
		label(98,215,"Wave complete",62,LIGHT)
		for j in 3:
			var y:=292.+j*55.
			label(102,y,["Area infected","Area uninfected","Area bonus"][j],24,MUTED)
			label(506,y,str(data[2+j]),26,SUN if j==0 else LIGHT)
		draw_line(Vector2(102,440),Vector2(662,440),Color("527388"),1.5)
		label(102,510,"SCORE",24,MINT)
		label(420,510,str(data[6]),44,LIGHT)
		label(76,703,"SPACE    Continue" if data[5] else "Tallying bonus…",26,MINT)
		return
	ship()
	draw_line(Vector2(77,111),Vector2(146,111),MINT,4.)
	label(164,119,"D. J. BRABEN    /    1988",20,MINT)
	draw_set_transform(Vector2(66,325),0,Vector2(1.,1.22))
	label(0,5,"reVirus",164,Color("124355"))
	label(0,0,"reVirus",164,LIGHT)
	draw_set_transform(Vector2.ZERO)
	if data[0]==2:
		draw_rect(Rect2(76,666,128,52),MINT)
		label(98,701,"SPACE",23,Color("071e31"))
		label(226,702,"Start game",26,LIGHT)
		label(850,701,"R    Redefine keyboard controls",21,MUTED)
	else:
		label(76,702,"Preparing flight…" if data[0]==3 else "Loading…",26,MINT)
		label(981,701,"F10    Pause" if in_headset else "F10    Display",21,MUTED)
