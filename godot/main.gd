extends Node3D

const PERIOD := 0.019968
const VIEWS := ["Original", "HD", "Enhanced"]
var mode := 2
var vr:Node3D
@onready var overlay:TextureRect=$Overlay
var elapsed := 0.0
var keys := {KEY_SPACE:64, KEY_ENTER:68, KEY_ESCAPE:69, KEY_BACKSPACE:65,
	KEY_TAB:66, KEY_SHIFT:96, KEY_CTRL:99, KEY_ALT:100, KEY_UP:76,
	KEY_DOWN:77, KEY_RIGHT:78, KEY_LEFT:79, KEY_DELETE:70}
var pending := []
var taps := 0
var motion := Vector2.ZERO
var mesh_serial := -1
var camera_origin := Vector3.ZERO
var capture_tick := -1
var contact_end:=PackedFloat32Array()
var contact_travel:=PackedVector3Array()
var surface := ArrayMesh.new()
var picture: ImageTexture
var playback: AudioStreamGeneratorPlayback
var tick: Callable = VirusCore.step
var testing := "--smoke" in OS.get_cmdline_user_args()

var closing := false
var settings := preload("res://display.gd").new()
var sparks := preload("res://sparks.gd").new()
var shadows := Node2D.new()
var panels:=preload("res://panels.gd").new()
var sight := preload("res://sight.gd").new()
var hud := preload("res://hud.gd").new()
var mat := ShaderMaterial.new()

func _ready():
	if "--original" in OS.get_cmdline_user_args(): mode=0
	elif "--hd" in OS.get_cmdline_user_args(): mode=1
	get_tree().auto_accept_quit = false
	var rows := {1:"1234567890-=",16:"QWERTYUIOP[]",32:"ASDFGHJKL;'",49:"ZXCVBNM,./"}
	for row in rows:
		for i in rows[row].length():
			keys[rows[row].unicode_at(i)] = row+i
	for i in 10:
		keys[KEY_F1+i] = 80+i
	$ViewRig/Camera3D.set_frustum(200.0/256*0.05, Vector2(0,-14.0/256*0.05),0.05,150)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://sky.gdshader")
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at(Vector3(-0.72,-0.88,0.45))
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 1.5
	$Landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	env.sky.sky_material = sky
	$ViewRig/Camera3D.environment = env
	add_child(sight)
	sight.visible=false
	add_child(hud)
	hud.visible = false
	add_child(panels)
	add_child(settings)
	add_child(shadows)
	move_child(shadows,$Overlay.get_index())
	shadows.draw.connect(draw_shadows)
	add_child(sparks)
	move_child(sparks,$Overlay.get_index())
	mat.shader = preload("res://coast.gdshader")
	$Landscape.material_override = mat
	$Landscape.mesh = surface
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 48000
	stream.buffer_length = 0.15
	$Audio.stream = stream
	$Audio.play()
	playback = $Audio.get_stream_playback()
	var preview:bool="--look-test" in OS.get_cmdline_user_args()
	if preview or "--vr" in OS.get_cmdline_user_args():
		vr=preload("res://headset.gd").new()
		add_child(vr)
		if not vr.setup(self,preview):
			vr.queue_free()
			vr=null
	switch_view(mode)
	if testing:
		set_process(false)
		smoke()
	else:
		get_window().focus_entered.connect(capture_mouse)
		get_window().mouse_entered.connect(capture_mouse)
		capture_mouse()

func capture_mouse():
	if not closing and not testing and not settings.visible and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func switch_view(index):
	mesh_serial = -1
	capture_tick = -1
	taps = 0
	panels.visible=false
	mode = index
	if vr:
		DisplayServer.window_set_title("reVirus  ·  VR    |    Home  Recenter    F10  Pause")
		return
	DisplayServer.window_set_title("reVirus  ·  " + VIEWS[mode] + "    |    F10  Display    F12  Change view    F11  Fullscreen")

