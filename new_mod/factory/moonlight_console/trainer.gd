extends Node
# 风灵月影式修改器（移植自巧琳的 gfactory_online04，适配 0.03-fix4 单机）：
# 31 项 · 保持型/单次型 · 热键提示位 · 互斥组自动处理。只改运行时数值，关掉可复原。
# 附加：淫纹状态、抽奖币（每次 +100 / 清空）、无限火力（均只作用于本机真实身体/存档）。

const K9Plus := preload("res://mods/k9/plus.gd")
const Progress := preload("res://player/escape_progress.gd")
const ROWS := [
	{"n": "无限体力", "k": "KP1", "hold": true, "g": ""},
	{"n": "无限魔力", "k": "KP2", "hold": true, "g": ""},
	{"n": "储存回满", "k": "KP3", "hold": true, "g": ""},
	{"n": "属性拉满", "k": "KP4", "hold": true, "g": ""},
	{"n": "移动加速×2.5", "k": "KP5", "hold": true, "g": ""},
	{"n": "隐身", "k": "KP6", "hold": true, "g": ""},
	{"n": "巡逻暂停", "k": "KP7", "hold": true, "g": ""},
	{"n": "法术无冷却", "k": "KP8", "hold": true, "g": ""},
	{"n": "快感清零", "k": "KP9", "hold": true, "g": ""},
	{"n": "不会摔倒", "k": "KP0", "hold": true, "g": "movement"},
	{"n": "拘束自动脱落", "k": "KP+", "hold": true, "g": "bind"},
	{"n": "强制取下拘束", "k": "KP-", "hold": true, "g": "bind"},
	{"n": "警戒清零锁定", "k": "KP*", "hold": true, "g": "alert"},
	{"n": "敌人失能", "k": "KP/", "hold": true, "g": ""},
	{"n": "秒开所有门柜", "k": "KP.", "hold": true, "g": ""},
	{"n": "补门禁卡", "k": "KP回车", "hold": false, "g": ""},
	{"n": "解除押送", "k": "Insert", "hold": true, "g": "movement"},
	{"n": "传送出口", "k": "Home", "hold": false, "g": ""},
	{"n": "传送箱柜", "k": "End", "hold": false, "g": ""},
	{"n": "一秒脱缚（极低耐久）", "k": "PgUp", "hold": true, "g": "durability"},
	{"n": "立即力竭", "k": "PgDn", "hold": false, "g": ""},
	{"n": "快感拉满", "k": "`", "hold": false, "g": ""},
	{"n": "立刻摔倒", "k": "F12", "hold": false, "g": ""},
	{"n": "警戒拉满", "k": "[", "hold": true, "g": "alert"},
	{"n": "全图警报", "k": "]", "hold": false, "g": "alert"},
	{"n": "强制收押", "k": "\\", "hold": false, "g": ""},
	{"n": "引来拘束盒", "k": "=", "hold": false, "g": ""},
	{"n": "加固全身拘束", "k": ",", "hold": true, "g": "bind"},
	{"n": "拘束全部上锁", "k": ".", "hold": true, "g": "bind"},
	{"n": "锁住行动", "k": ";", "hold": true, "g": "movement"},
	{"n": "耐久拉满", "k": "'", "hold": true, "g": "durability"},
]

const GROUPS := {
	"bind": [10, 11, 27, 28],
	"durability": [19, 30],
	"movement": [29, 9, 16],
	"alert": [12, 23, 24],
}

var api
var util
var ON: Array = []
var CB: Array = []
var ROW_UI: Array = []
var EXTRA_UI: Dictionary = {}
var SV: Dictionary = {}
var _paused_nodes := {}
var _durability_before := {}
var hotkeys := false
var note := ""
var msg := "待机"
var tick_a := 0.0
var stat_a := 0.0
var _page: VBoxContainer
var _rows_grid: GridContainer
var _extras_grid: GridContainer
var btn_hot: Button
var lab_state: Label = null
var lab_msg: Label = null
var box_hot: CheckBox = null

const MARK_SECONDS := 600.0
const MARK_MULTIPLIER := 1.5
const COINS_STEP := 100
const OVERDRIVE_SECONDS := 60.0
var on_mark := false
var mark_orig := 0.0
var mark_recorded := false
var coins_writes := 0
var box_mark: CheckButton = null
var box_overdrive: CheckButton = null
var lab_mark: Label = null
var lab_coins: Label = null
var lab_overdrive: Label = null
var on_overdrive := false

func setup(a, u) -> void:
	api = a
	util = u
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in ROWS.size():
		ON.append(false)

