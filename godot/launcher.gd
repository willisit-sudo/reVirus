extends Control

const LocalBuild=preload("res://local_build.gd")
var builder:LocalBuild
const Disk=preload("res://disk.gd")
const Display=preload("res://display.gd")
const MINT:=Color("83f5cb")
const SOFT:=Color("acc5d7")
var config:=ConfigFile.new()
var desktop:Button
var headset:Button
var play:Button
var visuals:OptionButton
var disk_button:Button
var status:Label
var picker:FileDialog
var home:VBoxContainer
var settings:VBoxContainer
var resolution:OptionButton
var full:CheckButton
var scale3d:OptionButton
var aa:OptionButton
var note:Label
var rate:OptionButton
var instruments:OptionButton
var counter:CheckButton
var vr:=false
var verified:=false
var desktop_mode:=2
var custom_size:=Vector2i(1152,675)

func _ready():
	var args:=OS.get_cmdline_user_args()
	verified=Disk.valid()
	if verified and not LocalBuild.needed() and ("--play" in args or "--smoke" in args or "--vr" in args or "--look-test" in args):
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
		return
	desktop=Button.new()
	headset=Button.new()
	play=Button.new()
	visuals=OptionButton.new()
	disk_button=Button.new()
	status=Label.new()
	picker=FileDialog.new()
	home=VBoxContainer.new()
	settings=VBoxContainer.new()
	resolution=OptionButton.new()
	full=CheckButton.new()
	scale3d=OptionButton.new()
	aa=OptionButton.new()
	rate=OptionButton.new()
	instruments=OptionButton.new()
	counter=CheckButton.new()
	get_window().title="reVirus  /  Flight setup"
	get_window().min_size=Vector2i(800,480)
	if config.load(Display.PATH)==ERR_FILE_NOT_FOUND:
		var legacy:=OS.get_user_data_dir().get_base_dir().path_join("Virus · Godot/display.cfg")
		if config.load(legacy)==OK: config.save(Display.PATH)
	desktop_mode=clampi(config.get_value("launch","visuals",2),0,2)
	var theme_ui:=Theme.new()
	theme_ui.default_font_size=21
	theme=theme_ui
	var title:=label(self,"reVirus",98,MINT)
	title.position=Vector2(76,58)
	var caption:=label(self,"A M I G A    /    1 9 8 8",19,SOFT)
	caption.position=Vector2(86,185)
	for page in [home,settings]:
		add_child(page)
		page.position=Vector2(770,73)
		page.custom_minimum_size.x=436
		page.add_theme_constant_override("separation",14)
	label(home,"Flight setup",36)
	var row:=HBoxContainer.new()
	home.add_child(row)
	for item in [desktop,headset]:
		button(row,item,"Desktop" if item==desktop else "VR headset")
		item.toggle_mode=true
		item.pressed.connect(select_device.bind(item==headset))
	label(home,"Visuals",18,SOFT)
	choices(home,visuals,["Amiga original","HD","Enhanced"],desktop_mode)
	visuals.item_selected.connect(func(index): desktop_mode=index)
	var options:=Button.new()
	button(home,options,"Settings")
	options.pressed.connect(show_settings.bind(true))
	button(home,play,"Play",true)
	play.pressed.connect(launch)
	home.add_child(HSeparator.new())
	button(home,disk_button,"Choose Amiga disk…")
	disk_button.pressed.connect(func(): picker.popup_centered_ratio(.8))
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size=Vector2(420,76)
	status.add_theme_font_size_override("font_size",18)
	home.add_child(status)
	picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.filters=PackedStringArray(["*.adf,*.zip ; Amiga disk or ZIP"])
	picker.title="reVirus  /  Choose the original Amiga disk"
	picker.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	add_child(picker)
	picker.file_selected.connect(import_disk)
	get_window().files_dropped.connect(func(files):
		if files.size()==1 and home.visible: import_disk(files[0]))
	settings.position.y=38
	settings.add_theme_constant_override("separation",10)
	label(settings,"Display settings",36)
	custom_size=config.get_value("window","size",custom_size)
	var sizes:=["Current  ·  %d × %d"%[custom_size.x,custom_size.y]]
	for s in Display.SIZES: sizes.append("%d × %d"%[s.x,s.y])
	choices(settings,resolution,sizes,Display.SIZES.find(custom_size)+1)
	check(full,"Desktop fullscreen","fullscreen")
	full.toggled.connect(func(on): resolution.disabled=on)
	resolution.disabled=full.button_pressed
	choices(settings,scale3d,Display.scale_labels(),0)
	choices(settings,aa,Display.AA_LABELS,2)
	scale3d.item_selected.connect(update_note)
	aa.item_selected.connect(update_note)
	choices(settings,rate,["Match display","60 FPS","90 FPS","120 FPS","144 FPS","Uncapped"],config.get_value("window","rate",0))
	choices(settings,instruments,["HUD  ·  100%","HUD  ·  80%","HUD  ·  115%","HUD  ·  130%"],config.get_value("window","hud",0))
	check(counter,"Show FPS in Enhanced","fps")
	note=label(settings,"",17,SOFT)
	var done:=Button.new()
	button(settings,done,"Save and return",true)
	done.pressed.connect(show_settings.bind(false))
	settings.hide()
	select_device("--vr" in args or config.get_value("launch","vr",false))
	update_disk("")
	desktop.grab_focus()
	if verified and LocalBuild.needed():
		prepare_local.call_deferred()

