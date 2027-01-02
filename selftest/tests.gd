
# ============================================================================
# Native selftest for the F8 console (test-only copy).
# Driven by MOONLIGHT_SELFTEST=1 once the running factory stage exists.
# ============================================================================

var _selftest_started := false
var _st_pass := 0
var _st_fail := 0

func _process(_dt: float) -> void:
	if not OS.has_environment("MOONLIGHT_SELFTEST") or _selftest_started:
		return
	if trainer == null or actor == null or rows.is_empty():
		return
	var st = actor.get_parent()
	if st != null and st.get("containers") != null:
		_selftest_started = true
		_run_selftest.call_deferred()

func _st(msg: String) -> void:
	print("[MSTEST] ", msg)

func _check(cond: bool, name: String) -> void:
	if cond:
		_st_pass += 1
		_st("PASS " + name)
	else:
		_st_fail += 1
		_st("FAIL " + name)

func _sig(b) -> String:
	if b == null or not is_instance_valid(b):
		return "<null>"
	var w = b.get("_worn")
	if not (w is Dictionary):
		return "<no worn>"
	var keys := []
	for k in (w as Dictionary).keys():
		keys.append(str(k))
	keys.sort()
	var s := ""
	for k in keys:
		var it = (w as Dictionary).get(StringName(k))
		if it == null:
			continue
		s += "%s=%d:a%s:n%s:d%s:l%s;" % [k, int(it.kind), str(it.advanced), str(it.navy), str(it.dildo_gag), str(it.level)]
	var up = b.get("upper_rope")
	var us := "none"
	if up != null:
		us = "%s/%s/g%s" % [str(up.get("front")), str(up.get("back")), str(up.get("grade"))]
	return "upper=" + us + "|" + s

func _pick(key: String, idx: int) -> void:
	if not rows.has(key):
		_st("missing catalog row: " + key)
		return
	var r: Dictionary = rows[key]
	var picker: OptionButton = r["picker"]
	if picker.item_count > 0:
		picker.select(clampi(idx, 0, picker.item_count - 1))

func _pick_wear(key: String, idx: int) -> void:
	_pick(key, idx)
	_on_wear(key)

func _test_garter_clear() -> void:
	var b = actor.body
	var bag = actor.inventory
	_pick_wear("thigh_root", rows["thigh_root"]["picker"].item_count - 1)
	var garter = b.binding_at(&"thigh_root")
	var stored = bag.garter
	var loot = load("res://factory_loot.gd")
	var left = loot.restraint_key()
	var right = loot.master_key()
	bag.thighs[0] = left
	bag.thighs[1] = right
	_pick_wear("eyes", 0)
	_check(b.wears_garter() and stored != null and b.is_worn(&"eyes"), "garter and another restraint fitted together")
	_pick_wear("mid_thigh", 0)
	var belt = b.binding_at(&"mid_thigh")
	_select_category("body")
	_on_clear_all()
	_check(not b.is_worn(&"eyes") and belt != null and b.binding_at(&"mid_thigh") == belt, "body clear leaves leg equipment intact")
	_pick_wear("eyes", 0)
	_select_category("legs")
	_on_clear_all()
	_check(not b.is_worn(&"mid_thigh") and b.is_worn(&"eyes") and b.binding_at(&"thigh_root") == garter, "legs clear keeps garter and body equipment")
	_pick_wear("mid_thigh", 0)
	_select_category("all")
	_on_clear_all()
	_check(b._worn.size() == 1 and b.binding_at(&"thigh_root") == garter and bag.garter == stored and bag.thighs == [left, right], "workshop clear keeps original garter and both stored items")
	_pick_wear("upper", 4)
	var rope_state := _sig(b)
	_select_category("arms")
	_on_clear_all()
	_check(b.upper_rope != null and _sig(b) == rope_state, "arms clear preserves the torso rope assembly")
	_select_category("all")
	var removed: int = trainer.strip_real()
	_check(removed > 0 and b.upper_rope == null and b._worn.size() == 1 and b.binding_at(&"thigh_root") == garter and bag.thighs == [left, right], "strip_real clears the assembly but keeps loaded garter")
	for command in ["auto", "strip"]:
		_pick_wear("eyes", 0)
		_press(command)
		if command == "auto": _press(command)
		_check(b._worn.size() == 1 and b.wears_garter() and bag.garter == stored and bag.thighs == [left, right], command + " keeps both garter slots")
	bag.thighs.fill(null)
	_on_remove("thigh_root")
	_check(not b.wears_garter() and bag.garter == null, "explicit garter removal still works")

func _test_k9_shield() -> void:
	# Exercise distribution on detached bodies, without activating a real K9 run.
	const TermsScript = preload("res://factory/terms.gd")
	const Distribution = preload("res://mods/k9/distribution.gd")
	var rules = load("res://factory/alert_rules.gd").new()
	rules.value = 70
	var previous := TermsScript.active
	TermsScript.active = {"k9_mode": 3}
	rules.order = TermsScript.active
	var test_body = actor.body.get_script().new()
	var shield = actor.body.get_script().new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 719
	var initial := rng.state
	shield.wear_garter()
	test_body.cosmetic_block_source = shield
	var paw := Binding.new(Binding.Kind.K9_HIND)
	_check(not test_body.commit_binding(&"thigh_root", paw) and test_body._worn.is_empty(), "shield rejects a direct K9 hind paw commit")
	Distribution.opening(rules, test_body, rng)
	_check(test_body._worn.is_empty() and rng.state == initial, "blocked opening gives no partial K9 kit")
	var cuff := Binding.new(Binding.Kind.HANDCUFFS)
	test_body.commit_binding(&"wrist", cuff)
	var result := Distribution.fit(test_body, rules, rng)
	_check(result == &"" and test_body._worn.size() == 1 and test_body.binding_at(&"wrist") == cuff and rng.state == initial, "blocked hind paw protects the whole patrol fitting including earlier wrist cleanup")
	var suit := Binding.new(Binding.Kind.LATEX_SUIT)
	test_body.commit_binding(Binding.SUIT_FRONT, suit)
	var queue := Distribution.custody_slots(test_body, rules, rng, true)
	_check(queue.is_empty() and test_body.binding_at(Binding.SUIT_FRONT) == suit and test_body.binding_at(&"wrist") == cuff and rng.state == initial, "blocked iron custody keeps suit and original gear before queue creation")
	test_body.remove_binding(Binding.SUIT_FRONT)
	shield.remove_binding(&"thigh_root")
	shield.equip_egg(&"vagina_inner", 2)
	shield.equip_egg(&"anus_inner", 2)
	shield.remove_binding(Binding.EGG_SLOTS[0])
	_check(Distribution.fit(test_body, rules, rng) == &"" and test_body.binding_at(&"wrist") == cuff and rng.state == initial, "shield on second accessory blocks the first paw and tail too")
	shield.remove_binding(Binding.EGG_SLOTS[1])
	shield.commit_binding(&"neck", Binding.new(Binding.Kind.COLLAR))
	_check(Distribution.fit(test_body, rules, rng) != &"" and Distribution.A.front(test_body) and Distribution.A.hind(test_body), "unrelated shield slot permits the normal K9 fitting")
	TermsScript.active = previous
	test_body.free()
	shield.free()

	_set_mode(MODE_PURE)
	var tail := Binding.new(Binding.Kind.K9_TAIL, 2)
	tail.egg_site = &"anus_inner"
	tail.motor.configure(1)
	var slot: StringName = Binding.EGG_SLOTS[0]
	var fitted: bool = cosmetic.commit_binding(slot, tail)
	_pick_wear("eggs", 0)
	var info := _row_worn_info("eggs")
	_check(fitted and info.count == 1 and info.get("capacity") == 2, "K9 tail occupies a slot without counting as a regular egg")
	_on_remove("eggs")
	_check(cosmetic.binding_at(slot) == tail and cosmetic.egg_slots().size() == 1 and _row_worn_info("eggs").count == 0, "egg clear preserves the K9 tail")
	_select_category("all")
	_on_clear_all()
	_check(cosmetic.binding_at(slot) == null and cosmetic._worn.is_empty(), "workshop layer clear releases a leftover K9 tail")
	_set_mode(MODE_REAL)

func _k9_option(key: String, field: String, value) -> int:
	var opts: Array = rows[key]["spec"]["options"]
	for i in opts.size():
		if opts[i].has(field) and opts[i][field] == value:
			return i
	return -1