func attach(page: VBoxContainer) -> void:
	CB.clear()
	ROW_UI.clear()
	EXTRA_UI.clear()
	_page = page
	page.add_theme_constant_override("separation", 8)

	# Hidden legacy controls: the visible UI uses cards/buttons, but keep these
	# instances in sync so old diagnostics and hotkey helpers stay compatible.
	box_hot = CheckBox.new()
	box_hot.visible = false
	box_hot.set_pressed_no_signal(hotkeys)
	page.add_child(box_hot)
	box_mark = CheckButton.new()
	box_mark.visible = false
	page.add_child(box_mark)
	box_overdrive = CheckButton.new()
	box_overdrive.visible = false
	page.add_child(box_overdrive)

	# ---------------- top action bar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	page.add_child(bar)
	bar.add_child(_btn("全部关闭", func(): _all(false), 108, 38, "pill"))
	bar.add_child(_btn("正向预设（前 20 项）", func(): _preset(20), 188, 38, "pill"))
	btn_hot = _btn("热键：关", _toggle_hotkeys, 100, 38, "pill")
	btn_hot.tooltip_text = "启用数字键盘 / 符号键那套热键（默认关闭，避免和游戏按键抢）"
	bar.add_child(btn_hot)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var tip := Label.new()
	tip.text = "只改当前存档里的本机真实身体"
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color("#938caf"))
	tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(tip)

	# ---------------- state / recent message card
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", api.make_box(Color("#17182f"), Color("#3b355c"), 11, 14, 8))
	page.add_child(info)
	var info_box := VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 2)
	info.add_child(info_box)
	lab_state = Label.new()
	lab_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab_state.add_theme_font_size_override("font_size", 15)
	lab_state.add_theme_color_override("font_color", Color("#dad4ef"))
	info_box.add_child(lab_state)
	lab_msg = Label.new()
	lab_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab_msg.add_theme_font_size_override("font_size", 14)
	lab_msg.add_theme_color_override("font_color", Color("#ffd88a"))
	info_box.add_child(lab_msg)

	# ---------------- scrollable contents: extras then the 31-row card grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.scroll_deadzone = 8
	page.add_child(scroll)
	_style_scroll(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 10)
	content.add_child(eh)
	var et := Label.new()
	et.text = "本地附加"
	et.add_theme_font_size_override("font_size", 19)
	et.add_theme_color_override("font_color", Color("#ffd88a"))
	eh.add_child(et)
	var es := Label.new()
	es.text = "真实身体 · 开关保持 / 可还原"
	es.add_theme_font_size_override("font_size", 14)
	es.add_theme_color_override("font_color", Color("#938caf"))
	es.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(es)

	_extras_grid = GridContainer.new()
	_extras_grid.columns = 3
	_extras_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_extras_grid.add_theme_constant_override("h_separation", 12)
	_extras_grid.add_theme_constant_override("v_separation", 10)
	content.add_child(_extras_grid)
	lab_mark = Label.new()
	_build_extra_card("mark", "淫纹状态", func(): _set_mark(not on_mark), lab_mark)
	lab_coins = Label.new()
	_build_coin_card("coins", "抽奖币", lab_coins)
	lab_overdrive = Label.new()
	_build_extra_card("overdrive", "无限火力", func(): _set_overdrive(not on_overdrive), lab_overdrive)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 10)
	content.add_child(rh)
	var rt := Label.new()
	rt.text = "✦ 修改器 · 31 项"
	rt.add_theme_font_size_override("font_size", 19)
	rt.add_theme_color_override("font_color", Color("#ffd88a"))
	rh.add_child(rt)
	var rs := Label.new()
	rs.text = "保持型每 0.2 秒维持 · 单次型只触发一次 · 同组互斥项自动关闭"
	rs.add_theme_font_size_override("font_size", 14)
	rs.add_theme_color_override("font_color", Color("#938caf"))
	rs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(rs)

	_rows_grid = GridContainer.new()
	_rows_grid.columns = 2
	_rows_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_grid.add_theme_constant_override("h_separation", 12)
	_rows_grid.add_theme_constant_override("v_separation", 8)
	content.add_child(_rows_grid)
	for i in ROWS.size():
		_add_row_card(i)

	page.resized.connect(_on_page_resized)
	_on_page_resized.call_deferred()
	_refresh()
	util.log("[修改器页] attach 完成 rows=" + str(ROWS.size()) + " page_children=" + str(page.get_child_count()))

func _btn(text: String, cb: Callable, w := 0, h := 0, variant := "pill") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h if h > 0 else 36)
	b.add_theme_font_size_override("font_size", 15)
	api.style_button(b, variant)
	b.pressed.connect(cb)
	return b

func _group_cn(group_key: String) -> String:
	match group_key:
		"bind": return "拘束"
		"durability": return "耐久"
		"movement": return "行动"
		"alert": return "警戒"
	return group_key

func _style_scroll(scroll: ScrollContainer) -> void:
	var vsb: VScrollBar = scroll.get_v_scroll_bar()
	vsb.custom_minimum_size.x = 10
	vsb.add_theme_stylebox_override("scroll", api.make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 2, 0))
	vsb.add_theme_stylebox_override("scroll_focus", api.make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 2, 0))
	vsb.add_theme_stylebox_override("grabber", api.make_box(Color("#54437f"), Color("#54437f"), 4, 2, 0))
	vsb.add_theme_stylebox_override("grabber_highlight", api.make_box(Color("#8268c0"), Color("#8268c0"), 4, 2, 0))
	vsb.add_theme_stylebox_override("grabber_pressed", api.make_box(Color("#a78ae9"), Color("#a78ae9"), 4, 2, 0))

func _on_page_resized() -> void:
	if _page == null or not is_instance_valid(_page):
		return
	var w: float = _page.size.x
	if _rows_grid != null and is_instance_valid(_rows_grid):
		_rows_grid.columns = 2 if w >= 780.0 else 1
	if _extras_grid != null and is_instance_valid(_extras_grid):
		_extras_grid.columns = 3 if w >= 940.0 else 1

func _toggle_hotkeys() -> void:
	hotkeys = not hotkeys
	if box_hot != null and is_instance_valid(box_hot):
		box_hot.set_pressed_no_signal(hotkeys)
	note = ""
	msg = "热键：%s" % ("开启（数字键盘 / 符号键）" if hotkeys else "关闭")
	util.log("[修改器] " + msg)
	_refresh()

