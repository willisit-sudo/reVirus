extends MultiMeshInstance3D

var nozzle:=Vector3.ZERO
var motion:=PackedVector3Array()
var points:=PackedVector3Array()

func _ready():
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	var glow:=ShaderMaterial.new()
	glow.shader=preload("res://spark.gdshader")
	quad.material=glow
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_colors=true
	multimesh.mesh=quad

func project_motion(remaining:float,scroll:Vector3,hull_y:=0.):
	points.clear()
	var count:=0
	var capacity:=motion.size()/3
	if multimesh.instance_count<capacity:
		multimesh.instance_count=nearest_po2(capacity)
	for i in range(0,motion.size(),3):
		var p:=motion[i]
		var last:=motion[i+1]
		var depth:=14.
		var jet:=p.z<0.
		var now:=Vector3.ZERO
		if last.z>0.:
			now=last-motion[i+2]*remaining-scroll
			if now.z<=32.: continue
			depth=now.z/256.
			# Keep the original multicolour pixel mask around each round.
			p.x+=256.*(now.x/now.z-last.x/last.z)
			p.y+=256.*(now.y/now.z-last.y/last.z)
		if p.z==0:
			points.append(p)
			continue
		var col:=Color.hex((int(absf(p.z))<<8)|255)
		var hot:=col.r>.92 and col.b<.42
		var diameter:=21. if hot else 10.
		# Invert the PAL projection at the particle's real depth. The
		# camera uses square pixels in a 1280 by 750 logical viewport.
		var pos:=Vector3((p.x+.5-160.)*4.,(86.-p.y-.5)*3.75,-960.)*(depth/960.)
		var size:=diameter*depth/960.
		if jet and last.z>0.:
			# PAL pixels contain projection rounding and duplicate the same
			# particle. Place a single glow at its actual stereo position.
			if i>=3 and motion[i-3].z<0. and motion[i-2]==last: continue
			var relative:=now-Vector3(0,hull_y,3584)
			if relative.length_squared()<512.*512. and not nozzle.is_zero_approx():
				# The rotating belly plate sits 69 units below the centre.
				# Leave clearance for the full diagonal of a glowing quad.
				if relative.dot(nozzle)<72.+size*181.1: continue
			pos=now*Vector3(1,-1,-1)/256.
		var axes:=Basis.IDENTITY.scaled(Vector3(size,size,1.))
		multimesh.set_instance_transform(count,Transform3D(axes,pos))
		col.a=1. if hot else 0.
		multimesh.set_instance_color(count,col)
		count+=1
	multimesh.visible_instance_count=count
