extends SceneTree
# Run from a fresh portable godot directory. Pass the absolute ADF path after --.
func _initialize(): test.call_deferred()
func test():
	var menu=load("res://launcher.tscn").instantiate()
	root.add_child(menu)
	if not menu.play.disabled: quit(1); return
	menu.import_disk("res://project.godot")
	if not menu.play.disabled or menu.builder: quit(2); return
	menu.import_disk(OS.get_cmdline_user_args()[0])
	if not menu.builder or not menu.play.disabled: quit(3); return
	while menu.builder: await process_frame
	print(menu.status.text)
	if menu.play.disabled: quit(4); return
	menu.free()
	menu=load("res://launcher.tscn").instantiate()
	root.add_child(menu)
	if menu.builder or menu.play.disabled: quit(5); return
	print("Second launch reused the core")
	quit(0)