func _build_extra_card(key: String, title: String, cb: Callable, desc: Label) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", api.make_box(Color("#191a32"), Color("#3d3761"), 11, 13, 8))
	_extras_grid.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	var dot := Label.new()
	dot.text = "○"
	dot.custom_minimum_size.x = 18
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_font_size_override("font_size", 18)
	dot.add_theme_color_override("font_color", Color("#7b76a1"))
	top.add_child(dot)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 17)
	title_label.add_theme_color_override("font_color", Color("#f2edff"))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title_label)
	var action := Button.new()
	action.text = "开启"
	action.custom_minimum_size = Vector2(70, 34)
	action.add_theme_font_size_override("font_size", 14)
	api.style_button(action, "soft")
	action.pressed.connect(cb)
	top.add_child(action)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color("#b6afd2"))
	desc.custom_minimum_size.y = 36
	box.add_child(desc)
	EXTRA_UI[key] = {"card": card, "dot": dot, "action": action, "on": null}

func _build_coin_card(key: String, title: String, desc: Label) -> void:
	# 抽奖币（魔法币）：单次动作卡 —— 每次 +100 / 清空为 0（不再是“开启锁定 99999”的开关）。
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", api.make_box(Color("#191a32"), Color("#3d3761"), 11, 13, 8))
	_extras_grid.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	box.add_child(top)
	var dot := Label.new()
	dot.text = "○"
	dot.custom_minimum_size.x = 18
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_font_size_override("font_size", 18)
	dot.add_theme_color_override("font_color", Color("#ffd88a"))
	top.add_child(dot)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 17)
	title_label.add_theme_color_override("font_color", Color("#f2edff"))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title_label)
	var add_btn := Button.new()
	add_btn.text = "+%d" % COINS_STEP
	add_btn.custom_minimum_size = Vector2(66, 34)
	add_btn.add_theme_font_size_override("font_size", 14)
	add_btn.tooltip_text = "每次点击 +%d 抽奖币（魔法币），档案页与存档同步" % COINS_STEP
	api.style_button(add_btn, "soft")
	add_btn.pressed.connect(func(): _coins_change(COINS_STEP, false))
	top.add_child(add_btn)
	var clear_btn := Button.new()
	clear_btn.text = "清空"
	clear_btn.custom_minimum_size = Vector2(58, 34)
	clear_btn.add_theme_font_size_override("font_size", 14)
	clear_btn.tooltip_text = "把抽奖币（魔法币）清空为 0，档案页与存档同步"
	api.style_button(clear_btn, "soft")
	clear_btn.pressed.connect(func(): _coins_change(0, true))
	top.add_child(clear_btn)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color("#b6afd2"))
	desc.custom_minimum_size.y = 36
	box.add_child(desc)
	EXTRA_UI[key] = {"card": card, "dot": dot, "action": add_btn, "clear": clear_btn, "on": null}

func _add_row_card(i: int) -> void:
	var idx: int = i
	var hold: bool = bool(ROWS[i].get("hold", true))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 60)
	card.add_theme_stylebox_override("panel", api.make_box(Color("#191a32"), Color("#3d3761"), 11, 13, 7))
	_rows_grid.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	card.add_child(row)
	var dot := Label.new()
	dot.text = "○"
	dot.custom_minimum_size.x = 18
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_font_size_override("font_size", 18)
	dot.add_theme_color_override("font_color", Color("#7b76a1"))
	row.add_child(dot)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	var title_label := Label.new()
	title_label.text = String(ROWS[i]["n"])
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_font_size_override("font_size", 17)
	title_label.add_theme_color_override("font_color", Color("#f2edff"))
	texts.add_child(title_label)
	var gcn := _group_cn(str(ROWS[i].get("g", "")))
	var meta_text := "%s · %s%s" % [str(ROWS[i]["k"]), "保持" if hold else "单次",
		(" · 互斥:" + gcn) if gcn != "" else ""]
	var meta := Label.new()
	meta.text = meta_text
	meta.add_theme_font_size_override("font_size", 13)
	meta.add_theme_color_override("font_color", Color("#938caf"))
	texts.add_child(meta)
	var action := Button.new()
	action.text = "开启" if hold else "触发"
	action.custom_minimum_size = Vector2(78, 38)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action.add_theme_font_size_override("font_size", 15)
	api.style_button(action, "soft")
	action.pressed.connect(func(): _set_row(idx, not ON[idx]))
	row.add_child(action)
	ROW_UI.append({"card": card, "dot": dot, "action": action, "on": null, "hold": hold})
	var cb := CheckButton.new()
	cb.visible = false
	cb.set_pressed_no_signal(ON[i])
	cb.toggled.connect(func(v): _set_row(idx, v))
	card.add_child(cb)
	CB.append(cb)

func _sync_trainer_ui() -> void:
	for i in ROW_UI.size():
		var ui: Dictionary = ROW_UI[i]
		var on: bool = bool(ON[i])
		if ui.get("on") == on:
			continue
		ui["on"] = on
		var card: PanelContainer = ui["card"]
		card.add_theme_stylebox_override("panel", api.make_box(
			Color("#21192f") if on else Color("#191a32"),
			Color("#b85b8e") if on else Color("#3d3761"), 11, 13, 7))
		var dot: Label = ui["dot"]
		dot.text = "●" if on else "○"
		dot.add_theme_color_override("font_color", Color("#72e6bf") if on else Color("#7b76a1"))
		var btn: Button = ui["action"]
		var hold: bool = bool(ui["hold"])
		btn.text = ("关闭" if hold else "已触发") if on else ("开启" if hold else "触发")
		btn.tooltip_text = ("再次点击复位；单次效果不会撤销" if on and not hold else "")
		api.style_button(btn, "pink_outline" if on else "soft")
	_sync_extra_ui()

func _sync_extra_ui() -> void:
	_sync_one_extra("mark", on_mark)
	_sync_one_extra("overdrive", on_overdrive)