func _input(event):
	if testing: return
	if vr:
		if event is InputEventKey and not event.echo:
			if event.physical_keycode in [KEY_HOME,KEY_F10,KEY_F12]:
				if event.pressed and event.physical_keycode==KEY_HOME: vr.recenter()
				if event.pressed and event.physical_keycode==KEY_F10: vr.toggle_pause()
				return
		if vr.paused or not vr.focused:
			if event is InputEventKey:
				if event.pressed and event.physical_keycode==KEY_ESCAPE: close_game()
				if not event.pressed and event.physical_keycode in keys: pending.append(keys[event.physical_keycode]+128)
			return
	if event is InputEventMouseButton and event.pressed and not settings.visible and mode==2:
		if event.button_index==MOUSE_BUTTON_LEFT: taps |= 1
		if event.button_index==MOUSE_BUTTON_RIGHT: taps |= 2
	if event is InputEventMouseMotion and not settings.visible:
		motion += event.screen_relative
	if event is InputEventKey and not event.echo:
		var key = event.physical_keycode
		if event.pressed and (key == KEY_F10 or (settings.visible and key == KEY_ESCAPE)):
			settings.toggle()
			get_viewport().set_input_as_handled()
			return
		if settings.visible and key != KEY_F11:
			if not event.pressed and key in keys: pending.append(keys[key]+128)
			return
		if key == KEY_F9 and mode==2:
			if event.pressed: sight.enabled=not sight.enabled
			return
		if key == KEY_ESCAPE and event.pressed:
			close_game()
		elif key == KEY_F12 and event.pressed:
			switch_view((mode+1)%3)
		elif key == KEY_F11 and event.pressed:
			var full := get_window().mode == Window.MODE_FULLSCREEN
			settings.set_full(not full)
		elif key in keys:
			pending.append(keys[key] + (0 if event.pressed else 128))

func advance(buttons:int,clock_only:=false) -> PackedByteArray:
	var scale_factor := minf(get_window().size.x/1280.0,get_window().size.y/750.0)
	var args := [4 if clock_only else mode,int(motion.x),int(motion.y),buttons,roundi(1280*scale_factor),roundi(750*scale_factor)]
	args.append_array(pending)
	motion = Vector2.ZERO
	pending.clear()
	var data: PackedByteArray = tick.callv(args)
	if data.size() < 20:
		push_error("reVirus stopped. Check engine.log or vr-engine.log.")
		get_tree().quit(1)
		return data
	var samples := data.decode_u32(8)
	if playback.can_push_buffer(samples):
		playback.push_buffer(data.slice(20,20+samples*8).to_vector2_array())
	return data

func display(data:PackedByteArray):
	if data.is_empty(): return
	var w := data.decode_u32(0)
	var h := data.decode_u32(4)
	var n := data.decode_u32(12)
	var begin := 20+data.decode_u32(8)*8
	var end := begin+w*h*4
	var img := Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,data.slice(begin,end))
	if mode!=2: preload("res://branding.gd").apply(img)
	if picture == null or picture.get_size() != Vector2(w,h):
		picture = ImageTexture.create_from_image(img)
		overlay.texture = picture
	else:
		picture.update(img)
	$Landscape.visible = n > 0
	hud.visible = n > 0
	sight.visible = n > 0 and vr==null
	sparks.visible = n > 0
	shadows.visible = n > 0 and vr==null
	if n == 0:
		mesh_serial = -1
		capture_tick = -1
		return
	var tail := end+n*40
	var eye:Vector3=data.slice(tail,tail+12).to_vector3_array()[0]/256.0
	camera_origin=eye
	mat.set_shader_parameter("lift",0.)
	mat.set_shader_parameter("eye",eye)
	mat.set_shader_parameter("scroll",Vector3.ZERO)
	var offset:=hud.unpack(data,tail+12,eye,mat)
	capture_tick=data.decode_u32(offset)
	offset+=4
	contact_end=hud.contacts.duplicate()
	var size:int=hud.stats[6]*12
	contact_travel=data.slice(offset,offset+size).to_vector3_array()
	offset+=size
	var travel:=data.slice(offset,offset+n*12)
	if vr: sparks.nozzle=VirusCore.step(12,0,0,0,0,0).to_vector3_array()[0].normalized()
	sparks.motion=data.slice(offset+n*12).to_vector3_array()
	update_combat(0.,Vector3.ZERO)
	# A bank can expose a different set of faces at the same vertex count.
	mesh_serial=hud.stats[7]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.slice(end,end+n*12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = data.slice(end+n*12,end+n*24).to_vector3_array()
	arrays[Mesh.ARRAY_COLOR] = data.slice(end+n*24,tail).to_color_array()
	arrays[Mesh.ARRAY_CUSTOM0]=travel.to_float32_array()
	surface.clear_surfaces()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))

func update_combat(remaining:float,shift:Vector3,hull_y:=0.):
	mat.set_shader_parameter("remaining",remaining)
	for i in contact_travel.size():
		var v:=contact_travel[i]*remaining
		for j in 3:
			hud.contacts[i*7+j]=contact_end[i*7+j]-v[j]
	sparks.project_motion(remaining,shift*256.,hull_y)
	shadows.queue_redraw()