func _test_k9_workshop() -> void:
	const TailScript = preload("res://mods/k9/catalog.gd")
	var b = actor.body
	var bag = actor.inventory
	var previous_k9: bool = Options.k9_enabled
	# --- gate: community mod off -> rows hidden, wear refused -----------------
	Options.k9_enabled = false
	_apply_filter()
	_clear_body(b)
	_clear_body(cosmetic)
	_set_mode(MODE_REAL)
	_check(_is_k9_row("k9_front") and not rows["k9_front"]["line"].visible and not rows["k9_hind"]["line"].visible and not rows["k9_tail"]["line"].visible and _search_label.text == "32 / 32", "K9 rows stay hidden while the community mod is off")
	_search_edit.text = "K9"
	_on_search_changed("K9")
	_check(_search_label.text == "0 / 32", "searching K9 finds nothing while the community mod is off")
	_search_edit.text = ""
	_on_search_changed("")
	_pick_wear("k9_front", 1)
	_check(b._worn.is_empty() and b.binding_at(&"armbinder") == null, "wearing K9 is refused while the community mod is off")
	# --- gate on: the three rows appear and join their categories -------------
	Options.k9_enabled = true
	_apply_filter()
	_check(rows["k9_front"]["line"].visible and rows["k9_hind"]["line"].visible and rows["k9_tail"]["line"].visible and _search_label.text == "35 / 35" and _cat_buttons["all"].text == "全部(35)", "turning the K9 community mod on shows three rows and counts 35")
	var k9_cat_ok := true
	for pair in [["arms", 10], ["legs", 12], ["special", 5], ["all", 35]]:
		_select_category(String(pair[0]))
		if _search_label.text != "%d / 35" % int(pair[1]):
			k9_cat_ok = false
	_check(k9_cat_ok, "K9 rows join arms/legs/special categories as 10 + 12 + 5 = 35")
	_select_category("all")
	_search_edit.text = "K9"
	_on_search_changed("K9")
	_check(_search_label.text == "3 / 35", "searching K9 finds its three rows only while the mod is on")
	_search_edit.text = ""
	_on_search_changed("")

	# --- whole-set wear: one K9 row press installs front + hind + tail ---------
	var plus_i := _k9_option("k9_front", "k9_spec", TailScript.PLUS)
	var light_i := _k9_option("k9_front", "k9_spec", TailScript.LIGHT)
	var hind_i := _k9_option("k9_hind", "k9_spec", TailScript.STANDARD)
	var hind_plus_i := _k9_option("k9_hind", "k9_spec", TailScript.PLUS)
	var tail_i4 := _k9_option("k9_tail", "level", 4)
	var tail_i2 := _k9_option("k9_tail", "level", 2)
	_check(plus_i >= 0 and light_i >= 0 and hind_i >= 0 and hind_plus_i >= 0 and tail_i4 >= 0 and tail_i2 >= 0, "K9 paw rows expose light/standard/Plus and the tail row exposes three levels")
	_check(rows["k9_front"]["picker"].item_count == 3 and rows["k9_hind"]["picker"].item_count == 3 and rows["k9_tail"]["picker"].item_count == 3, "K9 rows keep three options each")
	_clear_body(b)
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_tail", tail_i4)
	var front = b.binding_at(&"armbinder")
	var hind = b.binding_at(&"thigh_root")
	var tail = null
	var tail_slot: StringName = &""
	for slot in Binding.EGG_SLOTS:
		var it = b.binding_at(slot)
		if it != null and int(it.kind) == int(Binding.Kind.K9_TAIL):
			tail = it
			tail_slot = slot
	_check(front != null and int(front.kind) == int(Binding.Kind.K9_FRONT) and front.k9_spec == TailScript.PLUS and front.display_name.ends_with("Plus"), "first K9 wear installs the front Plus paw from its picker")
	_check(hind != null and int(hind.kind) == int(Binding.Kind.K9_HIND) and hind.k9_spec == TailScript.PLUS and hind.display_name.ends_with("Plus"), "first K9 wear installs the hind Plus paw from its picker")
	_check(tail != null and int(tail.level) == 4 and tail.egg_site == &"anus_inner", "first K9 wear installs the tail level from its picker")
	_check(rows["k9_front"]["action"].text == "卸下" and rows["k9_hind"]["action"].text == "卸下" and rows["k9_tail"]["action"].text == "卸下", "worn K9 rows offer whole-set unload")
	_check(String(rows["k9_front"]["name"].text).find("已锁定") >= 0 and _k9_paw_row_locked("k9_front") and _k9_paw_row_locked("k9_hind"), "worn front/hind rows are marked locked")
	_check(not rows["armbinder"]["dot"].text.contains("●") and int(_row_worn_info("armbinder").get("index", -1)) == -1, "the ordinary armbinder row does not claim the K9 paw")
	_check(_worn_option_index("k9_front", rows["k9_front"]["spec"], b) == plus_i and _worn_option_index("k9_tail", rows["k9_tail"]["spec"], b) == tail_i4, "worn K9 parts map back to their picked options")

	var paw_wear := [front.durability, front.slip_durability, tail.durability]
	_press("low")
	_check(front.durability == 1.0 and front.slip_durability == 1.0 and hind.durability == 1.0 and hind.slip_durability == 1.0, "K9 Plus floor on both tracks")
	_check(tail.durability == 0.01, "ordinary accessories receive low wear too")
	_press("low")
	_check(paw_wear == [front.durability, front.slip_durability, tail.durability], "K9 and accessory durability restored")

	# --- workshop-fitted K9 shows the standalone K9 portrait card --------------
	# The selftest save has no K9 term active, so mods/k9/ending.gd is not
	# installed by the player; the workshop has to attach the card itself.
	var stage = actor.get_parent()
	var panel = stage.get_node_or_null("Overlay/Location/CommandPanel")
	_check(panel != null and panel.get("portrait") != null, "the factory command panel exposes the portrait host")
	var portrait_host = panel.portrait
	var k9_card = portrait_host.get_node_or_null("K9Portrait")
	_check(k9_card != null, "wearing the K9 trio through the workshop attaches a K9Portrait card")
	if k9_card != null:
		actor.k9_prone = true
		k9_card.refresh()
		_check(k9_card.visible and String(k9_card.selected) == "crawl_front_both_tail.png", "the workshop-fitted K9 card shows the packaged crawl-front K9 portrait")
		actor.k9_prone = false
		k9_card.refresh()

	# --- locked paws: no single swap; ordinary sleeve/garter cannot replace them
	_pick("k9_front", light_i)
	_on_wear("k9_front")
	_check(b.binding_at(&"armbinder") == front and b.binding_at(&"armbinder").k9_spec == TailScript.PLUS, "a worn K9 front paw cannot be swapped or removed on its own")
	_pick("k9_hind", hind_i)
	_on_wear("k9_hind")
	_check(b.binding_at(&"thigh_root") == hind and b.binding_at(&"thigh_root").k9_spec == TailScript.PLUS, "a worn K9 hind paw cannot be swapped or removed on its own")
	_pick_wear("armbinder", 0)
	_check(b.binding_at(&"armbinder") == front, "the ordinary armbinder row cannot replace a worn K9 front paw")
	_pick_wear("thigh_root", rows["thigh_root"]["picker"].item_count - 1)
	_check(b.binding_at(&"thigh_root") == hind, "the ordinary garter row cannot replace a worn K9 hind paw")
	var paw_block_reason := _wear_failure_reason(rows["armbinder"]["spec"], rows["armbinder"]["spec"]["options"][0], b)
	_check(paw_block_reason.find("K9") >= 0 and paw_block_reason.find("整套卸下") >= 0, "the blocked sleeve attempt explains the K9 lock")

	# --- only the tail may be swapped ------------------------------------------
	_pick("k9_tail", tail_i2)
	_on_card_action("k9_tail")
	tail = b.binding_at(tail_slot)
	_check(tail != null and int(tail.level) == 2 and b.binding_at(&"armbinder") == front and b.binding_at(&"thigh_root") == hind, "the tail row swaps only the tail level and leaves the paws alone")
	_check(rows["k9_tail"]["action"].text == "卸下" and String(rows["k9_front"]["name"].text).find("已锁定") >= 0, "after a tail swap the unload stays whole-set and the paws stay locked")
	_pick("k9_tail", tail_i2)
	_on_card_action("k9_tail")
	_check(b.binding_at(&"armbinder") == null and b.binding_at(&"thigh_root") == null and b.egg_slots(&"").is_empty(), "unloading the tail row removes the whole K9 trio")

	# --- whole-set unload from a paw row, ignoring locks -----------------------
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_front", plus_i)
	front = b.binding_at(&"armbinder")
	hind = b.binding_at(&"thigh_root")
	tail = null
	for slot in Binding.EGG_SLOTS:
		var it2 = b.binding_at(slot)
		if it2 != null and int(it2.kind) == int(Binding.Kind.K9_TAIL):
			tail = it2
	_check(front != null and hind != null and tail != null, "K9 trio worn again for the unload test")
	var k9_cards := 0
	for child in portrait_host.get_children():
		if String(child.name).contains("K9Portrait"):
			k9_cards += 1
	_check(k9_cards == 1, "re-wearing K9 through the workshop keeps exactly one K9 portrait card")
	front.has_lock = true
	hind.has_lock = true
	tail.has_lock = true
	_on_card_action("k9_front")
	_check(b.binding_at(&"armbinder") == null and b.binding_at(&"thigh_root") == null and b.egg_slots(&"").is_empty(), "a K9 paw row unloads the whole trio even when every part is locked")
	_check(rows["k9_front"]["action"].text == "戴上" and rows["k9_hind"]["action"].text == "戴上" and rows["k9_tail"]["action"].text == "戴上", "K9 rows return to the wear state once unloaded")

	# --- precheck: hand gear blocks the whole first wear; old gear survives ---
	_clear_body(b)
	_pick_wear("wrist", 0)
	_pick_wear("armbinder", 0)
	var kept = b.binding_at(&"armbinder")
	_check(b.binding_at(&"wrist") != null and kept != null and int(kept.kind) == int(Binding.Kind.ARMBINDER), "wrist cuffs and an ordinary armbinder coexist for the K9 conflict test")
	var before_sig := _sig(b)
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_front", plus_i)
	_check(_sig(b) == before_sig and b.binding_at(&"armbinder") == kept, "a blocked first K9 wear installs nothing and leaves the previous gear untouched")
	var front_reason := _wear_failure_reason(rows["k9_front"]["spec"], rows["k9_front"]["spec"]["options"][plus_i], b)
	_check(front_reason.find("手臂") >= 0 or front_reason.find("手部") >= 0, "K9 front failure explains the arm/hand conflict")
	var failed_swap := _wear_option(rows["k9_front"]["spec"], rows["k9_front"]["spec"]["options"][plus_i], b)
	_check(not failed_swap and b.binding_at(&"armbinder") == kept, "a blocked K9 front precheck keeps the previously worn armbinder")
	_clear_body(b)

	# --- hind paw conflict: mid-thigh belt blocks the whole trio ---------------
	_pick_wear("mid_thigh", 0)
	_check(b.is_worn(&"mid_thigh"), "mid-thigh belt fitted for K9 hind conflict test")
	var belt_kept = b.binding_at(&"mid_thigh")
	_pick_wear("k9_hind", hind_plus_i)
	var any_k9 := false
	for it3 in b._worn.values():
		if it3 != null and Binding.K9_IDS.has(it3.kind):
			any_k9 = true
	_check(not any_k9 and b.binding_at(&"thigh_root") == null and b.binding_at(&"mid_thigh") == belt_kept, "K9 hind is refused while another leg restraint is worn")
	_on_remove("mid_thigh")
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_hind", hind_i)
	_check(b.binding_at(&"thigh_root") != null and int(b.binding_at(&"thigh_root").kind) == int(Binding.Kind.K9_HIND) and b.binding_at(&"thigh_root").k9_spec == TailScript.STANDARD, "K9 hind fits after the leg conflict is removed")
	_check(b.binding_at(&"armbinder") != null and int(b.binding_at(&"armbinder").kind) == int(Binding.Kind.K9_FRONT) and b.egg_slots(&"").size() == 1, "the hind row also brings the front paw and tail")
	_on_card_action("k9_hind")
	_check(b.binding_at(&"thigh_root") == null and b.binding_at(&"armbinder") == null and b.egg_slots(&"").is_empty(), "K9 hind row unloads the whole trio")

	# --- tail row and the egg slots --------------------------------------------
	for i in 3:
		_pick_wear("eggs", i % 2)
	_check(b.egg_slots(&"").size() == 3, "three eggs fill all egg slots")
	var egg_before := _sig(b)
	_pick_wear("k9_front", plus_i)
	_check(_sig(b) == egg_before and b.binding_at(&"armbinder") == null, "first K9 wear is refused while three eggs occupy every slot (the tail needs one)")
	var tail_refused: bool = not _wear_option(rows["k9_tail"]["spec"], rows["k9_tail"]["spec"]["options"][tail_i4], b)
	_check(tail_refused and _sig(b) == egg_before and b.egg_slots(&"").size() == 3, "K9 tail is refused while three eggs occupy every slot")
	_check(_wear_failure_reason(rows["k9_tail"]["spec"], rows["k9_tail"]["spec"]["options"][tail_i4], b).find("跳蛋槽已满") >= 0, "K9 tail failure explains the full egg slots")
	_clear_body(b)

	# --- tail + regular egg share the remaining egg slots ----------------------
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_tail", tail_i4)
	_pick_wear("eggs", 0)
	var eggs_info := _row_worn_info("eggs")
	_check(int(eggs_info.get("count", 0)) == 1 and int(eggs_info.get("capacity", 0)) == 2 and bool(_row_worn_info("k9_tail").get("active", false)), "normal eggs share the remaining places with the K9 tail")
	_check(int(_row_worn_info("k9_tail").get("index", -1)) == tail_i4, "the tail row still reports its level next to a regular egg")
	var tail_kept = null
	var tail_kept_slot: StringName = &""
	for slot in Binding.EGG_SLOTS:
		var it4 = b.binding_at(slot)
		if it4 != null and int(it4.kind) == int(Binding.Kind.K9_TAIL):
			tail_kept = it4
			tail_kept_slot = slot
	_on_remove("eggs")
	_check(b.binding_at(tail_kept_slot) == tail_kept and b.egg_slots(&"").size() == 1 and int(_row_worn_info("eggs").get("count", 0)) == 0, "egg clear keeps the K9 tail")
	_on_card_action("k9_front")
	_check(b.binding_at(&"armbinder") == null and b.egg_slots(&"").is_empty(), "front row unload removes the K9 tail too")

	# --- partial set: a missing paw can be filled in; unload stays whole-set ---
	_clear_body(b)
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_front", plus_i)
	b.erase_equipment(&"armbinder", &"")
	b.settle_equipment()
	_check(b.binding_at(&"armbinder") == null and b.binding_at(&"thigh_root") != null, "front paw removed directly to simulate a partial K9 set")
	_pick("k9_front", light_i)
	_on_wear("k9_front")
	_check(b.binding_at(&"armbinder") != null and int(b.binding_at(&"armbinder").kind) == int(Binding.Kind.K9_FRONT) and b.binding_at(&"armbinder").k9_spec == TailScript.LIGHT, "a missing K9 front paw can be filled in (light)")
	_check(b.binding_at(&"thigh_root") != null and int(b.binding_at(&"thigh_root").kind) == int(Binding.Kind.K9_HIND) and b.egg_slots(&"").size() == 1, "filling the missing paw leaves the worn hind paw and tail alone")
	_on_card_action("k9_front")
	_check(b.binding_at(&"armbinder") == null and b.binding_at(&"thigh_root") == null and b.egg_slots(&"").is_empty(), "whole-set unload works from a filled-in paw")

	# --- presets round trip: K9 front + hind + tail + egg + eye ----------------
	_clear_body(b)
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_plus_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_front", plus_i)
	_pick_wear("eggs", 1)
	_pick_wear("eyes", 0)
	_save_preset(3)
	_clear_body(b)
	_load_preset(3)
	var front2 = b.binding_at(&"armbinder")
	var hind2 = b.binding_at(&"thigh_root")
	var tail2 = null
	var egg2 := 0
	for slot in Binding.EGG_SLOTS:
		var it5 = b.binding_at(slot)
		if it5 == null:
			continue
		if int(it5.kind) == int(Binding.Kind.K9_TAIL):
			tail2 = it5
		elif int(it5.kind) == int(Binding.Kind.VIBRATION_EGG):
			egg2 += 1
	_check(front2 != null and int(front2.kind) == int(Binding.Kind.K9_FRONT) and front2.k9_spec == TailScript.PLUS, "preset round-trips the K9 front Plus spec")
	_check(hind2 != null and int(hind2.kind) == int(Binding.Kind.K9_HIND) and hind2.k9_spec == TailScript.PLUS, "preset round-trips the K9 hind Plus spec")
	_check(tail2 != null and int(tail2.level) == 4 and egg2 == 1 and b.is_worn(&"eyes"), "preset round-trips the K9 tail level, remaining egg and other gear")
	# legacy K9-less snapshot still restores its own gear and leaves no K9 behind
	var legacy := {"worn": {"armbinder": 0}}
	var legacy_ok := _restore_snapshot(b, legacy, true)
	var still_k9 := false
	for it6 in b._worn.values():
		if it6 != null and Binding.K9_IDS.has(it6.kind):
			still_k9 = true
	_check(legacy_ok and b.binding_at(&"armbinder") != null and int(b.binding_at(&"armbinder").kind) == int(Binding.Kind.ARMBINDER) and not still_k9 and b.egg_slots(&"").is_empty(), "legacy K9-less snapshot restores its own gear and leaves no K9 behind")
	_clear_body(b)

	# --- pure appearance K9: real crawl, usable hands/feet, no slowdown --------
	_set_mode(MODE_PURE)
	_apply_filter()
	_clear_body(b)
	_clear_body(cosmetic)
	actor.k9_prone = false
	actor.apply_fitted_posture(actor.Posture.STANDING, actor.global_position)
	_check(rows["k9_front"]["line"].visible and rows["k9_hind"]["line"].visible and rows["k9_tail"]["line"].visible and _search_label.text == "35 / 35", "K9 rows are available on the pure appearance layer")
	_check(not actor.k9_active() and not actor.k9_no_feet(), "appearance K9 is inactive until it is worn on the twin")
	_pick("k9_front", light_i)
	_pick("k9_hind", hind_i)
	_pick("k9_tail", tail_i2)
	_pick_wear("k9_front", light_i)
	var twin_front = cosmetic.binding_at(&"armbinder")
	var twin_hind = cosmetic.binding_at(&"thigh_root")
	_check(twin_front != null and int(twin_front.kind) == int(Binding.Kind.K9_FRONT) and twin_front.k9_spec == TailScript.LIGHT, "pure appearance K9 fits the light front paw on the twin")
	_check(twin_hind != null and int(twin_hind.kind) == int(Binding.Kind.K9_HIND) and b.binding_at(&"armbinder") == null and b.binding_at(&"thigh_root") == null, "pure appearance K9 stays on the twin and leaves the real body empty")
	_check(cosmetic.egg_slots(&"").size() == 1 and bool(_row_worn_info("k9_tail").get("active", false)), "pure appearance K9 fits its tail into a twin egg slot")
	_check(actor.k9_active() and actor.k9_no_feet() and actor.k9_portrait_body() == cosmetic, "pure appearance K9 drives the posture helpers and the portrait body")
	_check(actor.posture == actor.Posture.SITTING, "fitting appearance K9 with a hind paw sits the actor down")
	actor.set_posture(actor.Posture.STANDING)
	_check(actor.posture != actor.Posture.STANDING and actor.posture_target != actor.Posture.STANDING, "appearance K9 hind paw refuses a request to stand")
	var controls = actor.get_parent().get_node_or_null("Overlay/Location/PostureControls")
	_check(controls != null, "the factory posture controls are reachable")
	if controls != null:
		controls._refresh_actions()
		controls._labels()
		_check(not controls.buttons[actor.Posture.STANDING].visible and controls.k9_down.visible, "appearance K9 hides the stand button and exposes the prone button")
		_check(String(controls.buttons[actor.Posture.SUPINE].text).find("爬行") >= 0, "appearance K9 relabels the lie button as crawl")
	_check(b.hand_capacity == 2 and not b.hands_bound and b.foot_slot_available, "appearance K9 leaves the real hands and feet usable for items")
	if k9_card != null:
		k9_card.refresh()
		_check(k9_card.visible and String(k9_card.selected) == "crawl_front_both_tail.png", "the portrait card shows the twin's appearance K9 while sitting")
	_check(not cosmetic.can_wear_suit() and not _wear_option(rows["suit"]["spec"], rows["suit"]["spec"]["options"][0], cosmetic), "a suit cannot be worn on the twin while appearance K9 is on")
	_check(not b.can_wear_suit() and not _wear_option(rows["suit"]["spec"], rows["suit"]["spec"]["options"][0], b), "appearance K9 also forbids the real body's suit")
	var gate_script = preload("res://factory/gate_rules.gd")
	var gate = gate_script.new()
	_check(gate.status(gate_script.Rule.FREE_HANDS, actor, null, &"") == gate_script.Status.FAIL and gate.status(gate_script.Rule.FREE_FEET, actor, null, &"") == gate_script.Status.FAIL, "appearance K9 fails the FREE_HANDS and FREE_FEET gates")
	var pure_snap := _snapshot_state(cosmetic)
	_check(pure_snap["worn"].has("k9_front") and pure_snap["worn"].has("k9_hind") and pure_snap["worn"].has("k9_tail"), "pure appearance snapshot saves its K9 rows")
	_save_preset(3)
	var speed_with: float = actor.movement_speed(false, 64.0)
	_clear_body(cosmetic)
	_check(not actor.k9_active() and not actor.k9_no_feet(), "clearing the pure layer removes appearance K9 and its posture")
	var speed_without: float = actor.movement_speed(false, 64.0)
	_check(speed_with > 0.0 and absf(speed_with - speed_without) < 0.0001, "appearance K9 does not apply the K9 crawl speed divisor")
	_check(gate.status(gate_script.Rule.FREE_HANDS, actor, null, &"") == gate_script.Status.PASS and gate.status(gate_script.Rule.FREE_FEET, actor, null, &"") == gate_script.Status.PASS, "clearing appearance K9 restores the FREE_HANDS and FREE_FEET gates")
	if k9_card != null:
		k9_card.refresh()
		_check(not k9_card.visible, "the K9 portrait hides once appearance K9 is cleared")
	_load_preset(3)
	var preset_front = cosmetic.binding_at(&"armbinder")
	var preset_hind = cosmetic.binding_at(&"thigh_root")
	_check(preset_front != null and int(preset_front.kind) == int(Binding.Kind.K9_FRONT) and preset_hind != null and int(preset_hind.kind) == int(Binding.Kind.K9_HIND) and actor.k9_active(), "pure appearance preset restores K9 onto the twin")
	if k9_card != null:
		k9_card.refresh()
		_check(k9_card.visible and String(k9_card.selected) == "crawl_front_both_tail.png", "the K9 portrait returns with the restored appearance K9")
	_check(actor.k9_can_lie_down(), "appearance K9 allows the prone action")
	actor.k9_lie_down()
	_check(actor.k9_prone and actor.posture == actor.Posture.SUPINE, "appearance K9 can lie prone")
	if actor.k9_prone:
		actor.set_posture(actor.Posture.SUPINE)
		_check(not actor.k9_prone, "the crawl button leaves the appearance K9 prone state")
	actor.k9_prone = false
	actor.apply_fitted_posture(actor.Posture.SITTING, actor.global_position)
	_select_category("all")
	_on_clear_all()
	_check(cosmetic._worn.is_empty() and b._worn.is_empty() and not actor.k9_active(), "pure layer clear-all releases appearance K9 without touching the real body")
	_set_mode(MODE_REAL)
	_apply_filter()
	_check(rows["k9_front"]["line"].visible and rows["k9_hind"]["line"].visible and rows["k9_tail"]["line"].visible and b.k9_block_source == null, "K9 rows stay available after switching back to the real layer and the suit block is released")

	# --- gate off hides K9 from snapshot and restore ---------------------------
	Options.k9_enabled = false
	_apply_filter()
	_clear_body(b)
	_pick_wear("k9_front", plus_i)
	var snap_off := _snapshot_state(b)
	_check(not snap_off["worn"].has("k9_front") and not snap_off["worn"].has("k9_hind") and not snap_off["worn"].has("k9_tail") and b._worn.is_empty(), "with the mod off, K9 is refused and not saved into snapshots")
	var k9_snap := {"picks": {}, "worn": {"k9_front": plus_i, "k9_hind": hind_plus_i, "k9_tail": tail_i4}, "eggs": []}
	var ignored := _restore_snapshot(b, k9_snap, true)
	var k9_after := false
	for it7 in b._worn.values():
		if it7 != null and Binding.K9_IDS.has(it7.kind):
			k9_after = true
	_check(not ignored and not k9_after and b._worn.is_empty() and not rows["k9_front"]["line"].visible, "a saved K9 snapshot does not wear K9 while the community mod is off")
	Options.k9_enabled = true
	_apply_filter()

	# Both bulk actions keep a worn garter and release K9.
	_clear_body(b)
	_clear_body(cosmetic)
	_pick_wear("thigh_root", rows["thigh_root"]["picker"].item_count - 1)
	var garter = b.binding_at(&"thigh_root")
	var garter_bag = bag.garter
	var loot2 = load("res://factory_loot.gd")
	var left2 = loot2.restraint_key()
	var right2 = loot2.master_key()
	bag.thighs[0] = left2
	bag.thighs[1] = right2
	# Partial set (front + tail, garter kept on the thigh root): built through the
	# lower-level fit call because the linked UI only installs the whole trio.
	_pick("k9_front", plus_i)
	_pick("k9_tail", tail_i4)
	_wear_option(rows["k9_front"]["spec"], rows["k9_front"]["spec"]["options"][plus_i], b)
	_wear_option(rows["k9_tail"]["spec"], rows["k9_tail"]["spec"]["options"][tail_i4], b)
	_pick_wear("eyes", 0)
	_check(b.wears_garter() and b.binding_at(&"armbinder") != null and int(b.binding_at(&"armbinder").kind) == int(Binding.Kind.K9_FRONT) and b.egg_slots(&"").size() == 1, "garter + K9 front + K9 tail + eye gear fitted for clear test")
	_select_category("all")
	_on_clear_all()
	_check(b._worn.size() == 1 and b.binding_at(&"thigh_root") == garter and b.wears_garter() and bag.garter == garter_bag and bag.thighs == [left2, right2], "解除当前层 keeps the original garter and bag items while releasing K9 and eyes")
	_pick_wear("eyes", 0)
	_select_category("arms")
	_on_clear_target()
	_check(b._worn.size() == 1 and b.binding_at(&"thigh_root") == garter and bag.garter == garter_bag and bag.thighs == [left2, right2], "全部脱下 ignores category and preserves the loaded garter")
	_select_category("all")
	_pick("k9_front", plus_i)
	_pick("k9_hind", hind_i)
	_pick("k9_tail", tail_i4)
	_pick_wear("k9_hind", hind_i)
	_check(int(b.binding_at(&"thigh_root").kind) == int(Binding.Kind.K9_HIND) and b.egg_slots(&"").size() == 1, "K9 hind and tail fitted over the kept garter before 全部脱下")
	_on_clear_target()
	_check(b._worn.is_empty(), "全部脱下 clears the K9 trio after the hind paw replaced the garter")
	bag.thighs.fill(null)
	for category in ["arms", "legs", "special"]:
		_pick_wear("k9_front", plus_i)
		_check(_k9_set_info(b)["count"] == 3, "K9 trio fitted before clearing " + category)
		_select_category(category)
		_on_clear_all()
		_check(_k9_set_info(b)["count"] == 0, "whole K9 trio removed from " + category)
		_select_category("all")
	_clear_body(b)
	_clear_body(cosmetic)
	Options.k9_enabled = previous_k9
	_apply_filter()
	_set_mode(MODE_REAL)