func _sync_one_extra(key: String, on: bool) -> void:
	if not EXTRA_UI.has(key):
		return
	var ui: Dictionary = EXTRA_UI[key]
	if ui.get("on") == on:
		return
	ui["on"] = on
	var card: PanelContainer = ui["card"]
	card.add_theme_stylebox_override("panel", api.make_box(
		Color("#21192f") if on else Color("#191a32"),
		Color("#b85b8e") if on else Color("#3d3761"), 11, 13, 8))
	var dot: Label = ui["dot"]
	dot.text = "●" if on else "○"
	dot.add_theme_color_override("font_color", Color("#72e6bf") if on else Color("#7b76a1"))
	var btn: Button = ui["action"]
	btn.text = "关闭" if on else "开启"
	api.style_button(btn, "pink_outline" if on else "soft")

# ---------------- 本地附加：淫纹 / 抽奖币（+100 / 清空） ----------------

func _pleasure():
	var p = _pl()
	if p == null:
		return null
	var ple = p.get("pleasure")
	return ple if ple != null and is_instance_valid(ple) else null

func _mark_float() -> float:
	var ple = _pleasure()
	if ple == null:
		return 0.0
	var v = ple.get("mark_left")
	if v is float or v is int:
		var f := float(v)
		return f if is_finite(f) else 0.0
	return 0.0

func _apply_mark_now(ple) -> void:
	if ple == null or not is_instance_valid(ple):
		return
	if ple.has_method("apply_mark"):
		ple.call("apply_mark", MARK_SECONDS)
	else:
		ple.set("mark_left", maxf(_mark_float(), MARK_SECONDS))

func _set_mark(pressed: bool) -> void:
	if on_mark == pressed:
		return
	on_mark = pressed
	var ple = _pleasure()
	if pressed:
		if ple != null:
			if not mark_recorded:
				mark_orig = _mark_float()
				mark_recorded = true
			_apply_mark_now(ple)
			msg = "淫纹：已主动上（%d 秒，快感增量 ×%.1f）" % [int(MARK_SECONDS), MARK_MULTIPLIER]
		else:
			msg = "淫纹：已开启，进入关卡后自动上"
	else:
		if ple != null and mark_recorded:
			ple.set("mark_left", mark_orig)
			if ple.has_signal("changed"):
				ple.emit_signal("changed")
		mark_recorded = false
		msg = "淫纹：已关闭（已还原原值）"
	util.log("[修改器] " + msg)
	_refresh()

func _run_progress():
	# 关卡内的那份存档：player.build.progress（开局时从磁盘读入；撤离结算 / 仓库存取都用它写盘）。
	# 只改存档文件不改它的话，下一次 _persist 会用内存里的旧值把 coins 覆盖回去。
	var p = _pl()
	if p == null:
		return null
	var b = p.get("build")
	if b == null or not is_instance_valid(b):
		return null
	var pr = b.get("progress")
	if pr != null and is_instance_valid(pr) and (pr.get("archive") is Dictionary):
		return pr
	return null

func _profile_slot(pr) -> int:
	var id = pr.get("slot")
	return int(id) if id is int else int(bool(pr.get("preset")))

func _live_slot() -> int:
	var pr = _run_progress()
	return _profile_slot(pr) if pr != null else Progress.active_slot

const Slots := preload("res://factory/save_slots.gd")

func _coins_cfg_path(slot: int = 0) -> String:
	var game: Progress.Session = Progress.Session.for_origin(slot)
	if game: return Slots.path(game.number) if game.number else ""
	return Progress.profile_path(Progress.storage_path, slot)

func _live_get_coins() -> int:
	var pr = _run_progress()
	return pr.archive.coins if pr else -1

func _read_cfg_coins(path: String) -> int:
	var game: Progress.Session = Progress.Session.for_origin(_live_slot())
	if game:
		if not game.number or path != Slots.path(game.number): return -1
		var record := Slots.read(game.number)
		return record.get("data",{}).get("profile",{}).get("progress",{}).get("escape",{}).get("archive",{}).get("coins",-1)
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK: return -1
	return cfg.get_value("escape","archive",{}).get("coins",-1)

func _coins_change(step: int, clear: bool) -> void:
	var pr: Progress = _run_progress()
	if not pr: return
	var game: Progress.Session = Progress.Session.for_origin(pr.slot)
	var before: int = pr.archive.coins
	var amount := 0 if clear else before + step
	var old := pr.archive
	var files := game.files if game else {}
	var ok := pr.workshop_coins(amount)
	if ok and game and game.number:
		ok = Slots.store_workshop_coins(game, old)
		if not ok:
			game.files = files
			pr.archive = old
			pr._ledger.remember(before)
	if ok:
		if not game or game.number: coins_writes += 1
		msg = "抽奖币 %d → %d · %s" % [before,amount,Progress.active_name()]
		if game and not game.number: msg += "（随首次存档保存）"
	else:
		msg = "存档已变化或不可写，请先保存后再试"
	util.log("[修改器] " + msg)
	_refresh()

# ---------------- 本地附加：无限火力（跳蛋/乳环等震动玩具） ----------------
# 0.4 原版 player.start_overdrive(seconds) 会把 overdrive_left 设为 seconds、
# 充满所有 motor 电量并对 _active_motors 里每个 motor 调 set_overdrive(true)。
# 高档、无限电量、期间无法遥控；overdrive_left 随帧递减，到期自动关。
# 开关期间我们持续补满 overdrive_left 以保持常驻；关闭则清零并逐 motor 解除。

func _overdrive_left() -> float:
	var p = _pl()
	if p == null:
		return 0.0
	var v = p.get("overdrive_left")
	if v is float or v is int:
		var f := float(v)
		return f if is_finite(f) else 0.0
	return 0.0

