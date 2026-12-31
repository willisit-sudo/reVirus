extends Node2D

const CENTER := Vector2(1151,127)
const RANGE := 91.0
const R := 99.0
const MINT := Color("69f4c2")
const INK := Color("091e2bf5")
const LABEL := Color("b5d1dc")
var radar := ShaderMaterial.new()
var texture: ImageTexture
var updated := -1
var stats := PackedInt32Array()
var contacts := PackedFloat32Array()
var selected := -1
const COLOURS := ["ff6962","ffcf54","e795ff","93dbff","ff924f","f9a4bf","ff6167","e4edff","69f4c2"]
var show_fps := false
var player := Vector2.ZERO
var player_y:=0.
var font := FontVariation.new()

func _ready():
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = .55
	radar.shader = preload("res://radar.gdshader")
	radar.set_shader_parameter("radius",RANGE)
	var map := ColorRect.new()
	map.size = Vector2.ONE*R*2
	map.position = CENTER-Vector2.ONE*R
	map.material = radar
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map)
	var marks := Node2D.new()
	marks.draw.connect(draw_marks.bind(marks))
	add_child(marks)

func unpack(data:PackedByteArray,offset:int,eye:Vector3,coast:ShaderMaterial)->int:
	player=Vector2(eye.x,eye.z+14.)
	stats=data.slice(offset,offset+36).to_int32_array()
	offset+=36
	if updated!=stats[5]:
		updated=stats[5]
		var img:=Image.create_from_data(256,256,false,Image.FORMAT_RGBA8,data.slice(offset,offset+262144))
		if texture==null:
			texture=ImageTexture.create_from_image(img)
			radar.set_shader_parameter("atlas",texture)
			coast.set_shader_parameter("atlas",texture)
		else: texture.update(img)
	offset+=262144
	radar.set_shader_parameter("centre",player)
	contacts=data.slice(offset,offset+stats[6]*28).to_float32_array()
	get_child(1).queue_redraw()
	queue_redraw()
	return offset+stats[6]*28

func plate(rect:Rect2):
	var style:=StyleBoxFlat.new()
	style.bg_color=INK
	style.set_corner_radius_all(13)
	style.border_color=Color("caefff65")
	style.set_border_width_all(1)
	style.shadow_color=Color("01132640")
	style.shadow_size=5
	draw_style_box(style,rect)

func text_at(x:float,y:float,value:String,size:int,color:Color):
	draw_string(font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _draw():
	if stats.is_empty(): return
	plate(Rect2(22,22,613,72))
	draw_rect(Rect2(39,39,4,38),MINT)
	text_at(55,66,"reVirus",22,MINT)
	for x in [150,299,424,509]:
		draw_line(Vector2(x,36),Vector2(x,80),Color("46616d"),1,true)
	# Same reserve, low and critical limits as the flight panel at $64b72.
	var units:=clampi(stats[8],0,4096)
	var tint:=Color("ff7265") if units<341 else (Color("ffd269") if units<=682 else MINT)
	plate(Rect2(22,101,300,32))
	text_at(39,122,"FUEL",14,tint)
	var fraction:=units/4096.
	for k in 20:
		var bar:=Rect2(89+k*8.5,112,6.5,11)
		draw_rect(bar,Color("364e57"))
		bar.size.x*=clampf(fraction*20.-k,0.,1.)
		if bar.size.x>0: draw_rect(bar,tint)
	var percent:=0 if not units else maxi(1,roundi(100.*fraction))
	text_at(268,122,"%d%%"%percent,14,tint)
	if show_fps:
		plate(Rect2(331,101,94,32))
		text_at(343,122,"%d FPS" % Engine.get_frames_per_second(),15,MINT)
	var xcoords:=[169,317,442]
	for i in 3:
		var x:int=xcoords[i]
		text_at(x,47,["SCORE","BEST","WAVE"][i],13,LABEL)
		text_at(x,78,str(stats[i]),25,Color.WHITE)
	# The Amiga ship counter excludes the active lander.
	for i in 2:
		var y:=44.+i*28.
		var x:=531.
		if i==0:
			draw_colored_polygon(PackedVector2Array([Vector2(x,y+6),Vector2(x+13,y-9),Vector2(x+26,y+6),Vector2(x+13,y+3)]),MINT)
			draw_line(Vector2(x+13,y-8),Vector2(x+13,y+3),Color("199879"),2,true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(x,y+4),Vector2(x+4,y-3),Vector2(x+21,y-3),Vector2(x+27,y),Vector2(x+21,y+3)]),Color.WHITE)
			draw_line(Vector2(x+8,y+3),Vector2(x+11,y-3),Color("ff7247"),4,true)
		text_at(570,y+6,"× %d"%stats[3+i],18,Color.WHITE)
	draw_set_transform(Vector2((1280./scale.x-1280.),0))
	draw_circle(CENTER,R+10,INK,true,-1,true)
	draw_arc(CENTER,R+10,0,TAU,160,Color("c9edfdbe"),1.4,true)
	for i in 48:
		var d:=Vector2.UP.rotated(i*TAU/48)
		draw_line(CENTER+d*(R+1),CENTER+d*(R+(8 if i%4==0 else 4)),MINT if i%12==0 else LABEL,1.6,true)

