extends SceneTree

# Run in a disposable folder with the supported disks as user arguments.
func _initialize():
	var importer=preload("res://disk.gd").new()
	var paths:=OS.get_cmdline_user_args()
	if paths.is_empty() or FileAccess.file_exists(importer.CACHE):
		quit(2)
		return
	for path in paths:
		var error:String=importer.install(path)
		print(path.get_file(),"  ",error if error else "verified")
		if error or not importer.valid(): quit(1); return
		if importer.install("res://project.godot")=="" or not importer.valid(): quit(3); return
	quit()