func _press(id: String) -> void:
	trainer.buttons[id].pressed.emit()

func _test_console_layout() -> void:
	for pair in [[_trainer_page, 16], [_workshop_page, 20]]:
		var lists: Array = pair[0].find_children("*", "ScrollContainer", false, false)
		_check(lists.size() == 1 and lists[0].get_v_scroll_bar().custom_minimum_size.x == pair[1], "scrollbar width %d" % pair[1])
	var counts := {"存": 0, "用": 0, "删": 0}
	for child in _preset_hint.get_parent().get_children():
		if child is Button and counts.has(child.text):
			counts[child.text] += 1
			_check(child.custom_minimum_size == Vector2(51, 30), "preset button size: " + child.text)
	_check(counts == {"存": 3, "用": 3, "删": 3}, "all nine preset actions present")
	var has_set := false
	var has_refresh := false
	for button in _workshop_page.find_children("*", "Button", true, false):
		if button.text == "预设全套":
			has_set = true
		if button.text == "刷新" and button.get_parent() is HBoxContainer and button.get_index() > 0:
			var previous: Node = button.get_parent().get_child(button.get_index() - 1)
			has_refresh = previous is Label and previous.text == "刷新拘束读取状态"
	_check(not has_set and has_refresh, "refresh label directly precedes refresh without built-in set")
	var badges: Array = ui.find_children("*", "Label", true, false).filter(func(label): return label.text == "0.05fix")
	_check(badges.size() == 1 and badges[0].tooltip_text.is_empty(), "version badge follows official config/version without exposing the update note")
	_check(ui.find_children("*", "Label", true, false).all(func(label): return label.text != "0.03-fix4"), "stale 0.03-fix4 badge removed")

