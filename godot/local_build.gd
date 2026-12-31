extends RefCounted

# The portable kit always starts with the game directory as its working directory.
const KIT := "../kit/"
static var WIN := OS.get_name()=="Windows"
static var EXE := ".exe" if WIN else ""
static var CORE := "virus_core.dll" if WIN else "virus_core.so"
static var ZIG := KIT+"zig/zig"+EXE
const DIR := "build/"
const VENDOR := KIT+"vendor/amiga-recomp/"
var error := ""
var log_file: FileAccess
var running: Array[Thread] = []

static func needed() -> bool:
	return FileAccess.file_exists(KIT+"game.toml") and (not FileAccess.file_exists(CORE) or not FileAccess.file_exists(".godot/extension_list.cfg"))

func execute(binary:String, args:PackedStringArray) -> String:
	var output := []
	var result := OS.execute(ProjectSettings.globalize_path("res://"+binary).simplify_path(),args,output,true,false)
	if result != 0:
		return "%s %s exited %d\n%s" % [binary," ".join(args),result,"\n".join(output)]
	return ""

func batch(tree:SceneTree, jobs:Array) -> bool:
	for job in jobs:
		var thread := Thread.new()
		if thread.start(execute.bind(job[0],job[1])) != OK:
			error = "Unable to start a build worker."
			break
		running.append(thread)
	for thread in running:
		while thread.is_alive():
			await tree.process_frame
		var message:String = thread.wait_to_finish()
		if message: error += message+"\n"
	running.clear()
	if error:
		log_file.store_line(error)
		log_file.flush()
	return error.is_empty()

func finish_threads():
	for thread in running:
		if thread.is_started(): thread.wait_to_finish()
	running.clear()

func build(tree:SceneTree, status:Label) -> bool:
	if not preload("res://disk.gd").valid(): return false
	log_file = FileAccess.open("res://setup.log",FileAccess.WRITE)
	if not log_file: return false
	if DirAccess.make_dir_recursive_absolute("res://"+DIR)!=OK: return false
	status.text = "Translating your Amiga disk…"
	log_file.store_line(status.text)
	if not await batch(tree,[[KIT+"arecomp"+EXE,["recompile",KIT+"game.toml","-o",DIR+"port"]]]): return false
	var port := DIR+"port/"
	var generated := port+"generated/"
	var header := FileAccess.get_file_as_string(port+"port.hpp")
	var table := FileAccess.get_file_as_string(generated+"block_table.cpp")
	if table.count("&block_") != 13455 or not header.contains("namespace port {"):
		log_file.store_line("Unexpected translation output.")
		return false
	var fixed := FileAccess.open(port+"port.hpp",FileAccess.WRITE)
	if not fixed: return false
	fixed.store_string(header.replace("namespace port {","namespace arecomp { class Chipset; }\nnamespace port {"))
	fixed.close()
	var files := PackedStringArray()
	for sub in ["memory","cpu","chipset","platform","debug"]:
		var folder:String = VENDOR+"runtime/"+sub+"/"
		for name in DirAccess.get_files_at(folder):
			if name.ends_with(".cpp") and name!="interpreter.cpp": files.append(folder+name)
	files.append(generated+"block_table.cpp")
	for i in 53: files.append(generated+"blocks_%03d.cpp"%i)
	files.append_array([port+"port.cpp",KIT+"hooks.cpp",KIT+"godot/native/bridge.cpp"])
	var flags := PackedStringArray(["c++","-std=c++20","-O2","-g0","-DNDEBUG","-DARECOMP_ENABLE_INTERPRETER=0","-DARECOMP_WITH_SDL=0"])
	if WIN: flags.append_array(["-target","x86_64-windows-gnu"])
	else: flags.append("-fPIC")
	for folder in [VENDOR+"include",KIT+"vendor/godot",KIT,port,port+"patch",generated]:
		flags.append("-I"+folder)
	var objects := PackedStringArray()
	var jobs := []
	for i in files.size():
		var obj := DIR+"unit%d.o"%i
		objects.append(obj)
		jobs.append([ZIG,flags+PackedStringArray(["-c",files[i],"-o",obj])])
		if jobs.size()==3 or i==files.size()-1:
			status.text = "Building locally  ·  %d%%\nFirst setup takes a few minutes." % int(95.0*float(i+1-jobs.size())/files.size())
			log_file.store_line("Compiling through "+files[i])
			log_file.flush()
			if not await batch(tree,jobs): return false
			jobs.clear()
	status.text = "Linking the game  ·  95%\nPreparing libraries can take a few minutes."
	log_file.store_line("Linking with the bundled libraries")
	log_file.flush()
	var link := PackedStringArray(["c++","-shared","-O2","-g0","-o",DIR+CORE])
	if WIN: link.append_array(["-target","x86_64-windows-gnu"])
	else: link.append("-Wl,-z,nodelete")
	if not await batch(tree,[[ZIG,link+objects]]): return false
	if DirAccess.rename_absolute("res://"+DIR+CORE,"res://"+CORE)!=OK: return false
	if DirAccess.make_dir_recursive_absolute("res://.godot")!=OK: return false
	var config := FileAccess.open("res://.godot/extension_list.cfg",FileAccess.WRITE)
	if not config: return false
	config.store_line("res://virus.gdextension")
	config.close()
	log_file.store_line("Build complete.")
	log_file.close()
	return true
