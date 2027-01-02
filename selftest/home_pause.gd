extends "res://tools/verify_autosave.gd"

# The pause-menu console entry must also exist in the residence, where the
# stage is home.gd rather than factory.gd and hud.factory is null.
func run() -> void:
	var folder := "user://home_pause_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	Progress.profile_prefix = folder.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix + "escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix + "talents.cfg"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await restore(24)
	var home = current_scene
	check(home.scene_file_path.ends_with("home.tscn"), "restores the residence")
	check(home.hud.factory == null, "residence has no factory")
	var menu = home.hud.get_node("PauseMenu")
	var cu = home.player.cosmetic_ui
	check(cu != null and cu.ui != null, "residence player has the console panel")
	check(menu.open_menu(), "pause opens in the residence")
	await process_frame
	check(menu.console_button.is_visible_in_tree() and menu.console_button.text == "✦ 控制台（F8）", "console entry is shown in the residence pause menu")
	menu.console_button.pressed.emit()
	for i in 3: await process_frame
	check(cu.ui.visible and not menu.visible, "residence entry opens the console panel")
	cu.toggle()
	await process_frame
	check(not cu.ui.visible and menu.visible, "closing the panel returns to the pause menu")
	menu._resume()
	await process_frame
	check(not paused and not menu.visible, "resume after closing the panel")
	print("[HOMEPAUSE] checks=%d errors=%d" % [checks, errors])
	if errors:
		quit(1)
		return
	quit(0)