func _start_overdrive_now(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	if p.has_method("start_overdrive"):
		p.call("start_overdrive", OVERDRIVE_SECONDS)
	else:
		p.set("overdrive_left", maxf(_overdrive_left(), OVERDRIVE_SECONDS))
		var am = p.get("_active_motors")
		if am is Dictionary:
			for slot in am.keys():
				var m = am[slot]
				if m != null and is_instance_valid(m) and m.has_method("set_overdrive"):
					m.call("set_overdrive", true)

func _stop_overdrive_now(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	p.set("overdrive_left", 0.0)
	var am = p.get("_active_motors")
	var ch = p.get("motor_channels")
	if am is Dictionary:
		for slot in am.keys():
			var m = am[slot]
			if m != null and is_instance_valid(m) and m.has_method("set_overdrive"):
				m.call("set_overdrive", false)
			if ch is Dictionary and ch.has(slot):
				var c = ch[slot]
				if c != null and is_instance_valid(c) and c.has_method("stop"):
					c.call("stop")

func _set_overdrive(pressed: bool) -> void:
	if on_overdrive == pressed:
		return
	on_overdrive = pressed
	var p = _pl()
	if pressed:
		if p != null:
			_start_overdrive_now(p)
			var am = p.get("_active_motors")
			var n: int = int(am.size()) if am is Dictionary else 0
			msg = "无限火力：已开启（%d 个震动玩具·跳蛋/乳环常驻高档）" % n
		else:
			msg = "无限火力：已开启，进入关卡后自动上"
	else:
		_stop_overdrive_now(p)
		msg = "无限火力：已关闭（已还原原版震动）"
	util.log("[修改器] " + msg)
	_refresh()

func _tick_extra() -> void:
	if on_overdrive:
		var p = _pl()
		if p != null and _overdrive_left() < OVERDRIVE_SECONDS * 0.5:
			_start_overdrive_now(p)
			var am = p.get("_active_motors")
			var n: int = int(am.size()) if am is Dictionary else 0
			msg = "无限火力：保持中（%d 个震动玩具）" % n

	if on_mark:
		var ple = _pleasure()
		if ple != null:
			if not mark_recorded:
				mark_orig = _mark_float()
				mark_recorded = true
			if _mark_float() < MARK_SECONDS - 0.05:
				_apply_mark_now(ple)
# ---------------- 定位 ----------------

func _spath(node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var sc = node.get_script()
	if sc == null:
		return ""
	return str(sc.resource_path)

func _pl():
	return util.player()

func _bd():
	return util.real_body()

func _stage():
	return util.stage()

func _enc_list() -> Array:
	var out := []
	var root = get_tree().root if get_tree() != null else null
	if root == null:
		return out
	for node in root.find_children("*", "", true, false):
		var sp := _spath(node)
		if sp.ends_with("patrol_encounter.gd") or sp.ends_with("expedition_shift.gd"):
			out.append(node)
	return out

func _enc_call(method: String, args: Array) -> bool:
	for e in _enc_list():
		if e.has_method(method):
			e.callv(method, args)
			return true
	return false

func _patrols() -> Array:
	var out := []
	var root = get_tree().root if get_tree() != null else null
	if root == null:
		return out
	for node in root.find_children("*", "", true, false):
		if _spath(node) == "res://factory/patrol.gd":
			out.append(node)
	return out

func _nearest_patrol():
	var p = _pl()
	if p == null or not (p is Node2D):
		return null
	var best = null
	var bd := 1e18
	for u in _patrols():
		if u is Node2D:
			var d: float = (u as Node2D).global_position.distance_squared_to((p as Node2D).global_position)
			if d < bd:
				bd = d
				best = u
	return best

# ---------------- 开关 ----------------

func _set_row(i: int, v: bool) -> void:
	if i < 0 or i >= ON.size() or ON[i] == v:
		return
	ON[i] = v
	if i < CB.size() and CB[i] != null and is_instance_valid(CB[i]):
		CB[i].set_pressed_no_signal(v)
	if v:
		_grab(i)
		var off := []
		for j in _exclusive(i):
			if ON[j]:
				ON[j] = false
				if j < CB.size() and CB[j] != null and is_instance_valid(CB[j]):
					CB[j].set_pressed_no_signal(false)
				_restore(j)
				off.append(str(ROWS[j]["n"]))
		if not off.is_empty():
			note = "（已自动关闭互斥项：" + "、".join(off) + "）"
		_apply(i, true)
	else:
		_restore(i)
	_after(i)

func _after(i: int) -> void:
	msg = "%s %s" % [str(ROWS[i]["n"]), ("打开" if ON[i] else "关闭")]
	util.log("[修改器] " + msg + (" " + note if note != "" else ""))
	_refresh()

func _exclusive(i: int) -> Array:
	var out := []
	for g in GROUPS.values():
		if (g as Array).has(i):
			for j in g:
				if j != i:
					out.append(j)
	return out

func _group_of(i: int) -> String:
	for k in GROUPS.keys():
		if (GROUPS[k] as Array).has(i):
			return str(k)
	return ""

func _all(v: bool) -> void:
	for i in ROWS.size():
		if ON[i] == v:
			continue
		ON[i] = v
		if i < CB.size() and CB[i] != null and is_instance_valid(CB[i]):
			CB[i].set_pressed_no_signal(v)
		if v:
			_grab(i)
		else:
			_restore(i)
	if not v:
		if on_mark:
			_set_mark(false)
	msg = "全部" + ("打开" if v else "关闭")
	_refresh()

func _preset(from_i: int) -> void:
	for i in ROWS.size():
		var want: bool = (i < from_i) if from_i == 20 else (i >= from_i)
		if ON[i] == want:
			continue
		ON[i] = want
		if i < CB.size() and CB[i] != null and is_instance_valid(CB[i]):
			CB[i].set_pressed_no_signal(want)
		if want:
			_grab(i)
		else:
			_restore(i)
	msg = "已应用预设（%s）" % ("前 20 项正向" if from_i == 20 else "后 11 项战败向")
	_refresh()

# ---------------- 原值记录 / 复原 ----------------

func _set_points(p, points: Vector3i) -> void:
	var was_open: bool = p.magic_proficiency >= 5
	p.build.points = points
	p._sync_stamina_limit()
	p.sync_skill_room()
	if was_open != (p.magic_proficiency >= 5):
		p.inventory.changed.emit()

func _pause_patrols(p) -> void:
	# FieldInspection is ticked by the encounter, independently of each guard.
	var nodes := _patrols()
	var encounter: Node = p.get_node_or_null("../PatrolEncounter")
	if encounter != null:
		nodes.append(encounter)
	for node in nodes:
		if not _paused_nodes.has(node):
			_paused_nodes[node] = [node.is_physics_processing(), node.is_processing()]
		node.set_physics_process(false)
		if node != encounter:
			node.set_process(false)

func _resume_patrols() -> void:
	for node in _paused_nodes:
		if not is_instance_valid(node): continue
		var previous: Array = _paused_nodes[node]
		node.set_physics_process(previous[0])
		node.set_process(previous[1])
	_paused_nodes.clear()

func _set_durability(body, low: bool) -> void:
	# Snapshot each piece on first contact, also for gear fitted after enabling
	# the row. One multi-slot binding must never overwrite its own snapshot.
	for item in body._worn.values():
		if item == null: continue
		var id: int = item.get_instance_id()
		if not _durability_before.has(id):
			_durability_before[id] = [weakref(item), item.durability, item.slip_durability]
		if low:
			var floor_value := K9Plus.FLOOR if K9Plus.is_plus(item) else 0.01
			item.durability = minf(floor_value, item.max_durability)
			if item.trait_of("slip_track"):
				item.slip_durability = minf(floor_value, item.slip_max_durability)
		else:
			item.durability = item.max_durability
			item.slip_durability = item.slip_max_durability

func _restore_durability() -> void:
	for record in _durability_before.values():
		var item = record[0].get_ref()
		if item == null: continue
		# A tool can permanently lower the cap while the trainer is active.
		item.durability = minf(record[1], item.max_durability)
		item.slip_durability = minf(record[2], item.slip_max_durability)
	_durability_before.clear()

func _grab(i: int) -> void:
	var p = _pl()
	if p == null:
		return
	if i == 3:
		var bd0 = p.get("build")
		if bd0 != null and is_instance_valid(bd0) and bd0.get("points") != null:
			SV["points"] = bd0.get("points")
	elif i == 4:
		SV["speed"] = p.get("speed")
	elif i == 13:
		SV["downed"] = _patrols()
		for u in SV["downed"]:
			if u.get("down_left") != null:
				SV["down_" + str(u.get_instance_id())] = float(u.get("down_left"))

func _restore(i: int) -> void:
	var p = _pl()
	if i == 3 and p != null:
		if SV.has("points"):
			var bd2 = p.get("build")
			if bd2 != null and is_instance_valid(bd2):
				_set_points(p, SV["points"])
	elif i == 4 and p != null and SV.has("speed"):
		p.set("speed", SV["speed"])
	elif i == 5 and p != null:
		p.set("invisible_left", 0.0)
	elif i == 6:
		_resume_patrols()
	elif i == 13:
		for u in _patrols():
			if u != null and is_instance_valid(u):
				if u.has_method("restore_service"):
					u.call("restore_service")
				if u.get("down_left") != null:
					u.set("down_left", 0.0)
	elif i == 19 or i == 30:
		_restore_durability()
	elif i == 29:
		if p != null and not ON[9] and not ON[16]:
			p.set("restraint_controls", false)
			p.set("restraint_moving", false)

# ---------------- 主逻辑 ----------------

func _apply(i: int, fire: bool) -> void:
	var p = _pl()
	var b = _bd()
	var hold := bool(ROWS[i]["hold"])
	if not hold and not fire:
		return
	if p == null and i not in [6, 12, 13, 14, 15, 23, 24, 25, 26]:
		return
	if i == 0 and p != null:
		p.set("stamina", p.get("stamina_limit"))
	elif i == 1 and p != null:
		p.set("mana", p.get("mana_limit"))
	elif i == 2 and p != null:
		p.set("mana_stored", p.get("mana_storage_capacity"))
	elif i == 3 and p != null:
		# 0.03-fix4: strength/dexterity are derived from build.points (read from
		# the getters); current_strength/current_dexterity are read-only getters.
		# Set the source values so the derived attributes follow.
		var bd = p.get("build")
		if bd != null and is_instance_valid(bd) and bd.get("points") is Vector3i:
			_set_points(p, Vector3i(20, 20, 20))
	elif i == 4 and p != null:
		var base = SV.get("speed", 64.0)
		if base == null or float(base) <= 0.0:
			base = 64.0
		p.set("speed", float(base) * 2.5)
	elif i == 5 and p != null:
		p.set("invisible_left", 9999.0)
		p.set("invisible_cooldown", 0.0)
	elif i == 6 and p != null:
		_pause_patrols(p)
	elif i == 7 and p != null:
		var cd = p.get("spell_cooldowns")
		if cd is Dictionary:
			(cd as Dictionary).clear()
	elif i == 8 and p != null:
		var ple = p.get("pleasure")
		if ple != null and is_instance_valid(ple):
			ple.set("value", 0.0)
	elif i == 9 and p != null:
		var bal = p.get("balance")
		if bal != null and is_instance_valid(bal):
			bal.set("added", 0.0)
			if bal.has_method("clear_accumulation"):
				bal.call("clear_accumulation")
	elif i == 10 or i == 11:
		util.all_off_real()
	elif i == 12:
		_enc_call("change_alert", [-1000])
	elif i == 13:
		for u in _patrols():
			if u != null and is_instance_valid(u):
				if u.has_method("take_hit"):
					u.call("take_hit", 9999, true, 60.0)
				if u.has_method("disengage"):
					u.call("disengage")
				if u.get("down_left") != null:
					u.set("down_left", 60.0)
				for e in _enc_list():
					if e.has_method("disabled_enemy"):
						e.call("disabled_enemy", u)
	elif i == 14:
		var st = _stage()
		if st != null:
			var ops = st.get("openables")
			if ops is Array:
				for o in ops:
					if o != null and is_instance_valid(o):
						if o.get("has_lock") != null:
							o.set("has_lock", false)
						if o.get("starts_locked") != null:
							o.set("starts_locked", false)
			var cons = st.get("containers")
			if cons is Array:
				for c in cons:
					if c != null and is_instance_valid(c):
						if c.get("has_lock") != null:
							c.set("has_lock", false)
						if c.get("starts_locked") != null:
							c.set("starts_locked", false)
	elif i == 15:
		_enc_call("_issue_vault_cards", [])
	elif i == 16 and p != null:
		p.set("being_escorted", false)
		p.set("restraint_controls", false)
		p.set("restraint_moving", false)
	elif i == 17 and p is Node2D:
		var st2 = _stage()
		if st2 != null:
			var gate = st2.get("exit_gate")
			if gate is Node2D:
				(p as Node2D).global_position = (gate as Node2D).global_position + Vector2(0, -48)
	elif i == 18 and p is Node2D:
		var st3 = _stage()
		if st3 != null:
			var cons2 = st3.get("containers")
			if cons2 is Array and not (cons2 as Array).is_empty():
				var best = null
				var bd := 1e18
				for c in cons2:
					if c is Node2D:
						var d: float = (c as Node2D).global_position.distance_squared_to((p as Node2D).global_position)
						if d < bd:
							bd = d
							best = c
				if best != null:
					(p as Node2D).global_position = (best as Node2D).global_position + Vector2(0, 40)
	elif (i == 19 or i == 30) and b != null:
		_set_durability(b, i == 19)
	elif i == 20 and p != null:
		p.set("stamina", 0.0)
		p.set("exhausted", true)
	elif i == 21 and p != null:
		var ple2 = p.get("pleasure")
		if ple2 != null and is_instance_valid(ple2):
			ple2.set("value", ple2.get("maximum"))
			if ple2.get("lock_left") != null:
				ple2.set("lock_left", 0.0)
	elif i == 22 and p != null:
		var bal2 = p.get("balance")
		if bal2 != null and is_instance_valid(bal2):
			bal2.set("added", 99.0)
	elif i == 23:
		_enc_call("change_alert", [1000])
	elif i == 24:
		var pp = _pl()
		var at := Vector2.ZERO
		if pp is Node2D:
			at = (pp as Node2D).global_position
		_enc_call("trigger_alarm", [at, 100, "mod"])
		for u in _patrols():
			if u != null and is_instance_valid(u) and u.has_method("show_contact"):
				u.call("show_contact", true)
	elif i == 25:
		if p != null:
			p.set("stamina", 0.0)
			p.set("exhausted", true)
		var pp2 = _pl()
		var at2 := Vector2.ZERO
		if pp2 is Node2D:
			at2 = (pp2 as Node2D).global_position
		_enc_call("trigger_alarm", [at2, 100, "mod"])
		_enc_call("damage_player", [999.0])
		var u3 = _nearest_patrol()
		if u3 is Node2D and pp2 is Node2D:
			(pp2 as Node2D).global_position = (u3 as Node2D).global_position + Vector2(0, 40)
		if u3 != null and is_instance_valid(u3) and u3.has_method("show_contact"):
			u3.call("show_contact", true)
	elif i == 26:
		var u4 = _nearest_patrol()
		if u4 != null and is_instance_valid(u4):
			var pp3 = _pl()
			if u4.has_method("show_contact"):
				u4.call("show_contact", true)
			if u4.has_method("begin_chase"):
				u4.call("begin_chase", true)
			if u4.has_method("investigate") and pp3 is Node2D:
				u4.call("investigate", (pp3 as Node2D).global_position)
	elif i == 27 and b != null:
		if b.has_method("reinforce_all"):
			b.call("reinforce_all")
		if b.has_method("_refresh_equipment"):
			b.call("_refresh_equipment")
	elif i == 28 and b != null:
		var w3 = b.get("_worn")
		if w3 is Dictionary:
			for k in (w3 as Dictionary).keys():
				if b.has_method("add_lock"):
					b.call("add_lock", k)
				var it2 = (w3 as Dictionary)[k]
				if it2 != null and is_instance_valid(it2) and it2.get("has_lock") != null:
					it2.set("has_lock", true)
	elif i == 29 and p != null:
		# 0.03-fix4: movement_locked/locked are getter-only. restraint_controls
		# is the writable input lock used by the body inspector.
		p.set("restraint_controls", true)

# ---------------- 周期 / 状态 ----------------

func _process(dt: float) -> void:
	if not api.active:
		return
	tick_a += dt
	stat_a += dt
	if tick_a >= 0.2:
		tick_a = 0.0
		for i in ROWS.size():
			if ON[i]:
				_apply(i, false)
		_tick_extra()
	if stat_a >= 0.6:
		stat_a = 0.0
		_refresh()

func _input(e: InputEvent) -> void:
	if not hotkeys or not api.active:
		return
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var i := _hotkey_index((e as InputEventKey).keycode)
	if i >= 0 and i < ROWS.size():
		_set_row(i, not ON[i])
		note = "（热键 " + str(ROWS[i]["k"]) + "）"
		get_viewport().set_input_as_handled()

func _hotkey_index(k: int) -> int:
	if k >= KEY_KP_1 and k <= KEY_KP_9:
		return k - KEY_KP_1
	if k == KEY_KP_0:
		return 9
	if k == KEY_KP_ADD:
		return 10
	if k == KEY_KP_SUBTRACT:
		return 11
	if k == KEY_KP_MULTIPLY:
		return 12
	if k == KEY_KP_DIVIDE:
		return 13
	if k == KEY_KP_PERIOD:
		return 14
	if k == KEY_KP_ENTER:
		return 15
	if k == KEY_INSERT:
		return 16
	if k == KEY_HOME:
		return 17
	if k == KEY_END:
		return 18
	if k == KEY_PAGEUP:
		return 19
	if k == KEY_PAGEDOWN:
		return 20
	if k == KEY_QUOTELEFT:
		return 21
	if k == KEY_F12:
		return 22
	if k == KEY_BRACKETLEFT:
		return 23
	if k == KEY_BRACKETRIGHT:
		return 24
	if k == KEY_BACKSLASH:
		return 25
	if k == KEY_EQUAL:
		return 26
	if k == KEY_COMMA:
		return 27
	if k == KEY_PERIOD:
		return 28
	if k == KEY_SEMICOLON:
		return 29
	if k == KEY_APOSTROPHE:
		return 30
	return -1

func _refresh() -> void:
	if lab_state == null or not is_instance_valid(lab_state):
		return
	var p = _pl()
	var b = _bd()
	var n := 0
	var nb := 0
	for i in ON.size():
		if ON[i]:
			n += 1
			if not bool(ROWS[i]["hold"]):
				nb += 1
	if p == null:
		lab_state.text = "未进入关卡（标题界面不生效）｜ 已开 %d 项 ｜ %s" % [n, _info_line()]
	else:
		var ple = p.get("pleasure")
		var pv = "?"
		if ple != null and is_instance_valid(ple):
			pv = str(ple.get("value"))
		lab_state.text = "体力 %s/%s　魔力 %s　快感 %s　速度 %s　已开 %d 项（单次 %d）｜ %s" % [
			str(p.get("stamina")), str(p.get("stamina_limit")), str(p.get("mana")), pv,
			str(p.get("speed")), n, nb, _info_line()]
	if lab_msg != null and is_instance_valid(lab_msg):
		lab_msg.text = "最近：" + msg + ("　" + note if note != "" else "")
	if box_hot != null and is_instance_valid(box_hot):
		box_hot.set_pressed_no_signal(hotkeys)
	if lab_mark != null and is_instance_valid(lab_mark):
		var ple = _pleasure()
		if ple == null:
			lab_mark.text = "淫纹：未进入关卡（开关已开，进入后自动上）" if on_mark else "淫纹：关（进入关卡后可主动上）"
		else:
			var m := _mark_float()
			if m > 0.0:
				lab_mark.text = "淫纹：剩余 %.1f 秒（快感增量 ×%.1f）%s" % [m, MARK_MULTIPLIER, " · 开关保持中" if on_mark else ""]
			else:
				lab_mark.text = "淫纹：未激活" + (" · 开关保持中" if on_mark else "")
	if box_mark != null and is_instance_valid(box_mark):
		box_mark.set_pressed_no_signal(on_mark)
	if lab_coins != null and is_instance_valid(lab_coins):
		var live_c := _live_get_coins()
		var file_c := _read_cfg_coins(_coins_cfg_path(_live_slot()))
		lab_coins.text = "运行中=%s ｜ 存档=%s ｜ 每次 +%d · 写文件 %d 次" % [
			("—" if live_c < 0 else str(live_c)), ("—" if file_c < 0 else str(file_c)),
			COINS_STEP, coins_writes]
	if lab_overdrive != null and is_instance_valid(lab_overdrive):
		var p0 = _pl()
		var am = p0.get("_active_motors") if p0 != null else null
		var motor_n: int = int(am.size()) if am is Dictionary else 0
		var od := _overdrive_left()
		if on_overdrive:
			lab_overdrive.text = "无限火力：开 · 剩余 %.1f 秒 · %d 个震动玩具（保持中）" % [od, motor_n]
		else:
			lab_overdrive.text = "无限火力：关 · %d 个震动玩具（开=跳蛋/乳环常驻高档）" % motor_n
	if box_overdrive != null and is_instance_valid(box_overdrive):
		box_overdrive.set_pressed_no_signal(on_overdrive)
	_sync_trainer_ui()

func _info_line() -> String:
	var units := _patrols().size()
	var encs := _enc_list().size()
	var al := ""
	for e in _enc_list():
		var a = e.get("alert")
		if a != null and is_instance_valid(a) and a.get("value") != null:
			al = str(a.get("value"))
			break
	var worn = util.real_worn_count()
	note = ""
	return "巡逻单位 %d ｜ 遭遇控制器 %d ｜ 警戒 %s ｜ 身上拘束 %d 件" % [units, encs, (al if al != "" else "—"), worn]
