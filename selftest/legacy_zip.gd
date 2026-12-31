extends SceneTree

const Transfer := preload("res://factory/save_transfer.gd")
const Slots := preload("res://factory/save_slots.gd")
const Progress := Slots.Progress
const Build := Slots.Profiles.Build
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("FAIL " + label)

func verify_real(files: Dictionary) -> void:
	var e: Dictionary = files.progress.escape
	var a: Dictionary = e.archive
	print("REAL credit=", e.credit, " seconds=", e.get("play_seconds", 0.0), " archive=", a, " tapes=", e.tapes, " build=", files.build)
	check(e.credit == 13000 and e.get("play_seconds", 0.0) == 0.0, "level and time")
	check(a.shards == [0,2,2] and a.coins == 0 and a.common_vouchers == 1 and a.vouchers == 1 and a.santa_hat == 2, "currency and hat")
	check(a.stock == {"access_档案室/0":1,"access_监控室/0":1,"binding_key/0":1,"capsule/0":1,"knife/0":1,
		"oil/0":1,"oil_pack/0":6,"saw/0":1,"scissors/0":1,"wire/0":1}, "stock")
	check(e.tapes == {&"home":1,&"swift":5,&"eye":1,&"breath":1,&"blade":5,&"power":5,&"plumber":1,&"bolt_mastery":5,
		&"affinity":4,&"current":4,&"focus":4,&"stride":4,&"patience":4,&"wave":4,&"balance":1,&"projection":1,
		&"toes":3,&"endurance":3,&"lucid":3,&"pyramid":3,&"contortion":3,&"luck":3,&"speaker":3,&"ecstasy":3,&"firearms":3,&"miracle":1}, "26 skills")
	check(not a.five and not a.draws and e.settlements.is_empty() and e.awards.is_empty(), "history reset")
	check(files.build.build.points == Vector3i.ZERO and not files.build.build.skills and not files.build.build.spells, "build reset")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := "user://transfer_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	check(DirAccess.make_dir_absolute(dir) == OK, "temporary folder")
	Progress.profile_prefix = dir.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix + "escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix + "talents.cfg"
	var p := Transfer.new()
	p.setup(ThemeDB.fallback_font, Progress.profile_prefix, 0)
	root.add_child(p)
	await process_frame
	if args[2] == "official":
		check(p._import_zip(args[1], 1), "official 0.05 import")
		p._place_new()
		check(Progress.new(2).level == 14 and Progress.new(2).readable, "official slot")
		print("OFFICIAL accepted sha256=", FileAccess.get_sha256(args[1]))
	else:
		exercise(p, args[0], args[1])
	var index := {}
	check(Slots.import_profiles(index).is_empty() and index.has(2), "index converted profile")
	if index.has(2):
		var record := Slots.read(index[2])
		check(record.has("data") and record.data.start and Slots.Profiles.valid(record.data), "read start")
		if record.has("data"):
			verify_real(record.data.profile)
			print("READ g3_slot2 -> g3_run_",index[2]," room=",record.data.room)
			check(Slots.load_run(self, record.data, index[2], record), "load converted home")
			await process_frame
			await process_frame
			check(Progress.active_slot == 2 and Progress.new().level == 14 and Slots.Session.current.number == index[2], "continue in session")
	p.queue_free()
	await process_frame
	print("LEGACY ZIP ",args[2]," checks=",checks," FAIL=",errors)
	quit(int(errors != 0))

func exercise(p, src: String, output: String) -> void:
	var original := Progress.new()
	check(original._commit(original.archive.duplicate(true),{},1200), "seed")
	var initial := FileAccess.get_sha256(Progress.storage_path)
	for file in DirAccess.get_files_at(src):
		if not file.ends_with(".zip"): continue
		var path := src.path_join(file)
		var valid := file.begins_with("valid_") or file.begins_with("real_") or file.begins_with("optional_")
		var ok: bool = p._import_zip(path, 1)
		print(file," sha256=",FileAccess.get_sha256(path)," accepted=",ok," ",p.package_label.text if ok else p.status.text)
		check(ok == valid and ok != p.incoming.is_empty(),file)
		if ok:
			check(p.package_label.text.contains("0.04 → 0.05") and p.conversion.size() == 6,"report")
			if file.contains("nested"):
				var cfg := ConfigFile.new()
				check(cfg.parse(p.incoming[p.NAMES[0]].get_string_from_utf8()) == OK and Progress.Session.played(cfg) == 63.5 and p.conversion.level == 5, "level 5 time")
			p._cancel_import()
		check(FileAccess.get_sha256(Progress.storage_path) == initial and p.next_free_slot() == 2,"no early write")
	var real := src.path_join("real_004_moonlight_save_test.zip")
	if not p._import_zip(real,2):
		check(false, "real import")
		return
	print("REPORT ",p.conversion)
	check(p.conversion == {"before":19,"level":14,"balance":0,"coins":0,"items":15,"skills":26},"ground truth")
	p._place_new()
	check(p.imported_slot == 2 and Progress.active_slot == 0 and Progress.new(2).level == 14,"new independent slot")
	print(p.result_label.text)
	p._stay_result()
	p.slot_picker.select(p.slot_picker.get_item_index(2))
	check(p._export_zip(output,3),"0.05 export")
	for pair in [["valid_004_preset_by_NAMES_slot1.zip",3],["optional_004_preset_by_PRESET_names_slot1.zip",4]]:
		check(p._import_zip(src.path_join(pair[0]),4),"preset")
		p._place_new()
		check(p.imported_slot == pair[1] and Progress.new(pair[1]).level == 17,"preset independent")
		p._stay_result()
	check(p._import_zip(output,5) and not p.conversion and p.new_button.disabled and p.package_label.text.contains(p.FULL_MESSAGE),"0.05 full")
	p._cancel_import()
	for id in [3,0]:
		check(p._import_zip(real,6),"reopen")
		p._choose_overwrite()
		check(p.targets.get_item_index(1) == -1,"protected preset")
		p.targets.select(p.targets.get_item_index(id))
		p._on_target_selected(p.targets.selected)
		check(p.confirm_label.text.contains("保留上一版" if id == 0 else "无法恢复"),"overwrite warning")
		p._confirm_overwrite()
		check(p.imported_slot == id and Progress.new(id).level == 14 and p._has_previous() == (id == 0),"overwrite")
		p._stay_result()
	p._request_restore()
	p._confirm_restore()
	check(FileAccess.get_sha256(Progress.storage_path) == initial, "backup restored")
