extends SceneTree
# Run in a fresh staging folder, using a disposable user configuration.
func _initialize():
	run.call_deferred()

func run():
	var disk:=OS.get_cmdline_user_args()[0]
	if FileAccess.file_exists("res://virus-payload.bin"):
		print("Requires a clean staging folder")
		quit(2)
		return
	var menu=load("res://launcher.tscn").instantiate()
	root.add_child(menu)
	menu.import_disk("res://project.godot")
	if not menu.play.disabled: quit(3); return
	var bytes:=FileAccess.get_file_as_bytes(disk)
	var temp:="user://test-invalid.adf"
	var out:=FileAccess.open(temp,FileAccess.WRITE)
	bytes[453688]^=1
	out.store_buffer(bytes)
	out.close()
	menu.import_disk(temp)
	if not menu.play.disabled: quit(4); return
	menu.import_disk(disk)
	if menu.play.disabled: quit(5); return
	menu.import_disk(temp)
	DirAccess.remove_absolute(temp)
	if menu.play.disabled or not menu.verified: quit(6); return
	menu.visuals.item_selected.emit(0)
	menu.select_device(true)
	if menu.visuals.selected!=2 or not menu.visuals.disabled: quit(7); return
	menu.select_device(false)
	if menu.visuals.selected!=0 or menu.visuals.disabled: quit(8); return
	menu.resolution.select(4)
	menu.show_settings(false)
	var config:=ConfigFile.new()
	if config.load("user://display.cfg")!=OK or config.get_value("window","size")!=Vector2i(1280,720): quit(9); return
	print("Disk rejection, import, replacement protection, mode selection and settings passed")
	quit()