# $641ca starts the lander at (1024,1024) in 1/256-tile units.
const BASE:=Vector2(4,4)

func bearing(c:Vector2)->Vector2:
	return ((c-player+Vector2(128,128)).posmod(256.)-Vector2(128,128))*Vector2(1,-1)

func draw_base(marks:Node2D):
	var home:=bearing(BASE)
	var d:=home.length()
	var dir:=home.normalized()
	if d<1.:
		marks.draw_arc(CENTER,14.,0.,TAU,48,INK,5.,true)
		marks.draw_arc(CENTER,14.,0.,TAU,48,MINT,2.,true)
		return
	var p:=CENTER+dir*clampf(sqrt(d/RANGE)*R,21.,R-11.)
	if d>RANGE:
		var tip:=CENTER+dir*(R+2.)
		var side:=dir.orthogonal()*6.
		marks.draw_colored_polygon(PackedVector2Array([tip,p+side,p-side]),MINT)
	marks.draw_circle(p,10.,INK,true,-1,true)
	marks.draw_arc(p,8.5,0.,TAU,36,MINT,1.7,true)
	# A landing-pad H stays legible against both land and lost coverage.
	for x in [-3.,3.]:
		marks.draw_line(p+Vector2(x,-4.5),p+Vector2(x,4.5),MINT,2.,true)
	marks.draw_line(p+Vector2(-3,0),p+Vector2(3,0),MINT,2.,true)

# Guest Y increases downwards. Half a terrain tile is close enough
# to level for the gun sight. Compare with the lander, never the headset.
func altitude_direction(enemy_y:float,kind:int)->int:
	if kind==8 or absf(enemy_y-player_y)<=128.: return 0
	return -1 if enemy_y<player_y else 1

func chevron_position(p:Vector2,direction:int,target:bool)->Vector2:
	var gap:=14. if target else 11.
	var centre:=p+Vector2(0,direction*gap)
	# Keep the arrow pointing the same way when pushed beside the icon.
	if centre.distance_to(CENTER)>R-6. or centre.distance_to(CENTER)<19.:
		var side:=-1. if p.x>CENTER.x else 1.
		if p.distance_to(CENTER)<32.: side=-side
		centre=p+Vector2(side*(gap+2.),direction*2.)
		centre=CENTER+(centre-CENTER).limit_length(R-6.)
	return centre

func draw_altitude(marks:Node2D,p:Vector2,direction:int,col:Color,target:bool):
	var centre:=chevron_position(p,direction,target)
	var line:=PackedVector2Array([centre+Vector2(-5,-2*direction),centre+Vector2(0,2.5*direction),centre+Vector2(5,-2*direction)])
	marks.draw_polyline(line,INK,5.6,true)
	marks.draw_polyline(line,col.lightened(.32),2.7,true)

func draw_marks(marks:Node2D):
	for i in range(0,contacts.size(),7):
		if contacts[i+1]==-3840. and int(contacts[i+6])&16==0: continue
		var c:=Vector2(contacts[i],contacts[i+2])/256.
		var delta:=bearing(c)
		var kind:=int(contacts[i+6])&15
		var col:=Color(COLOURS[kind])
		var dist:=minf(.935,sqrt(delta.length()/RANGE))
		var p:=CENTER+delta.normalized()*maxf(15.,dist*R)
		if delta==Vector2.ZERO: p=CENTER+Vector2.UP*15.
		var direction:=altitude_direction(contacts[i+1],kind)
		if direction: draw_altitude(marks,p,direction,col,i==selected)
		marks.draw_circle(p,6.6,INK,true,-1,true)
		match kind:
			0, 6:
				marks.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-5.5),p+Vector2(5,3.5),p+Vector2(-5,3.5)]),col)
				if kind==6: marks.draw_circle(p,1.4,INK)
			1:
				marks.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-5.5),p+Vector2(5.5,0),p+Vector2(0,5.5),p+Vector2(-5.5,0)]),col)
			2, 7:
				marks.draw_rect(Rect2(p-Vector2.ONE*3.8,Vector2.ONE*7.6),col,kind==2,-1. if kind==2 else 2.)
			3, 4:
				marks.draw_circle(p,4.,col,kind==3,-1. if kind==3 else 2.,true)
			_:
				for j in 2:
					var axis:=Vector2.RIGHT.rotated(PI*.5*j+(.785 if kind==5 else 0.))
					marks.draw_line(p-axis*4.,p+axis*4.,col,2.3,true)
		if i==selected:
			marks.draw_arc(p,8.5,0,TAU,36,INK,4.,true)
			marks.draw_arc(p,8.5,0,TAU,36,Color("ffe492"),1.8,true)
	draw_base(marks)
	marks.draw_circle(CENTER,10,INK,true,-1,true)
	marks.draw_colored_polygon(PackedVector2Array([CENTER+Vector2(0,-9),CENTER+Vector2(7,6),CENTER+Vector2(0,3),CENTER+Vector2(-7,6)]),Color.WHITE)

func set_size_factor(factor:float):
	scale=Vector2.ONE*factor
	var shift:=Vector2(1280./factor-1280.,0)
	get_child(0).position=CENTER-Vector2.ONE*R+shift
	get_child(1).position=shift
	queue_redraw()
