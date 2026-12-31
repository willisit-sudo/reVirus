extends Node2D

const AQUA := Color("81ffdf")
const GOLD := Color("ffe492")
const DARK := Color("041422df")
const SCREEN := Rect2(17,17,1246,716)
const LIFE := 22
var path:=PackedVector2Array()
var selected:=-1
var target:=Vector2.ZERO
var aligned:=false
var enabled:=true
var projection:Projection
var spatial:=false
var target_world:=Vector3.ZERO
var tip_world:=Vector3.ZERO

# The frustum includes the Amiga horizon offset. Project into the logical
# canvas, independently of window size, HUD scale and 3D render scale.
func project(p:Vector3)->Vector2:
	if p.z<32.: return Vector2(-10000,-10000)
	if spatial: return Vector2(640.+960.*p.x/p.z,322.5+960.*p.y/p.z)
	var q:=projection*Vector4(p.x,-p.y,-p.z,1.)
	return Vector2(640.*(1.+q.x/q.w),375.*(1.-q.y/q.w))

func update_sight(camera:Camera3D,eye:Vector3,ship_y:float,shot:PackedFloat32Array,contacts:PackedFloat32Array):
	selected=-1
	aligned=false
	path.clear()
	queue_redraw()
	if not enabled or shot.size()!=8 or shot[7]==0.: return
	projection=camera.get_camera_projection()
	var muzzle:=Vector3(shot[0],shot[1],shot[2])
	if muzzle.length()<100.: return
	var speed:=muzzle+Vector3(shot[3],shot[4],shot[5])
	var start:=Vector3(0,ship_y,3584)
	var best:=INF
	var end:=10
	# A round starts one muzzle vector from the centre. $60a48 moves
	# it before $60e5a applies gravity. Ignore the random spread.
	var points:=PackedVector3Array()
	for t in range(1,LIFE+1):
		points.append(start+muzzle+speed*t+Vector3.UP*(shot[6]*t*(t-1)*.5))
	for i in range(0,contacts.size(),7):
		if (int(contacts[i+6])&15)==8 or (contacts[i+1]==-3840. and int(contacts[i+6])&16==0): continue
		var p:=Vector3(contacts[i],contacts[i+1],contacts[i+2])-eye
		p.x=wrapf(p.x,-32768.,32768.)
		p.z=wrapf(p.z,-32768.,32768.)
		var screen:=project(p)
		if not SCREEN.has_point(screen) or p.distance_squared_to(start)>pow(256.*32.,2): continue
		var velocity:=Vector3(contacts[i+3],contacts[i+4],contacts[i+5])
		for j in LIFE:
			var miss:Vector3=(p+velocity*(j+1)-points[j]).abs()
			var error:=maxf(miss.x,maxf(miss.y,miss.z))
			if error>=best or error>1536. or not SCREEN.has_point(project(points[j])): continue
			best=error
			selected=i
			target=screen
			target_world=p
			aligned=error<160.
			end=j+1
	for j in end:
		var point:=project(points[j])
		if not SCREEN.has_point(point): break
		tip_world=points[j]
		path.append(point)

func stroke(a:Vector2,b:Vector2,col:Color):
	draw_line(a,b,DARK,4.,true)
	draw_line(a,b,col,1.8,true)

func _draw():
	if path.is_empty(): return
	var col:=GOLD if aligned else AQUA
	var tip:=path[-1]
	if selected>=0:
		for x in [-1.,1.]:
			for y in [-1.,1.]:
				var corner:=target+Vector2(x,y)*21.
				stroke(corner,corner-Vector2(x*8.,0),GOLD)
				stroke(corner,corner-Vector2(0,y*8.),GOLD)
	draw_arc(tip,9,0,TAU,40,DARK,4.,true)
	draw_arc(tip,9,0,TAU,40,col,1.7,true)
	for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		stroke(tip+d*9.,tip+d*15.,col)
	if aligned: draw_circle(tip,2.5,GOLD,true,-1,true)