func _exit_tree():
	if builder: builder.finish_threads()

func prepare_local():
	if builder or not LocalBuild.needed(): return
	builder=LocalBuild.new()
	play.disabled=true
	disk_button.disabled=true
	status.modulate=SOFT
	var ok:=await builder.build(get_tree(),status)
	builder=null
	disk_button.disabled=false
	if ok:
		update_disk("")
		if home.visible: play.grab_focus()
	else:
		play.disabled=true
		status.modulate=Color("ffad82")
		status.text="Setup failed. Check godot/setup.log and extract the full kit to a writable folder."
		disk_button.text="Choose disk and retry…"

func label(parent:Node,value:String,points:int,ink:=Color.WHITE)->Label:
	var item:=Label.new()
	item.text=value
	item.add_theme_font_size_override("font_size",points)
	item.add_theme_color_override("font_color",ink)
	parent.add_child(item)
	return item

func button(parent:Node,item:Button,value:String,accent:=false):
	parent.add_child(item)
	item.text=value
	item.size_flags_horizontal=SIZE_EXPAND_FILL
	item.custom_minimum_size.y=58
	for state in ["normal","hover","pressed","hover_pressed"]:
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.content_margin_left=18
		style.content_margin_right=18
		style.bg_color=MINT if accent or state.contains("pressed") else Color("28445b" if state=="hover" else "18344b")
		item.add_theme_stylebox_override(state,style)
		item.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",Color("072337") if style.bg_color==MINT else Color.WHITE)

func choices(parent:Node,item:OptionButton,values:Array,index:int):
	button(parent,item,"")
	for value in values: item.add_item(value)
	item.select(clampi(index,0,values.size()-1))

func check(item:CheckButton,value:String,key:String):
	settings.add_child(item)
	item.text=value
	item.button_pressed=config.get_value("window",key,false)

func render_method()->String:
	if scale3d.selected>=Display.FSR_START: return "forward_plus"
	if vr or aa.selected==4: return "mobile"
	return "gl_compatibility"

func update_note(_index:=0):
	var device:="VR" if vr else "Desktop"
	if scale3d.selected>=Display.FSR_START:
		note.text=device+"  ·  FSR upscaling requires Vulkan."
	elif Display.SCALES[scale3d.selected]>1.:
		note.text=device+"  ·  Higher clarity, heavier GPU load."
	else:
		note.text=device+"  ·  100% uses native 3D resolution."

func select_device(use_vr:bool):
	vr=use_vr
	desktop.set_pressed_no_signal(not vr)
	headset.set_pressed_no_signal(vr)
	visuals.disabled=vr
	visuals.select(2 if vr else desktop_mode)
	play.text="Play in VR" if vr else "Play on desktop"
	rate.disabled=vr
	var profile:="vr" if vr else "window"
	scale3d.select(clampi(config.get_value(profile,"quality",0),0,Display.SCALES.size()-1))
	aa.select(clampi(config.get_value(profile,"aa",2),0,Display.AA_LABELS.size()-1))
	update_note()