func _test_trainer_005() -> void:
	var encounter = actor.get_node("../PatrolEncounter")
	var processing: bool = encounter.is_physics_processing()
	_press("pause")
	_check(not encounter.is_physics_processing(), "patrol pause stops the field inspection driver")
	_press("patrol_normal")
	_check(encounter.is_physics_processing() == processing, "patrol pause restores previous encounter processing")
	_select_tab("trainer")
	var controls: Dictionary = trainer.buttons
	_check(controls.drive.text == "震动过载", "drive button caption")
	var sage_title: Node = controls.charge.get_parent().get_child(0)
	_check(sage_title is Label and sage_title.text == "大贤者（下次施法必成功，冷却翻倍）", "sage row explains effect")
	for pair in [["stamina","exhaust"],["steady","fall"],["low","full"],["zero","peak"],["charge","sage"],["pause","disable"],["alert_min","alert_max"],["lock","reinforce"]]:
		_check(controls[pair[0]].get_parent() == controls[pair[1]].get_parent(), "same line: " + str(pair))
	_check(controls.doors.text == "解锁所有门柜" and controls.box.text == "传送到最近箱柜" and controls.guard.text == "引来最近守卫" and controls.custody.text == "强制被收押", "four renamed actions")
	_check(controls.low.text == "极低（一秒脱缚）" and controls.full.text == "拉满" and trainer.wear.text.contains("原值"), "original wear is the default without a third button")
	_pick_wear("eyes", 0)
	var mask = actor.body.binding_at(&"eyes")
	mask.durability *= 0.5
	mask.slip_durability *= 0.75
	var original: float = mask.durability
	var slip: float = mask.slip_durability
	_press("low")
	_check(mask.durability == 0.01 and mask.slip_durability == 0.01, "quick release sets both tracks to 0.01")
	_pick_wear("tape", 0)
	trainer.evaluate()
	var tape = actor.body.binding_at(Binding.TAPE_HANDS[0])
	if tape == null: tape = actor.body.binding_at(Binding.TAPE_OUTER)
	_check(tape != null and tape.durability == 0.01 and tape.slip_durability == 0.0, "new single-track tape retains valid durability")
	_press("full")
	_check(mask.durability == mask.max_durability and mask.slip_durability == mask.slip_max_durability, "full durability replaces quick release")
	_press("full")
	_check(mask.durability == original and mask.slip_durability == slip and tape != null and tape.durability == tape.max_durability, "durability toggles restore original and newly fitted pieces")
	var cap: float = mask.max_durability
	var gain: float = mask.initial_for(Binding.Method.STRUGGLE) * 0.2
	_press("reinforce")
	trainer.evaluate()
	_check(mask.has_lock and is_equal_approx(mask.max_durability, cap + gain) and is_equal_approx(mask.durability, original + gain), "one reinforcement adds 20 percent and locks")
	_press("unlock")
	_press("lock")
	_check(mask.has_lock, "lock applies immediately")
	_press("unlock")
	trainer.evaluate()
	_check(not mask.has_lock and is_equal_approx(mask.max_durability, cap + gain), "lock and reinforcement never repeat")
	_clear_body(actor.body)
	var cuff := Binding.new(Binding.Kind.HANDCUFFS)
	actor.body.commit_binding(&"wrist", cuff)
	cuff.has_lock = true
	var cuff_hp: float = cuff.durability
	_press("unlock")
	_check(not cuff.has_lock and actor.body.binding_at(&"wrist") == cuff and cuff.durability == cuff_hp, "unlock preserves handcuffs and wear")
	_press("strip")
	_pick_wear("eyes", 0)
	trainer.evaluate()
	_check(actor.body.is_worn(&"eyes"), "strip does not repeat")
	_press("auto")
	_press("strip")
	_pick_wear("eyes", 0)
	trainer.evaluate()
	_check(not actor.body.is_worn(&"eyes") and trainer.active.has("auto"), "strip leaves automatic removal running")
	_press("auto")
	var points: Vector3i = actor.build.points
	trainer.set_points(Vector3i(points.x, points.y, 0))
	var changes := [0]
	var count_change := func(): changes[0] += 1
	actor.inventory.changed.connect(count_change)
	_press("stats")
	trainer.evaluate()
	_press("stats")
	actor.inventory.changed.disconnect(count_change)
	_check(changes[0] == 2, "backpack refreshes only when crossing magic 5 on and off")
	trainer.set_points(points)
	_test_delayed()
	_test_sage()

