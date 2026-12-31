extends Node3D

# A seated observer, independent of the pilot and the original camera.
const SEAT:=Vector3(0,2.6,-4)
var headset:OpenXRInterface
var view:Camera3D
var board:SubViewport
var display:MeshInstance3D
var aiming:MeshInstance3D
var bracket:MeshInstance3D
var notice:Label
var paused:=false
var focused:=true
var centered:=false
var simulated:=false

func setup(game,preview:bool)->bool:
	simulated=preview
	if not preview:
		headset=XRServer.find_interface("OpenXR") as OpenXRInterface
		if not headset or not headset.is_initialized():
			push_warning("VR unavailable. Check the active OpenXR runtime. Continuing on desktop.")
			return false
		headset.session_focussed.connect(gain_focus)
		headset.session_visible.connect(lose_focus)
		headset.session_synchronized.connect(lose_focus)
		headset.session_stopping.connect(lose_focus)
		headset.session_loss_pending.connect(game.close_game)
		headset.instance_exiting.connect(game.close_game)
		focused=headset.get_session_state()==OpenXRInterface.SESSION_STATE_FOCUSED
		XRServer.primary_interface=headset
		get_viewport().use_xr=true
		print("OpenXR runtime ",headset.get_system_info()," render target ",headset.get_render_target_size())
	board=SubViewport.new()
	display=MeshInstance3D.new()
	aiming=MeshInstance3D.new()
	bracket=MeshInstance3D.new()
	notice=Label.new()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var origin:=XROrigin3D.new()
	add_child(origin)
	origin.position=SEAT
	view=Camera3D.new() if preview else XRCamera3D.new()
	origin.add_child(view)
	view.environment=game.get_node("ViewRig/Camera3D").environment
	view.near=.055
	view.far=160.
	view.fov=85.
	view.make_current()
	if not preview and focused: recenter.call_deferred()
	game.mat.set_shader_parameter("surround",true)
	game.sight.visible=false
	game.sight.spatial=true
	game.panels.in_headset=true
	game.hud.set_size_factor(1.15)
	game.shadows.visible=false
	# Render the existing UI once, on a panel in front of the seat.
	board.size=Vector2i(1280,750)
	board.transparent_bg=true
	board.disable_3d=true
	board.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(board)
	for layer in [game.overlay,game.hud,game.panels]:
		layer.reparent(board,false)
	notice.size=Vector2(1280,750)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size",34)
	notice.add_theme_constant_override("outline_size",9)
	notice.text="Paused    ·    F10 to resume"
	notice.visible=false
	board.add_child(notice)
	var panel:=QuadMesh.new()
	panel.size=Vector2(4.1,4.1*750./1280.)
	var surface:=StandardMaterial3D.new()
	surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.albedo_texture=board.get_texture()
	surface.no_depth_test=true
	surface.render_priority=10
	panel.material=surface
	display.mesh=panel
	display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.position=SEAT+Vector3(0,0,-3)
	add_child(display)
	for marker in [aiming,bracket]:
		var quad:=QuadMesh.new()
		var ink:=ShaderMaterial.new()
		ink.shader=preload("res://reticle.gdshader")
		ink.set_shader_parameter("corners",marker==bracket)
		quad.material=ink
		marker.mesh=quad
		marker.visible=false
		marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(marker)
	VirusCore.step(11,1,0,0,0,0)
	return true

func gain_focus():
	focused=true
	if not centered: recenter.call_deferred()

func lose_focus():
	focused=false

func recenter():
	if simulated:
		view.transform=Transform3D.IDENTITY
	elif focused:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT,false)
		centered=true

func toggle_pause():
	paused=not paused
	notice.visible=paused

func show_menu(game,menu:bool):
	game.overlay.visible=not menu and game.capture_tick<0
	game.hud.visible=not menu and game.capture_tick>=0
	game.sparks.visible=game.hud.visible
	game.get_node("Landscape").visible=game.hud.visible
	if not game.hud.visible:
		aiming.visible=false
		bracket.visible=false

func place(marker:MeshInstance3D,point:Vector3,width:float):
	marker.position=point*Vector3(1,-1,-1)/256.
	var distance:=marker.position.distance_to(SEAT)
	marker.visible=distance>.6
	if marker.visible:
		marker.look_at(SEAT)
		marker.scale=Vector3.ONE*width*distance

func aim(sight):
	aiming.visible=false
	bracket.visible=false
	if sight.path.is_empty(): return
	place(aiming,sight.tip_world,.032)
	aiming.mesh.material.set_shader_parameter("aligned",sight.aligned)
	if sight.selected>=0: place(bracket,sight.target_world,.056)