func _process(delta):
	if vr and (vr.paused or not vr.focused):
		motion=Vector2.ZERO
		taps=0
		return
	if settings.visible:
		taps=0
		return
	# Only a completed PAL period consumes input or generates audio.
	elapsed += minf(delta,.25)
	while elapsed >= PERIOD:
		elapsed -= PERIOD
		var data := advance((Input.get_mouse_button_mask() & 3) | (taps<<2),mode==2)
		taps=0
		if data.is_empty(): return
		if mode!=2 and elapsed < PERIOD: display(data)
	if mode==2:
		panels.show_state(tick.callv([8,0,0,0,0,0]).to_int32_array(),delta)
		if vr: vr.show_menu(self,panels.visible)
		if panels.visible:
			mesh_serial=-1
			return
		var view:PackedByteArray=tick.callv([5,0,mesh_serial,int(motion.x),int(motion.y),0])
		if view.is_empty():
			get_tree().quit(1)
			return
		if view.size()>20:
			display(view)
			if vr: vr.show_menu(self,false)
		if capture_tick>=0:
			var packet:PackedByteArray = tick.callv([6,int(elapsed/PERIOD*1000000),0,0,0,0])
			var pose:=packet.to_float32_array()
			var shift:=Vector3.ZERO
			var lift:=0.
			if pose.size()!=6: return
			if pose[4]>0.:
				var y:=minf(pose[1]+256.,512.)
				shift=Vector3(pose[0],y,pose[2]-3584.)/256.-camera_origin
				shift.x=wrapf(shift.x,-128.,128.)
				shift.z=wrapf(shift.z,-128.,128.)
				lift=(pose[5]-pose[1]+y)/256.
			mat.set_shader_parameter("lift",lift)
			mat.set_shader_parameter("scroll",shift)
			mat.set_shader_parameter("eye",camera_origin+shift)
			# The completed scene stamp stays fixed even when banking
			# rebuilds the mesh part way through a combat update.
			var age:=float(view.decode_u32(16)-capture_tick)+elapsed/PERIOD
			update_combat(clampf(1.-age/6.,0.,1.),shift,pose[5]-lift*256.)
			var origin:Vector3=camera_origin+shift
			hud.player=Vector2(origin.x,origin.z+14.)
			hud.player_y=pose[1] if pose[4]>0. else origin.y*256.+pose[5]
			hud.radar.set_shader_parameter("centre",hud.player)
			var shot:PackedByteArray=tick.callv([7,Input.get_mouse_button_mask() & 1,0,0,0,0])
			sight.update_sight($ViewRig/Camera3D,origin*256.,pose[5]-lift*256.,shot.to_float32_array(),hud.contacts)
			if vr: vr.aim(sight)
			hud.selected=sight.selected
			hud.get_child(1).queue_redraw()

func smoke():
	for i in 520:
		if i == 480: pending.append(64)
		if i == 481: pending.append(192)
		if advance(int(i>=200)).is_empty(): return
	var frame := 520
	for index in [2,0,1,2]:
		switch_view(index)
		var data := advance(1)
		if data.is_empty(): return
		display(data)
		print(VIEWS[index]," frame ",data.decode_u32(16)," vertices ",data.decode_u32(12)," pixels ",picture.get_size()," samples ",data.decode_u32(8))
		frame += 1
		if data.decode_u32(16) != frame or data.decode_u32(8)<950 or (index==2) != (data.decode_u32(12)>0):
			get_tree().quit(2)
			return
		if index==2:
			var between:PackedByteArray=tick.callv([3,500000,0,0,0,0])
			if between.decode_u32(16)!=frame or between.decode_u32(8)!=0 or between.decode_u32(12)==0:
				get_tree().quit(3)
				return
		if DisplayServer.get_name() == "headless": continue
		await RenderingServer.frame_post_draw
		if OS.has_environment("VIRUS_CAPTURE_DIR"):
			get_viewport().get_texture().get_image().save_png(OS.get_environment("VIRUS_CAPTURE_DIR").path_join(VIEWS[index]+".png"))
	close_game()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		close_game()

func close_game():
	if closing: return
	closing = true
	if not vr: settings.save()
	else: get_viewport().use_xr=false
	set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Audio.stop()
	$Audio.stream = null
	playback = null
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func draw_shadows():
	for p in sparks.points:
		if p.z == 0:
			shadows.draw_circle(Vector2((p.x+.5)*4,(p.y+.5)*3.75),2.2,Color(.05,.09,.14,.52))