func _test_delayed() -> void:
	var pleasure = actor.pleasure
	var before: float = pleasure.value
	pleasure.value = 21.0
	var events := [0]
	var count := func(_amount): events[0] += 1
	pleasure.value_changed.connect(count)
	_select_tab("trainer")
	for id in ["zero", "peak"]:
		_press(id)
		_check(trainer.pending == id and trainer.summary.text.contains(trainer.buttons[id].text), "first press queues " + id)
		_press(id)
		_check(trainer.pending == "" and trainer.summary.text.begins_with("持续 "), "second press cancels " + id)
		_press(id)
		_check(trainer.pending == id, "third press queues again: " + id)
		_press(id)
	toggle()
	_check(not ui.visible and pleasure.value == 21.0 and events[0] == 0, "closing after cancellation leaves pleasure unchanged")
	toggle()
	_select_tab("trainer")
	_press("zero")
	_press("peak")
	_select_tab("workshop")
	_press("zero")
	_check(pleasure.value == 21.0 and trainer.pending == "peak" and events[0] == 0, "tab switch does not commit queued commands")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	_input(key)
	_check(not ui.visible and pleasure.value == pleasure.maximum and events[0] == 1 and trainer.pending == "", "Esc applies only the final peak once")
	_press("zero")
	_check(trainer.pending == "", "closed panel cannot queue another action")
	toggle()
	_select_tab("trainer")
	_press("peak")
	_press("zero")
	key.keycode = KEY_F8
	_input(key)
	_check(not ui.visible and pleasure.value == 0.0 and events[0] == 2, "F8 applies only the final zero once")
	toggle()
	pleasure.value_changed.disconnect(count)
	pleasure.value = before

func _test_sage() -> void:
	var before: bool = actor.sage_ready
	actor.sage_ready = false
	_press("charge")
	var rev: int = actor.cooldown_revision
	_press("charge")
	_check(actor.sage_ready and actor.cooldown_revision == rev, "sage single grants only one layer")
	actor.sage_ready = false
	trainer.evaluate()
	_check(not actor.sage_ready, "single does not replenish")
	_press("sage")
	_check(actor.sage_ready, "continuous sage grants immediately")
	actor.sage_ready = false
	trainer._after_spell(null, 0, 0)
	_check(actor.sage_ready, "cast completion refills before the next timer")
	actor.sage_ready = false
	trainer.evaluate()
	_press("sage")
	_check(actor.sage_ready, "turning off leaves the current sage charge")
	actor.sage_ready = false
	trainer._after_spell(null, 0, 0)
	trainer.evaluate()
	_check(not actor.sage_ready, "sage stays consumed after switch off")
	actor.sage_ready = before

func _test_coins() -> void:
	const Progress = preload("res://player/escape_progress.gd")
	const Slots = preload("res://factory/save_slots.gd")
	var run = actor.build.progress
	var session = Progress.Session.current
	_check(run != null and run.slot == Progress.active_slot and run._ledger.session == session, "coin card targets the active run")
	_check(session != null and Slots.read(session.number).has("data"), "active slot resolves to a readable save")
	var start: int = run.archive.coins
	_check(trainer.buttons.coins.text == "+100" and trainer.buttons["empty"].text == "清空", "coin controls expose +100 and clear")
	for amount in [start + 100, start + 200, 0]:
		_press("empty" if amount == 0 else "coins")
		_check(run.archive.coins == amount and session.files.progress.escape.archive.coins == amount and Progress.new(run.slot).archive.coins == amount, "coins persisted to owning session: %d" % amount)
	_check(run.workshop_coins(start) and session.files.progress.escape.archive.coins == start and not run._ledger.locked(), "restore wallet through checked session")

func _test_encounter() -> void:
	var e = actor.get_node("../PatrolEncounter")
	_press("alert_max")
	_check(e.alert.value == 100, "max alert lock")
	e.change_alert(-20, true)
	trainer.evaluate()
	_check(e.alert.value == 100, "max lock replenishes")
	_check(e._reserve.size() >= 2, "max alert produces the two reserve elites")
	if e._reserve.size() >= 2:
		var cargo := [e._reserve[0].cargo.size(), e._reserve[1].cargo.size()]
		_press("cards")
		_check(e._reserve[0].cargo.size() == cargo[0] + 1 and e._reserve[1].cargo.size() == cargo[1] + 1, "vault cards go to reserve patrols")
	_press("clear_alert")
	_check(e.alert.value == 0 and not trainer.active.has("alert_max"), "one-shot zero cancels max lock and crosses the 70 floor")
	e.change_alert(4)
	trainer.evaluate()
	_check(e.alert.value == 4, "normal alert remains free")
	_press("clear_alert")
	_check(e.alert.value == 0, "normal single clear")
	_press("alert_min")
	_press("alarm")
	_check(e.alert.value == 100 and trainer.active.has("alert_min"), "alarm still delivers all 100 points under zero lock")
	_press("clear_alert")
	_check(e.alert.value == 100, "single clear is inert under zero lock")
	trainer.evaluate()
	_check(e.alert.value == 0, "zero lock resumes next tick")
	_press("alert_normal")
	var destroyed_before: int = e.destroyed
	_press("iron")
	if not e.iron_unit: e._create_unit(e.Patrol.Kind.BOX, true)
	var boss = e.iron_unit
	var hp: int = boss.health
	trainer.evaluate()
	_check(boss.overheat > 0 and boss.down_left > 0 and boss.health == hp, "iron acquired after awakening")
	boss.down_left = 0.2
	trainer.evaluate()
	_check(boss.down_left > 1.0 and not boss.deploy_pending, "iron remains overheated")
	var gun = e.turrets[0]
	var gun_hp: int = gun.health
	var running: bool = gun.is_physics_processing()
	_press("turrets")
	_check(not gun.is_physics_processing(), "fixed turret frozen")
	_press("iron")
	_check(boss.overheat == 0 and boss.down_left == 0 and boss.health == hp, "iron recovers independently")
	e.deploy_iron_turret(actor.global_position + Vector2(40, 0))
	var added = e.iron_mounts.back()
	trainer.evaluate()
	_check(not added.is_physics_processing() and gun.health == gun_hp and e.destroyed == destroyed_before and e.alert.value == 0, "new mount frozen without damage, defeat or alert")
	_press("turrets")
	_check(added.is_physics_processing() and gun.is_physics_processing() == running, "both turret types recover")
	_press("doors")
	var fixtures_unlocked := true
	for fixture in actor.get_parent().openables:
		if fixture.has_lock or fixture.starts_locked: fixtures_unlocked = false
	_check(fixtures_unlocked, "door and cabinet lock flags cleared")
	_press("doors")
	_press("pause")
	_check(boss.is_physics_processing() and gun.is_physics_processing() == running, "patrol pause excludes iron and turrets")
	_press("disable")
	trainer.evaluate()
	var first: int = e.destroyed
	var alert_after: int = e.alert.value
	trainer.evaluate()
	_check(first > destroyed_before and e.destroyed == first and e.alert.value == alert_after and boss.health == hp and gun.health == gun_hp and added.health > 0, "ordinary patrols disabled once, machines excluded")
	var fresh = e._create_unit(e.Patrol.Kind.DRONE)
	trainer.evaluate()
	var after: int = e.destroyed
	trainer.evaluate()
	_check(fresh.health == 0 and after == first + 1 and e.destroyed == after, "new patrol disabled exactly once")
	_press("patrol_normal")
	# Simulate a player destroying a frozen mount and defeating overheated Iron.
	_press("turrets")
	added.take_hit(added.health, false)
	_press("turrets")
	_check(added.health == 0 and not added.is_physics_processing(), "turret switch cannot revive a wreck")
	_press("iron")
	boss.take_hit(boss.health, false)
	_press("iron")
	_check(boss.health == 0, "iron switch cannot revive a defeated boss")

