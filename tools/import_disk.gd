extends SceneTree

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() == 1:
		import_file(args[0])
	elif args.is_empty() and DisplayServer.get_name() != "headless":
		choose.call_deferred()
	else:
		quit(2)

func choose():
	var picker := FileDialog.new()
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.adf,*.zip ; Amiga disk or ZIP"])
	picker.title = "reVirus  /  Select your Amiga disk to build the game locally"
	picker.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	root.add_child(picker)
	picker.file_selected.connect(import_file)
	picker.canceled.connect(func(): quit(2))
	picker.popup_centered_ratio(0.9)

func import_file(path: String):
	var error: String = preload("res://disk.gd").new().install(path)
	if not error.is_empty():
		printerr(error)
		quit(1)
		return
	quit(0)
