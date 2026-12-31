extends CanvasLayer

const SIZES := [Vector2i(800, 600),Vector2i(960,540),Vector2i(1152,675),
	Vector2i(1280,720),Vector2i(1280,800),Vector2i(1600,900),Vector2i(1920,1080),
	Vector2i(2560,1440),Vector2i(3840,2160)]
var dimensions := Label.new()
var sizes := OptionButton.new()
var fullscreen := CheckButton.new()
var resume := Button.new()
var saved := ConfigFile.new()
var next_size := Vector2i.ZERO
var hint := Label.new()
var rate := OptionButton.new()
var instruments := OptionButton.new()
var fps := CheckButton.new()
const LIMITS := [0,60,90,120,144,0]
const HUD_SIZES := [1.,.8,1.15,1.3]
var quality := OptionButton.new()
# Preserve the first four indices used by earlier display profiles.
const SCALES := [1.0,0.85,0.75,0.5,1.25,1.5,.85,.75,.67]
const FSR_START:=6
const AA_LABELS:=["Anti-aliasing  ·  Off","MSAA  ·  2×","MSAA  ·  4×","MSAA  ·  8×","MSAA 4× + SMAA  ·  Vulkan"]
var aa:=OptionButton.new()

static func scale_labels()->Array:
	var result:=[]
	for i in SCALES.size():
		var name:="3D resolution"
		if SCALES[i]>1.: name="Supersampling"
		if i>=FSR_START: name="FSR 1  ·  Vulkan"
		result.append(name+"  ·  %d%%"%roundi(SCALES[i]*100))
	return result

const PATH := "user://display.cfg"

func _ready():
	visible = false
	layer = 5
	get_window().min_size = Vector2i(640,375)
	var shade := ColorRect.new()
	shade.color = Color("071422af")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	shade.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("122633")
	style.set_corner_radius_all(12)
	style.set_content_margin_all(22)
	style.border_width_top = 3
	style.border_color = Color("73f0bd")
	panel.add_theme_stylebox_override("panel",style)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 410
	box.add_theme_constant_override("separation",10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Display"
	title.add_theme_font_size_override("font_size",30)
	box.add_child(title)
	box.add_child(dimensions)
	box.add_child(sizes)
	sizes.add_item("Custom  ·  Drag window edges")
	for size in SIZES:
		sizes.add_item("%d × %d" % [size.x,size.y])
	sizes.item_selected.connect(select_size)
	fullscreen.text = "Fullscreen at desktop resolution   F11"
	fullscreen.toggled.connect(set_full)
	box.add_child(fullscreen)
	var method:=RenderingServer.get_current_rendering_method()
	for label in scale_labels():
		if quality.item_count==FSR_START and method!="forward_plus": break
		quality.add_item(label)
	for label in AA_LABELS:
		if aa.item_count==4 and method=="gl_compatibility": break
		aa.add_item(label)
	box.add_child(aa)
	aa.item_selected.connect(set_aa)
	box.add_child(quality)
	quality.item_selected.connect(set_scale_3d)
	for label in ["Match display","60 FPS","90 FPS","120 FPS","144 FPS","Uncapped"]:
		rate.add_item("Frame rate   ·   "+label)
	box.add_child(rate)
	rate.item_selected.connect(set_rate)
	for factor in HUD_SIZES:
		instruments.add_item("Enhanced HUD   ·   %d%%"%roundi(factor*100))
	box.add_child(instruments)
	instruments.item_selected.connect(set_hud)
	fps.text="Show FPS in Enhanced"
	fps.toggled.connect(func(value): get_parent().hud.show_fps=value)
	box.add_child(fps)
	hint.text = "The game keeps its original proportions."
	hint.modulate = Color("a6c2d3")
	box.add_child(hint)
	resume.text = "Resume flight   ·   F10"
	resume.custom_minimum_size.y = 46
	resume.pressed.connect(toggle)
	box.add_child(resume)
	for control in [sizes,rate,instruments,fps,quality,aa,fullscreen,resume,dimensions]:
		control.add_theme_font_size_override("font_size",20)
	get_window().size_changed.connect(refresh)
	aa.select(2)
	if not get_parent().testing and saved.load(PATH)==OK:
		var profile:="vr" if "--vr" in OS.get_cmdline_user_args() or "--look-test" in OS.get_cmdline_user_args() else "window"
		var index:int=saved.get_value(profile,"quality",0)
		set_scale_3d(index if index>=0 and index<quality.item_count else 0)
		var smoothing:int=saved.get_value(profile,"aa",2)
		set_aa(smoothing if smoothing>=0 and smoothing<aa.item_count else 2)
		set_rate(clampi(saved.get_value("window","rate",0),0,LIMITS.size()-1))
		set_hud(clampi(saved.get_value("window","hud",0),0,HUD_SIZES.size()-1))
		fps.button_pressed=saved.get_value("window","fps",false)
		var size = saved.get_value("window","size",get_window().size)
		if DisplayServer.get_name()!="Wayland" and size is Vector2i and size.x>=640 and size.y>=375:
			get_window().size = size.min(DisplayServer.screen_get_size(get_window().current_screen))
		if saved.get_value("window","fullscreen",false): set_full(true)

func set_rate(index:int):
	rate.select(index)
	Engine.max_fps=LIMITS[index]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if index==0 else DisplayServer.VSYNC_DISABLED)