func _run_selftest() -> void:
	_st_pass = 0
	_st_fail = 0
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	# Exercise the real open path so deferred panel fitting runs exactly as it
	# does when the pause-menu entry is used.
	if not ui.visible:
		toggle()
		for _fit_frame in range(7):
			await get_tree().process_frame
	_st("== F8 console selftest ==")
	_st("save=" + ProjectSettings.globalize_path(STATE_PATH) + " mode=%d tab=%s actor=%s" % [mode, _tab, str(actor != null)])
	_state_loaded = true
	# Baseline catalog checks assume the external K9 community mod is off; the
	# K9 workshop test turns it on explicitly and restores the previous value.
	var k9_setting_before: bool = Options.k9_enabled
	Options.k9_enabled = false
	_apply_filter()
	_check(rows.size() == 35 and rows.has("k9_front") and rows.has("k9_hind") and rows.has("k9_tail"), "catalog keeps our 32 logical rows plus 3 K9 rows")
	_check(not rows["k9_front"]["line"].visible and not rows["k9_hind"]["line"].visible and not rows["k9_tail"]["line"].visible and _search_label.text == "32 / 32" and _cat_buttons["all"].text == "全部(32)", "K9 rows are hidden, uncounted and absent from search while the K9 community mod is off")
	_check(mode == MODE_REAL and mode_picker.selected == 0, "fresh config defaults to real workshop mode")
	_check(is_instance_valid(trainer) and trainer.active.is_empty() and not trainer.buttons.has("keys") and not ("hotkeys" in trainer) and not trainer.get_script().get_script_constant_map().has("SHORTCUTS"), "hotkey toggle, shortcuts and hotkey state removed; switches initially off")
	_check(ui.name == "ConsolePanel" and ui.find_child("ConsoleClose", true, false).tooltip_text == "关闭控制台（Esc）" and ui.find_children("*","Label",true,false).any(func(label): return label.text == "✦ 控制台"), "console title and close hint")

	# ---- catalog: our complete, non-fragmented rows --------------------------
	_check(not rows.has("shoulder_left") and not rows.has("shoulder_right") and not rows.has("rope_shoulder_left") and not rows.has("rope_shoulder_right") and not rows.has("wrist_rope") and not rows.has("tape_left") and not rows.has("tape_right"), "no fragmented shoulder/rope/wrist/tape rows from the 41-slot table")
	var up_spec: Dictionary = rows["upper"]["spec"]
	var up_opts: Array = up_spec["options"]
	var up_pick: OptionButton = rows["upper"]["picker"]
	_check(up_opts.size() == 18 and up_pick.item_count == 18, "upper rope is one row with 18 options (6 combos x 3 grades)")
	var upper_ok := true
	for i in up_opts.size():
		var t := up_pick.get_item_text(i)
		var o: Dictionary = up_opts[i]
		if not (("%d级" % int(o["grade"])) in t and ("日式" in t or "箱式" in t) and ("缚" in t)):
			upper_ok = false
	_check(upper_ok, "upper options show grade/colour/combination in their labels")
	_check(rows["mouth"]["spec"]["options"].size() == 13, "mouth keeps 10 legacy options and adds 3 harness variants")
	_check(rows["chest"]["spec"]["options"].size() == 4 and bool(rows["chest"]["spec"]["options"][3].get("follow_upper", false)) and String(rows["chest"]["spec"]["options"][3]["name"]) == "胸绳（随上身绳缚）", "chest keeps 3 leather belt grades plus one chest rope that follows the upper rope")
	_check(rows["armbinder"]["spec"]["options"].size() == 5, "armbinder keeps our 5 options")
	_check(rows["eggs"]["spec"]["options"].size() == 2, "egg row keeps both placement choices")
	_check(rows["beads"]["spec"]["options"].size() == 4, "bead row keeps 4 choices (3 sizes + anal hook)")
	var aligned := true
	for key in rows:
		var picker: OptionButton = rows[key]["picker"]
		if picker.item_count != (rows[key]["spec"]["options"] as Array).size():
			aligned = false
	_check(aligned, "every row exposes its full catalog instead of dynamically hiding types")
	_check(_tab_buttons.has("trainer") and _tab_buttons.has("workshop") and _ui_pages.has("trainer") and _ui_pages.has("workshop"), "trainer and workshop are real separate tabs")
	# ---- new mobile-friendly F8 UI structure --------------------------
	_check(open_button == null, "old floating HUD console button was removed")
	var entry_nodes = get_tree().root.find_children("ConsoleEntry", "Button", true, false)
	var marker_nodes = get_tree().root.find_children("MapMarker", "Button", true, false)
	var entry_ok: bool = entry_nodes.size() == 1 and marker_nodes.size() >= 1
	if entry_ok:
		var eb: Button = entry_nodes[0]
		entry_ok = (eb.text == "✦ 控制台（F8）") and eb.get_parent() == marker_nodes[0].get_parent() and eb.get_index() == marker_nodes[0].get_index() + 1
	_check(entry_ok, "F8 entry sits directly below the 初版小人 selector in the pause menu")
	_check(panel != null and panel.size.x <= 1240.5 and panel.size.y <= 780.5 and panel.size.y >= 600.0, "new panel fits the 1440x900 design viewport (max 1240x780)")
	_check(_mode_buttons.has("real") and _mode_buttons.has("pure") and _cat_buttons.size() == 5, "segmented workshop-layer buttons and five category pills exist")
	_test_console_layout()
	_check(_mode_box.visible == false and _tab == "trainer", "workshop-layer buttons stay hidden on the trainer tab")
	_select_tab("workshop")
	_check(_mode_box.visible and _tab == "workshop", "workshop tab reveals the layer controls")
	var cat_ok := true
	for pair in [["body", 8], ["arms", 9], ["legs", 11], ["special", 4], ["all", 32]]:
		_select_category(String(pair[0]))
		if _search_label.text != "%d / 32" % int(pair[1]):
			cat_ok = false
	_check(cat_ok, "five category pills partition our 32 rows as 8 + 9 + 11 + 4")
	_select_category("special")
	_check(rows["eggs"]["line"].visible and not rows["mouth"]["line"].visible, "category filter hides non-matching cards")
	_select_category("all")
	var m0: int = rows["mouth"]["picker"].selected
	_cycle_option("mouth", 1)
	var m1: int = rows["mouth"]["picker"].selected
	_cycle_option("mouth", -1)
	_check(m1 == posmod(m0 + 1, 13) and rows["mouth"]["picker"].selected == m0, "card arrows cycle options forward and back")
	_select_tab("trainer")

	# search filters rows by name and restores
	_search_edit.text = "箱式"
	_on_search_changed("箱式")
	_check(_search_label.text.find("1 / 32") >= 0, "search finds the single integrated upper-rope row")
	_search_edit.text = ""
	_on_search_changed("")
	_check(_search_label.text.find("32 / 32") >= 0, "clearing search restores all rows")

	# ---- pure appearance: workshop writes only the twin ----------------------
	_clear_body(actor.body)
	_clear_body(cosmetic)
	_set_mode(MODE_PURE)
	_check(mode == MODE_PURE and mode_picker.selected == 1 and not uses_real_body(), "pure appearance mode can be selected")
	_check(actor.body.block_new_bindings == false, "old global block switch stays off")
	_check(actor.body.cosmetic_block_source == cosmetic, "real body now has the appearance twin as its slot shield")
	_check(actor.view_body() == actor.body, "empty appearance twin falls back to the real body for display")
	_pick_wear("upper", 16)
	var cup = cosmetic.upper_rope
	_check(cup != null and int(cup.get("front")) == int(Upper.Front.JAPANESE) and int(cup.get("back")) == int(Upper.Back.PRAYER) and int(cup.get("grade")) == 3, "pure workshop wears upper option 16 on twin (日式前缚+后手观音缚, grade 3)")
	_check(actor.body.upper_rope == null and actor.body._worn.is_empty(), "pure workshop left the real body untouched")
	_check(actor.view_body() == cosmetic, "portrait now displays the appearance twin")
	_check(cosmetic.restraint_count > 0 and cosmetic.hands_bound, "twin itself reflects the upper rope for rendering")
	_pick_wear("eyes", 0)
	_check(cosmetic.is_worn(&"eyes") and not actor.body.is_worn(&"eyes"), "pure eye mask is only on the twin")
	_check(rows["eyes"]["action"].text == "取下" and rows["eyes"]["dot"].text == "●" and rows["eyes"]["state"].visible, "row card shows worn dot/state and a remove action after wearing")
	_on_card_action("eyes")
	_check(not cosmetic.is_worn(&"eyes") and rows["eyes"]["action"].text == "戴上" and rows["eyes"]["dot"].text == "○", "card action removes the worn row item and switches back to wear")
	_on_card_action("eyes")
	_check(cosmetic.is_worn(&"eyes") and rows["eyes"]["action"].text == "取下", "card action re-wears the selected option")

	# appearance eye now occupied -> real eye application must be intercepted
	actor.body.free_kinds = true
	var c_sig := _sig(cosmetic)
	actor.body.equip_binding(&"eyes", Binding.Kind.BLINDFOLD)
	_check(not actor.body.is_worn(&"eyes"), "occupied appearance slot (eyes): real blindfold application is blocked")
	actor.body.equip_binding(&"mouth", Binding.Kind.BALL_GAG)
	_check(actor.body.is_worn(&"mouth"), "empty appearance slot (mouth): real ball gag application passes")
	actor.body.equip_binding(&"neck", Binding.Kind.COLLAR)
	_check(actor.body.is_worn(&"neck"), "empty appearance slot (neck): real collar application passes")
	actor.body.equip_upper_rope(1, 2, 3, 1.0)
	_check(actor.body.upper_rope == null and not actor.body.is_worn(Upper.WRIST_SLOT) and not actor.body.is_worn(&"mid_upper_arm"), "occupied appearance arm slots: real upper rope fitting is blocked as a whole")
	_check(actor.body.is_worn(&"mouth") and actor.body.is_worn(&"neck"), "earlier allowed real fittings remain after a blocked fitting")
	_check(_sig(cosmetic) == c_sig, "blocked/allowed real fittings did not alter the appearance twin")
	# same-slot blocking continues to block even when the slot was cleared again
	actor.body.erase_equipment(&"eyes", &"removed")
	actor.body.settle_equipment()
	actor.body.equip_binding(&"eyes", Binding.Kind.BLINDFOLD)
	_check(not actor.body.is_worn(&"eyes"), "re-applying to an appearance-occupied slot remains blocked")
	# garter / wand share the thigh-root target; both paths must honour it
	_pick_wear("thigh_root", rows["thigh_root"]["picker"].item_count - 1)
	_check(cosmetic.wears_garter(), "pure thigh-root last option wears a garter on twin")
	_check(not actor.body.wear_garter(), "real wear_garter is blocked when appearance occupies thigh_root")
	_pick_wear("wand", 1)
	_check(cosmetic.binding_at(Binding.WAND) != null, "pure mode can still fit a wand on the twin")
	actor.body.equip_wand(-1, 4, false)
	_check(actor.body.binding_at(Binding.WAND) == null, "real wand application is blocked when appearance occupies its slot")
	actor.body.free_kinds = false

	# removals / presets / save-load work only on the current layer
	_on_remove("upper")
	_check(cosmetic.upper_rope == null and not cosmetic.is_worn(&"mid_upper_arm"), "pure 脱下 removes only the twin's upper rope")
	_check(actor.body.is_worn(&"mouth") and actor.body.is_worn(&"neck"), "removing appearance upper does not clear real body items")
	_pick_wear("upper", 4)
	var saved_sig := _sig(cosmetic)
	_save_state()
	var cfg := ConfigFile.new()
	var cfg_ok := cfg.load(STATE_PATH) == OK
	_check(cfg_ok and int(cfg.get_value("cosmetic", "version", 0)) == STATE_VERSION and int(cfg.get_value("cosmetic", "mode", -1)) == MODE_PURE, "pure mode saves as cfg v4 with pure mode")
	_check((cfg.get_value("cosmetic", "worn", {}) as Dictionary).has("upper") and (cfg.get_value("cosmetic", "worn", {}) as Dictionary).has("eyes"), "saved appearance snapshot contains upper + eyes")
	_save_preset(1)
	_clear_body(cosmetic)
	_check(_sig(cosmetic) != saved_sig, "twin cleared before preset test")
	_load_preset(1)
	_check(_sig(cosmetic) == saved_sig, "preset 1 round-trips twin appearance through JSON (numbers converted safely)")
	_delete_preset(1)
	_check(not FileAccess.file_exists(_data_path("preset1")), "preset 1 delete removes its JSON")
	_clear_body(cosmetic)
	_check(_sig(cosmetic) != saved_sig, "twin cleared before config reload")
	var restored := _load_state()
	_check(restored and mode == MODE_PURE and _sig(cosmetic) == saved_sig, "cfg reload restores the pure twin look and pure mode")
	_check(actor.body.is_worn(&"mouth") and actor.body.is_worn(&"neck"), "reloading the appearance config never touches real gameplay restraints")

	# ---- catalog breadth on the pure twin: keep our full options usable ------
	_clear_body(cosmetic)
	var up_twin_ok := true
	for i in up_opts.size():
		_clear_body(cosmetic)
		_pick_wear("upper", i)
		if cosmetic.upper_rope == null or _worn_option_index("upper", up_spec, cosmetic) != i:
			up_twin_ok = false
			_st("  upper twin mismatch i=%d got=%d sig=%s" % [i, _worn_option_index("upper", up_spec, cosmetic), _sig(cosmetic)])
	_check(up_twin_ok, "all 18 upper options wear on the pure twin and map back to their index")
	_clear_body(cosmetic)
	var mouth_opts: Array = rows["mouth"]["spec"]["options"]
	var mouth_ok := true
	for i in mouth_opts.size():
		_clear_body(cosmetic)
		_pick_wear("mouth", i)
		var mo: Dictionary = mouth_opts[i]
		var mi = cosmetic.binding_at(&"mouth")
		if mi == null or int(mi.kind) != int(mo["kind"]) or bool(mi.dildo_gag) != bool(mo.get("dildo", false)):
			mouth_ok = false
			_st("  mouth option mismatch i=%d sig=%s" % [i, _sig(cosmetic)])
	_check(mouth_ok, "all 13 mouth options wear and map correctly on the twin")
	var chest_ok := true
	var chest_opts: Array = rows["chest"]["spec"]["options"]
	for i in chest_opts.size():
		_clear_body(cosmetic)
		# 0.03-fix4 rule: chest ropes are anchored by a worn upper rope
		# (chest_rope_supported checks both CHEST_ANCHORS). That is our real
		# catalog semantics, not a missing option; give the rope its prerequisite.
		if i >= 3:
			_pick_wear("upper", 0)
		_pick_wear("chest", i)
		var co: Dictionary = chest_opts[i]
		var ci = cosmetic.binding_at(cosmetic.chest_belt_slot())
		var want_advanced := bool(co.get("advanced", false))
		var want_navy := bool(co.get("navy", false))
		if i >= 3:
			# Chest rope has no grade of its own: upper option 0 is grade 2.
			want_advanced = false
			want_navy = false
		if ci == null or int(ci.kind) != int(co["kind"]) or bool(ci.advanced) != want_advanced or bool(ci.navy) != want_navy:
			chest_ok = false
			_st("  chest option mismatch i=%d sig=%s" % [i, _sig(cosmetic)])
	_check(chest_ok, "all 4 chest options (3 leather belt grades + chest rope) wear correctly")
	# ---- chest rope follows the worn upper rope ------------------------------
	var chest_follow_ok := true
	for upper_i in [0, 1, 2, 7, 13, 17]:
		_clear_body(cosmetic)
		_pick_wear("upper", upper_i)
		_pick_wear("chest", 3)
		var up_grade := int(cosmetic.upper_rope.grade)
		var chest_item = cosmetic.binding_at(cosmetic.chest_belt_slot())
		var chest_mismatch: bool = chest_item == null or not chest_item.is_chest_rope or int(chest_item.kind) != int(Binding.Kind.ROPE)
		if not chest_mismatch:
			chest_mismatch = int(chest_item.level) != up_grade or bool(chest_item.advanced) != (up_grade >= 3) or bool(chest_item.navy) != (up_grade >= 4)
		if not chest_mismatch:
			chest_mismatch = _worn_option_index("chest", rows["chest"]["spec"], cosmetic) != 3
		if chest_mismatch:
			chest_follow_ok = false
			_st("  chest follow mismatch upper=%d grade=%d chest=%s" % [upper_i, up_grade, _sig(cosmetic)])
	_check(chest_follow_ok, "chest rope copies the worn upper rope grade/colour (2/3/4) and maps to its single option")
	_clear_body(cosmetic)
	_pick_wear("upper", 0)
	_pick_wear("chest", 3)
	_pick_wear("upper", 2)
	var synced_chest = cosmetic.binding_at(cosmetic.chest_belt_slot())
	_check(synced_chest != null and synced_chest.is_chest_rope and int(synced_chest.level) == 4 and synced_chest.navy, "raising the upper rope grade updates an already-worn chest rope (4 navy)")
	_pick_wear("upper", 1)
	synced_chest = cosmetic.binding_at(cosmetic.chest_belt_slot())
	_check(synced_chest != null and synced_chest.is_chest_rope and int(synced_chest.level) == 3 and synced_chest.advanced and not synced_chest.navy, "lowering the upper rope grade updates an already-worn chest rope (3 advanced)")
	_clear_body(cosmetic)
	_pick_wear("upper", 16)
	_pick_wear("chest", 3)
	var chest_saved_sig := _sig(cosmetic)
	_save_state()
	_clear_body(cosmetic)
	_check(_load_state() and _sig(cosmetic) == chest_saved_sig, "cfg round-trip restores the upper rope and its follow-upper chest rope")
	_clear_body(cosmetic)
	var old_chest_state := {"picks": {"chest": 5, "upper": 0}, "worn": {"upper": 0, "chest": 5}, "eggs": []}
	var old_chest_item = null
	var old_chest_restored := _restore_snapshot(cosmetic, old_chest_state)
	if cosmetic.upper_rope != null:
		old_chest_item = cosmetic.binding_at(cosmetic.chest_belt_slot())
	_check(old_chest_restored and old_chest_item != null and old_chest_item.is_chest_rope and rows["chest"]["picker"].selected == 3, "old chest-rope slot indices (4/5) migrate to the follow-upper option")
	_clear_body(cosmetic)
	_check(not _wear_option(rows["chest"]["spec"], chest_opts[3], cosmetic) and cosmetic.binding_at(cosmetic.chest_belt_slot()) == null, "chest rope still requires an upper rope")
	_clear_body(cosmetic)
	_pick_wear("eggs", 0)
	_pick_wear("eggs", 1)
	var esites := []
	for sl in cosmetic.egg_slots(&""):
		esites.append(str(cosmetic.binding_at(sl).egg_site))
	esites.sort()
	_check(esites == ["anus_inner", "vagina_inner"], "stacking eggs: both placement choices land in the right sites")
	_clear_body(cosmetic)
	_pick_wear("suit", 0)
	_check(cosmetic.is_worn(Binding.SUIT_FRONT) and int(cosmetic.binding_at(Binding.SUIT_FRONT).kind) == int(Binding.Kind.LATEX_SUIT), "latex suit I option still wears on twin")
	_clear_body(cosmetic)
	_pick_wear("suit", 1)
	_check(cosmetic.is_worn(Binding.SUIT_FRONT) and int(cosmetic.binding_at(Binding.SUIT_FRONT).kind) == int(Binding.Kind.LATEX_SUIT_II), "latex suit II sealed option still wears on twin")

	# our 'release current layer' must never wipe the real body from pure mode
	_clear_body(cosmetic)
	_pick_wear("upper", 4)
	_pick_wear("eyes", 0)
	var real_keep_sig := _sig(actor.body)
	_select_category("all")
	_on_clear_all()
	_check(cosmetic._worn.is_empty() and actor.view_body() == actor.body, "pure 解除当前层 clears the twin only")
	_check(_sig(actor.body) == real_keep_sig and actor.body.is_worn(&"mouth") and actor.body.is_worn(&"neck"), "pure 解除当前层 leaves real gameplay restraints untouched")

	# ---- real mode: our full catalog works on the real body too -------------
	var twin_before_real := _sig(cosmetic)
	var real_before_real := _sig(actor.body)
	_set_mode(MODE_REAL)
	_check(mode == MODE_REAL and uses_real_body() and actor.body.cosmetic_block_source == null and actor.view_body() == actor.body, "switching to real mode clears the slot shield and shows the real body")
	_check(_sig(cosmetic) == twin_before_real and _sig(actor.body) == real_before_real, "switching workshop layer alone changes neither body")
	_pick_wear("eyes", 0)
	_check(actor.body.is_worn(&"eyes") and _sig(cosmetic) == twin_before_real, "real workshop eye mask writes the real body only")
	_pick_wear("mouth", 1)
	var rm = actor.body.binding_at(&"mouth")
	_check(rm != null and int(rm.kind) == int(Binding.Kind.BALL_GAG) and rm.dildo_gag, "real workshop writes our dildo ball gag option (kind 2, dildo)")
	# all 18 upper options map back correctly on the real body
	var upper_all_ok := true
	for i in up_opts.size():
		_clear_body(actor.body)
		_pick_wear("upper", i)
		if actor.body.upper_rope == null or _worn_option_index("upper", up_spec, actor.body) != i:
			upper_all_ok = false
			_st("  upper real mismatch i=%d got=%d sig=%s" % [i, _worn_option_index("upper", up_spec, actor.body), _sig(actor.body)])
	_check(upper_all_ok, "all 18 upper options wear on the real body and map back to their index")
	_clear_body(actor.body)
	_clear_body(cosmetic)
	_test_interface_005()
	_test_garter_clear()
	_test_catalog_005()
	_test_k9_shield()
	_test_k9_workshop()
	_test_trainer_005()

	# ---- trainer (real-body only, reversible basics) -------------------------
	_select_tab("trainer")
	_check(_trainer_page.visible and not _workshop_page.visible, "trainer tab switch works")
	var p = actor
	p.speed = 64.0
	var speed_button: Button = trainer.buttons.speed
	var idle_style: Color = (speed_button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	_press("speed")
	_check(trainer.buttons.has_all(["reset","coins","empty","mark","drive"]) and not trainer.buttons.has("keys") and trainer.summary != null, "toolbar and extras built without hotkey toggle")
	_check(trainer.active.has("speed") and (speed_button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color != idle_style, "enabled speed is highlighted")
	_check(absf(float(p.speed) - 160.0) < 0.1, "speed x2.5 from original 64")
	_press("speed")
	_check(not trainer.active.has("speed") and (speed_button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == idle_style, "speed style returns to idle")
	_check(absf(float(p.speed) - 64.0) < 0.1, "speed off restores 64")
	var old_points = p.build.points
	var old_storage: int = p.mana_storage_capacity
	var pocket_count: int = p.inventory.pockets.size()
	_press("stats")
	_check(p.build.points == Vector3i(20, 20, 20) and p.strength >= 20 and p.dexterity >= 20, "20 points on all three axes")
	_check(p.mana_storage_capacity == old_storage and p.inventory.pockets.size() == pocket_count, "stats do not resize storage or pockets")
	_press("stats")
	_check(p.build.points == old_points, "restore original build points")
	_press("invisible")
	_check(float(p.invisible_left) >= 9999.0 and float(p.invisible_cooldown) == 0.0, "independent invisibility")
	_press("invisible")
	_check(float(p.invisible_left) == 0.0, "restore visibility")
	p.balance.added = 42.0
	_press("steady")
	_check(is_zero_approx(p.balance.added), "balance accumulation cleared")
	_press("fall")
	_check(not trainer.active.has("steady") and p.posture != p.Posture.STANDING, "immediate fall cancels steady")
	_press("steady")
	_check(not trainer.active.has("fall") and trainer.active.has("steady"), "steady has no pending fall")
	_press("steady")
	_press("stamina")
	_press("exhaust")
	_check(p.stamina == 0 and p.exhausted and not trainer.active.has("stamina"), "exhaust cancels infinite stamina")
	_press("stamina")
	_check(p.stamina == p.stamina_limit and not p.exhausted and not trainer.active.has("exhaust"), "infinite stamina reverses exhaustion")
	_press("stamina")
	p.being_escorted = true
	p.restraint_moving = true
	p.restraint_controls = true
	_press("release")
	_check(not p.being_escorted and not p.restraint_moving and not p.restraint_controls, "release escort clears flags")
	_press("release")
	_press("immobile")
	_check(p.restraint_controls, "input lock enabled")
	p.restraint_moving = true
	_press("immobile")
	_check(not p.restraint_controls and not p.restraint_moving, "input lock clears both flags on release")
	var mark_before: float = p.pleasure.mark_left
	_press("mark")
	_check(p.pleasure.mark_left >= 599.0, "mark applied for 600 seconds")
	_press("mark")
	_check(is_equal_approx(p.pleasure.mark_left, mark_before), "mark off restores duration")
	_press("drive")
	_check(p.overdrive_left >= 59.0, "overdrive starts")
	_press("drive")
	_check(p.overdrive_left == 0.0, "overdrive off clears timer")
	_test_coins()
	_press("reset")
	_check(trainer.active.is_empty(), "all switches stopped")

	# ---- old v3 cosmetic configs migrate in place ----------------------------
	# v3 mode 0/1 = appearance rules -> our slot-level pure mode; v3 mode 2 = real.
	_select_tab("workshop")
	_clear_body(cosmetic); _clear_body(actor.body)
	var old_picks := {}
	for key in rows:
		old_picks[key] = rows[key]["picker"].selected
	old_picks["upper"] = 16
	old_picks["eyes"] = 0
	var old_worn := {"upper": 16, "eyes": 0}
	var c3 := ConfigFile.new()
	c3.set_value("cosmetic", "version", 3)
	c3.set_value("cosmetic", "mode", 0)
	c3.set_value("cosmetic", "picks", old_picks)
	c3.set_value("cosmetic", "worn", old_worn)
	c3.set_value("cosmetic", "eggs", [])
	_check(c3.save(STATE_PATH) == OK, "wrote a model v3 appearance config")
	_state_loaded = false
	var ok_v3 := _load_state()
	_state_loaded = true
	_apply_mode_effects()
	_select_mode_control()
	var v3up = cosmetic.upper_rope
	_check(ok_v3 and mode == MODE_PURE and mode_picker.selected == 1 and cosmetic.is_worn(&"eyes") and v3up != null and int(v3up.front) == int(Upper.Front.JAPANESE) and int(v3up.back) == int(Upper.Back.PRAYER) and int(v3up.grade) == 3, "v3 appearance config (mode 0) migrates to pure slot-blocking mode and restores its upper+eyes look")
	_check(actor.body.cosmetic_block_source == cosmetic and not uses_real_body() and actor.view_body() == cosmetic, "migrated pure mode activates the per-slot shield and shows the twin")
	_check(actor.body._worn.is_empty(), "v3 appearance config load does not copy its look to the real body")
	var v3_sig := _sig(cosmetic)
	c3.set_value("cosmetic", "mode", 2)
	c3.set_value("cosmetic", "picks", old_picks)
	c3.save(STATE_PATH)
	_clear_body(cosmetic); _clear_body(actor.body)
	_state_loaded = false
	var ok_v3r := _load_state()
	_state_loaded = true
	_apply_mode_effects()
	_select_mode_control()
	_check(ok_v3r and mode == MODE_REAL and mode_picker.selected == 0 and uses_real_body(), "v3 real config (mode 2) stays real workshop mode")
	_check(_sig(cosmetic) == v3_sig and actor.view_body() == actor.body and actor.body.cosmetic_block_source == null, "migrated real mode rebuilds the hidden twin but installs no slot shield")

	_test_encounter()
	Options.k9_enabled = k9_setting_before
	_apply_filter()
	_st("SUMMARY pass=%d fail=%d" % [_st_pass, _st_fail])
	_clear_body(actor.body)
	_clear_body(cosmetic)
	get_tree().paused = false
	await get_tree().process_frame
	get_tree().quit(int(_st_fail != 0))

func _test_catalog_005() -> void:
	var initial_shock := Options.shock_collar_enabled
	Options.shock_collar_enabled = true
	_select_category("body")
	var represented := {}
	for row in rows.values():
		for option in row.spec.options:
			if option.has("kind"): represented[option.kind] = true
	# Special rows use placement/grade rather than a kind. The other four
	# pieces are installed with their parent and have no independent slot.
	for kind in [Binding.Kind.UPPER_ROPE, Binding.Kind.VIBRATION_EGG, Binding.Kind.SHOULDER_STRAP,
			Binding.Kind.REINFORCEMENT_BELT, Binding.Kind.JACKET_BAND, Binding.Kind.PLUG_CORE]:
		represented[kind] = true
	for kind in Binding.Kind.values():
		_check(represented.has(kind),"catalog " + Binding.Kind.find_key(kind))
	for kind in [Binding.Kind.HARNESS_BIT, Binding.Kind.HARNESS_OPENER, Binding.Kind.HARNESS_PLUG, Binding.Kind.SHOCK_COLLAR, Binding.Kind.CLASSIC_INSERT]:
		var key := "neck" if kind == Binding.Kind.SHOCK_COLLAR else ("insert" if kind == Binding.Kind.CLASSIC_INSERT else "mouth")
		var row: Dictionary = rows[key]
		var label: String = Binding.Traits.row(kind).name
		var index: int = row.spec.options.find_custom(func(opt): return opt.kind == kind)
		_search_edit.text = label
		_select_category(_row_category(key))
		_check(index >= 0 and row.line.visible, "filter " + label)
		if index < 0: continue
		for layer in [MODE_REAL,MODE_PURE]:
			_clear_body(cosmetic)
			_clear_body(actor.body)
			_set_mode(layer)
			var target = _target_body()
			var slot: StringName = row.spec.slot
			_pick_wear(key,index)
			_check(target.is_worn(slot) and target.binding_at(slot).kind == kind, "wear %d "%layer + label)
			_save_preset(3)
			_on_remove(key)
			_check(not target.is_worn(slot), "remove " + label)
			_load_preset(3)
			_check(target.is_worn(slot) and target.binding_at(slot).kind == kind, "preset " + label)
			var layer_state := _snapshot_state(target)
			_clear_body(target)
			_check(_restore_snapshot(target,layer_state) and target.is_worn(slot) and target.binding_at(slot).kind == kind, "snapshot %d "%layer + label)
			if layer == MODE_PURE:
				_save_state()
				_clear_body(target)
				_check(_load_state() and target.is_worn(slot) and target.binding_at(slot).kind == kind, "state " + label)
		if key == "neck":
			var option: Dictionary = row.spec.options[index]
			var snap := _snapshot_state(cosmetic)
			Options.shock_collar_enabled = false
			_apply_filter()
			_check(not row.line.visible and row.picker.item_count == index, "disabled shock collar hidden")
			_restore_snapshot(cosmetic,snap)
			_check(not cosmetic.is_worn(&"neck") and not _wear_option(row.spec,option,cosmetic) and not _wear_option(row.spec,option,actor.body), "disabled shock collar cannot be restored or equipped")
	_clear_body(cosmetic)
	_clear_body(actor.body)
	Options.shock_collar_enabled = initial_shock
	_search_edit.text = ""
	_select_category("all")
	_set_mode(MODE_REAL)
	_delete_preset(3)


func _test_interface_005() -> void:
	var stage = actor.get_parent()
	var panel = stage.get_node("Overlay/Location/CommandPanel")
	var bar = panel.spells
	var old_layout := Options.swapped_ui
	var old_opacity := Options.hud_opacity
	var old_fold: bool = panel.Playfield.folded
	var old_magic: int = actor.magic_proficiency
	for rank in [4,5,10,0,5]:
		actor.magic_proficiency = rank
		_check(actor.inventory.pockets.size() == 8 and panel.bag.pocket_row.visible == (rank >= 5) and panel.bag.upper_pocket_row.visible == (rank >= 5), "eight pockets threshold %d" % rank)
	_check([actor.Inventory.pocket_capacity(0),actor.Inventory.pocket_capacity(5),actor.Inventory.pocket_capacity(10)] == [2,3,4],"official departure limits")
	actor.magic_proficiency = old_magic
	_check(Options.store_option("ui","swapped",true) and Options._saved_layout(),"swapped persisted")
	Options.hud_opacity = Vector2i(25,75)
	panel.apply_opacity(Options.hud_opacity)
	panel._fold_panel(false)
	_check(bar.actions.modulate.a == .75 and panel.anatomy.modulate.a == .25 and panel.portrait_zoom.modulate.a == .75, "swapped opacity follows screen position")
	Options.hud_opacity = Vector2i(0,50)
	panel.apply_opacity(Options.hud_opacity)
	_check(bar.actions.modulate.a == .5 and panel.anatomy.modulate.a == 0 and panel.portrait_zoom.modulate.a == .5, "swapped opacity live preview")
	_check(panel.anatomy.get_parent() == panel and panel.worn_grid.horizontal and bar.actions.position.x >= panel.size.x-292 and not bar.actions.get_global_rect().intersects(panel.anatomy.get_global_rect()),"swapped spells and worn grid")
	_check(bar._columns == (1 if bar.buttons.size() <= 5 else 2) and bar._span_last == (bar.buttons.size()>5 and bar.buttons.size()%2==1),"skill grid columns and span")
	panel._fold_panel(true)
	_check(not panel.worn_grid.horizontal and bar.actions.position.y > panel.size.y*.5,"fold returns spells to bottom")
	_check(bar.actions.modulate.a == 0 and panel.anatomy.modulate.a == .5 and panel.portrait_zoom.modulate.a == .5, "fold restores opacity groups")
	Options.hud_opacity = old_opacity
	panel.apply_opacity(old_opacity)
	Options.store_option("ui","swapped",old_layout)
	panel._fold_panel(old_fold)
	panel._open_portrait_view()
	panel._zoom_big_portrait(5)
	_check(panel.portrait_view.visible and is_equal_approx(panel.big_zoom,2.8),"portrait zoom limit")
	panel._rotate_big_portrait()
	_check(not is_zero_approx(panel.portrait_big.rotation_degrees),"independent portrait rotation")
	panel._close_portrait_view()
	var menu = preload("res://factory/talent_menu.gd").new()
	add_child(menu)
	menu._open_order()
	_check(menu.order_tiles.size() == bar.buttons.size() and menu.order_button.text == "技能栏顺序","order page matches loadout")
	var first = bar.actions.get_child(0)
	var second = bar.actions.get_child(1)
	menu._swap_bar(menu.order_tiles[0],menu.order_tiles[1])
	bar._restore_order()
	_check(bar.actions.get_child(0) == second,"talent drag reflected in HUD")
	bar._swap_slots(second,first)
	_check(menu._bar_spells_in_order()[0].id == bar.buttons.find_key(first).id,"HUD drag reflected in talent order")
	menu.queue_free()
	var origin: Vector2 = actor.global_position
	var device := preload("res://factory/line_traps.gd").Device.new()
	device.strip = Rect2(origin+Vector2.RIGHT*2,Vector2.RIGHT*50)
	stage.lines.devices.append(device)
	for kind in [0,1]:
		device.kind = kind
		var target = stage._nearest_aim_target(origin,5)
		_check(target != null and target.line == device and target.point == device.strip.position, "visible endpoint kind %d" % kind)
		device.cooldown = 1
		target = stage._nearest_aim_target(origin,5)
		_check(target == null or target.line != device,"skip cooldown")
		device.cooldown = 0
		device.spent = true
		target = stage._nearest_aim_target(origin,5)
		_check(target == null or target.line != device,"skip dismantled")
		device.spent = false
	stage.lines.devices.erase(device)
