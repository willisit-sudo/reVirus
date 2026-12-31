extends RefCounted

# Work only on the presented frame. Preserve the Amiga lettering, colour
# cycling and fading, and keep the original bitplanes intact.
const PREFIX:=["10110","11000","10000","10000","10000",
	"01110","10001","11111","10000","01111"]

static func stamp(img:Image,x:float,y:float,w:float,h:float,ink:Color):
	var sx:=img.get_width()/640.
	var sy:=img.get_height()/200.
	for i in 10:
		for j in 5:
			if PREFIX[i][j]=="0": continue
			var u:=x+w*(j+6*(i/5))
			var v:=y+h*(i%5)
			var a:=Vector2i(roundi(u*sx),roundi(v*sy))
			var b:=Vector2i(roundi((u+w)*sx),roundi((v+h)*sy))
			img.fill_rect(Rect2i(a,b-a),ink)

static func apply(img:Image):
	var sx:=img.get_width()/640.
	var sy:=img.get_height()/200.
	for x in [248,146]:
		var ink:=img.get_pixel(int((x+1)*sx),int(5*sy))
		if ink.r<=ink.g or ink.g!=ink.b: continue
		if img.get_pixel(int((x+2)*sx),int(8*sy))!=ink: continue
		if img.get_pixel(int((x+19)*sx),int(6*sy))!=ink: continue
		stamp(img,x-24,6,2,1,ink)
		if x==146:
			var white:=img.get_pixel(int(329*sx),int(177*sy))
			if white.r>0 and white.r==white.g and white.g==white.b and img.get_pixel(int(67*sx),int(177*sy))==white:
				var line:=Rect2i(roundi(62*sx),roundi(176*sy),roundi(264*sx),roundi(7*sy))
				var words:=img.get_region(line)
				img.fill_rect(line,Color.BLACK)
				img.blit_rect(words,Rect2i(Vector2i.ZERO,line.size),line.position-Vector2i(roundi(24*sx),0))
				stamp(img,304,178,2,1,white)
		return
	# The intro has a silver logo in the upper left.
	var silver:=img.get_pixel(int(23*sx),int(24*sy))
	if silver.r==0 or silver.r!=silver.g or silver.r!=silver.b: return
	for point in [Vector2(22,40),Vector2(73,28),Vector2(94,35),Vector2(153,39)]:
		var col:=img.get_pixel(int(point.x*sx),int(point.y*sy))
		if col.r==0 or col.r!=col.g or col.g!=col.b: return
	var rect:=Rect2i(roundi(20*sx),roundi(13*sy),roundi(218*sx),roundi(46*sy))
	var logo:=img.get_region(rect)
	logo.resize(roundi(166*sx),rect.size.y,Image.INTERPOLATE_NEAREST)
	img.fill_rect(rect,Color.BLACK)
	img.blit_rect(logo,Rect2i(Vector2i.ZERO,logo.get_size()),Vector2i(roundi(72*sx),rect.position.y))
	stamp(img,19,26,4.5,6,silver.darkened(.38))
	stamp(img,17,25,4.5,6,silver)
