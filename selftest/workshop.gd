extends "res://tools/verify_autosave.gd"

func run() -> void:
	var folder := "user://workshop_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	Progress.profile_prefix = folder.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix + "escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix + "talents.cfg"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	print("[MSTEST] title ",current_scene.scene_file_path)
	await restore(Slots.COUNT)
	await launch(false)
	var snapshot := State.capture(current_scene)
	for count in [1,2,3,4,8,5,9]:
		var probe := snapshot.duplicate(true)
		probe.items.pockets.resize(count)
		probe.items.pockets.fill(0)
		check(Slots._can_restore(probe) == (count in [1,2,3,4,8]), "pocket validation %d" % count)
	snapshot.items.pockets.resize(2)
	check(Slots.checkpoint(1,snapshot,{}), "write two-pocket fixture")
	await restore(1)
	check(current_scene.player.inventory.pockets.size()==8,"read expands two pockets to eight")
	if errors:
		quit(1)
		return
	print("[MSTEST] checkpoint checks=",checks," fail=", errors)
	print("[MSTEST] loaded run ",Session.current.number," owner=",Progress.active_slot)
	OS.set_environment("MOONLIGHT_SELFTEST","1")