func set_hud(index:int):
	instruments.select(index)
	get_parent().hud.set_size_factor(HUD_SIZES[index])

func set_aa(index:int):
	aa.select(index)
	get_viewport().msaa_3d=Viewport.MSAA_4X if index==4 else index
	get_viewport().screen_space_aa=Viewport.SCREEN_SPACE_AA_SMAA if index==4 else Viewport.SCREEN_SPACE_AA_DISABLED

func set_scale_3d(index:int):
	quality.select(index)
	var view:=get_viewport()
	view.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale=SCALES[index]
	if index>=FSR_START:
		view.fsr_sharpness=.6
		view.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR

func refresh():
	var win := get_window()
	var full := win.mode == Window.MODE_FULLSCREEN
	fullscreen.set_pressed_no_signal(full)
	dimensions.text = "%d × %d   ·   %s" % [win.size.x,win.size.y,"Fullscreen" if full else "Windowed"]
	sizes.disabled = full
	sizes.select(SIZES.find(next_size if next_size!=Vector2i.ZERO else win.size)+1)
	hint.text = "Window size applies on next launch." if next_size!=Vector2i.ZERO else "Choose Vulkan options in the launcher."

func select_size(index:int):
	next_size = Vector2i.ZERO
	if index>0:
		var target: Vector2i = SIZES[index-1]
		if DisplayServer.get_name()=="Wayland":
			if get_window().size!=target: next_size = target
		else:
			get_window().mode = Window.MODE_WINDOWED
			get_window().size = target
	refresh()

func set_full(value:bool):
	get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED
	refresh()

func save():
	if get_parent().testing: return
	var win := get_window()
	var profile:="vr" if "--vr" in OS.get_cmdline_user_args() or "--look-test" in OS.get_cmdline_user_args() else "window"
	saved.set_value(profile,"quality",quality.selected)
	saved.set_value(profile,"aa",aa.selected)
	saved.set_value("window","rate",rate.selected)
	saved.set_value("window","hud",instruments.selected)
	saved.set_value("window","fps",fps.button_pressed)
	if win.mode == Window.MODE_WINDOWED or next_size!=Vector2i.ZERO:
		var size := win.size if next_size==Vector2i.ZERO else next_size
		saved.set_value("window","size",size)
		if DisplayServer.get_name()=="Wayland":
			var file := FileAccess.open("res://window-size.txt",FileAccess.WRITE)
			if file: file.store_line("%dx%d" % [size.x,size.y])
	saved.set_value("window","fullscreen",win.mode==Window.MODE_FULLSCREEN)
	saved.save(PATH)

func toggle():
	visible = not visible
	if visible: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else: get_parent().capture_mouse()
	get_parent().motion = Vector2.ZERO
	if visible:
		refresh()
		resume.grab_focus()
	else:
		save()