func save()->bool:
	var target:Vector2i=custom_size if resolution.selected==0 else Display.SIZES[resolution.selected-1]
	config.set_value("launch","visuals",desktop_mode)
	config.set_value("launch","vr",vr)
	config.set_value("window","size",target)
	config.set_value("window","fullscreen",full.button_pressed)
	var profile:="vr" if vr else "window"
	config.set_value(profile,"quality",scale3d.selected)
	config.set_value(profile,"aa",aa.selected)
	config.set_value("window","rate",rate.selected)
	config.set_value("window","hud",instruments.selected)
	config.set_value("window","fps",counter.button_pressed)
	return config.save(Display.PATH)==OK

func show_settings(open:bool):
	settings.visible=open
	home.visible=not open
	if open: full.grab_focus()
	else:
		desktop.grab_focus()
		if not save(): status.text="Could not save display settings."

func update_disk(error:String):
	play.disabled=not verified or LocalBuild.needed()
	disk_button.text="Change disk…" if verified else "Choose Amiga disk…"
	status.modulate=MINT if verified else SOFT
	status.text="reVirus verified  ·  Ready to play" if verified else "Drop an ADF or ZIP here. QTX, Defjam/CCS and Shockwave/Axxess are supported."
	if error:
		status.modulate=Color("ffad82")
		status.text=error+(" Keeping previous disk." if verified else "")

func import_disk(path:String):
	if builder: return
	var error:=Disk.new().install(path)
	verified=Disk.valid()
	update_disk(error)
	if verified and not error:
		if LocalBuild.needed(): prepare_local()
		else: play.grab_focus()

func launch():
	if builder or LocalBuild.needed(): return
	verified=Disk.valid()
	if not verified:
		update_disk("Choose your ADF or ZIP to continue.")
		return
	if not save():
		update_disk("Could not save display settings.")
		return
	var target:Vector2i=config.get_value("window","size")
	var args:=PackedStringArray(["--path",ProjectSettings.globalize_path("res://").trim_suffix("/"),"--resolution","%dx%d"%[target.x,target.y],"--log-file",ProjectSettings.globalize_path("res://vr-engine.log" if vr else "res://engine.log")])
	if DisplayServer.get_name()=="Wayland": args.append_array(["--display-driver","wayland"])
	var method:=render_method()
	args.append_array(["--rendering-method",method])
	if method!="gl_compatibility": args.append_array(["--rendering-driver","vulkan"])
	if vr: args.append_array(["--xr-mode","on","--","--vr"])
	else: args.append_array(["--","--play",["--original","--hd","--enhanced"][desktop_mode]])
	if OS.create_process(OS.get_executable_path(),args)<0:
		status.text="Launch failed. Check the game folder."
		return
	get_tree().quit()

func _unhandled_key_input(event):
	if settings and event.is_action_pressed("ui_cancel"):
		if settings.visible: show_settings(false)
		else: get_tree().quit()

func _draw():
	draw_rect(Rect2(0,0,1280,750),Color("071521"))
	draw_rect(Rect2(0,0,704,750),Color("0d2539"))
	var rng:=RandomNumberGenerator.new()
	rng.seed=1988
	for i in 120:
		draw_circle(Vector2(rng.randf_range(10,692),rng.randf_range(0,410)),rng.randf_range(.4,1.5),Color("72a9bc"))
	for i in 16:
		var y:=float(i*10-75)
		var w:=sqrt(6400-y*y)
		draw_rect(Rect2(496-w,337+y,2*w,9-i*.32),Color("ffe5a5").lerp(Color("ef7443"),i/15.))
	var last:=PackedVector2Array()
	for j in 7:
		var row:=PackedVector2Array()
		for i in 12:
			var point:=Vector2(i*64,750 if j==6 else 405+j*58-rng.randf_range(0,80 if j==0 else 47))
			row.append(point)
			if j==0 or i==0: continue
			var color:=Color("388291").lerp(Color("0b2133"),j/6.)
			draw_colored_polygon([last[i-1],last[i],point],color.lightened(rng.randf_range(0,.08)))
			draw_colored_polygon([last[i-1],point,row[i-1]],color.darkened(.18))
			draw_line(last[i-1],point,Color("77ddce42"),1.2,true)
		last=row
