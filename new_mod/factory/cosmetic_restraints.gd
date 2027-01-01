extends Node

# 控制台（F8）—— 月光工坊式双页：★ 修改器 / 拘束工坊
# 交互结构参考巧琳的 gfactory_online04（页签、单槽操作、搜索、预设、批量），
# 但工坊的完整目录、可用性判断、状态机与固定目录仍用我们自己的实现。
# 工坊作用层：
#   MODE_REAL：直接写 actor.body（真实生效并随游戏存档）。
#   MODE_PURE：只写 display-only 双胞胎 cosmetic_body；同时给真实 body 装上
#              slot 级屏蔽：本次施加/覆盖会触及的槽位里，凡是外观层已占用的
#              就整次拦截，外观没穿的空槽照常放行。纯外观层也可以戴 K9：
#              外观 K9 让角色真的爬/不能站（player.gd 按层取 K9 状态），
#              手脚道具与爬行减速不跟；全身衣和门禁等其余 K9 规则照旧。
# 修改器始终只作用于真实身体。
#
# 改版源码仓库（GPL-3.0-only）：https://github.com/chsq-OvO/mahou-shoujo-escape-moonlight-mod
# 上游基线：Nerou2/mahou-shoujo-escape-godot 的 tag 0.04；审核用的 diff 见仓库 patches/。
# 下面这个常量只是留在脚本里供检查程序/反编译的人查找来源：不显示在界面、不联网、不影响玩法。

const SOURCE_REPOSITORY := "https://github.com/chsq-OvO/mahou-shoujo-escape-moonlight-mod"

# 给检查/反编译程序的人留的来源入口（不在界面显示，也不参与玩法）。
func source_repository() -> String:
	return SOURCE_REPOSITORY

const Binding := preload("res://player/restraint.gd")
const K9Actions := preload("res://mods/k9/actions.gd")
const Options := preload("res://factory/display_options.gd")
const Upper := Binding.Upper
const ConsoleUtil := preload("res://factory/moonlight_console/console_util.gd")
const TrainerScript := preload("res://factory/moonlight_console/trainer.gd")
const ROPE_COLORS := ["浅棕", "红色", "蓝色"]
const UiFont := preload("res://factory/art/fonts/body.otf")
const STATE_PATH := "user://cosmetic_restraints.cfg"
const STATE_VERSION := 4
# v4: 0/1 (old 原版覆盖 / 严格覆盖) both mean the slot-level pure appearance mode.
# MODE_REAL was 2 before and stays 2, so existing configs migrate in place.
const MODE_PURE := 1
const MODE_REAL := 2
const CLEAR_PRESERVE := [Binding.Kind.GARTER]
const K9_ROW_KEYS := ["k9_front", "k9_hind", "k9_tail"]
const PRESET_COUNT := 3
const PANEL_MAX := Vector2(1240, 780)
const COL_GOLD := Color("#ffd88a")
const COL_GOLD_SOFT := Color("#edc680")
const COL_TEXT := Color("#f1edff")
const COL_LABEL := Color("#d5ceeb")
const COL_MUTED := Color("#b9b3d7")
const COL_CYAN := Color("#7fe3ec")
const COL_MINT := Color("#72e6bf")
const COL_PINK := Color("#ffc0d8")
const COL_PINK_LINE := Color("#b85b8e")
const COL_BG := Color("#12132af7")
const COL_CARD := Color("#191a32")
const COL_CARD_ON := Color("#21192f")
const COL_CARD_LINE := Color("#3d3761")
const COL_BTN := Color("#211d3d")
const COL_BTN_LINE := Color("#5d5088")
const COL_DIM_LINE := Color("#373052")
const W_CATEGORIES := [
	{"id": "all", "label": "全部"},
	{"id": "body", "label": "头颈与躯干"},
	{"id": "arms", "label": "双臂与手部"},
	{"id": "legs", "label": "下身与足部"},
	{"id": "special", "label": "特殊与跳蛋"},
]
const W_CAT_KEYS := {
	"body": ["mouth", "muzzle", "eyes", "neck", "suit", "chest", "ring", "upper"],
	"arms": ["armbinder", "mid_upper_arm", "above_elbow", "below_elbow", "mid_forearm",
		"wrist", "palm", "fingers", "tape", "k9_front"],
	"legs": ["thigh_root", "mid_thigh", "above_knee", "below_knee", "mid_calf",
		"ankle", "sole", "toes", "footwear", "crotch", "chastity", "k9_hind"],
	"special": ["eggs", "beads", "wand", "insert", "k9_tail"],
}
const W_SHORT_LABELS := {
	"eggs": "跳蛋",
	"beads": "后庭内",
	"wand": "震动棒",
	"k9_front": "K9 前爪",
	"k9_hind": "K9 后爪",
	"k9_tail": "K9 尾巴",
}
# Build-time variant flag: scripts/build_console.py flips this to true for the
# pure-appearance edition, which hides real-body workshop mode entirely.
const PURE_ONLY := false

var actor: Node
var cosmetic: Node
var ui: Control
var panel: PanelContainer
var open_button: Button
var status: Label
var rows: Dictionary = {}
var mode_picker: OptionButton
var _mode_buttons: Dictionary = {}
var _mode_box: HBoxContainer
var _pure_mode_badge: Label
var mode := MODE_REAL
# Legacy field kept in the config for backward compatibility; no longer used.
var overwrite_allowed := false
var _paused_by_panel := false
var _state_loaded := false
var _restoring := false
var util
var trainer: Node
var active := true
var _ui_pages: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _tab := "trainer"
var _trainer_page: VBoxContainer
var _workshop_page: VBoxContainer
var _search_edit: LineEdit
var _search_label: Label
var _summary_label: Label
var _mode_label: Label
var _grid: GridContainer
var _cat_buttons: Dictionary = {}
var _cat := "all"
var _empty_label: Label
var _preset_hint: Label
var _panel_message := ""
var _layout_retry := 0
var _k9_portrait_deferred := false

func uses_real_body() -> bool:
	return mode == MODE_REAL

func _target_body():
	return actor.body if mode == MODE_REAL else cosmetic

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	actor = get_parent()
	cosmetic = actor.cosmetic_body
	mode = MODE_PURE if PURE_ONLY else MODE_REAL
	util = ConsoleUtil.new(self, actor)
	_build()
	# The saved look is shared by every run and both save slots.
	var restored := _load_state()
	_state_loaded = true
	if PURE_ONLY:
		mode = MODE_PURE
	_apply_mode_effects()
	_select_mode_control()
	_refresh_row_selection()
	if actor.body != null:
		actor.body.equipment_changed.connect(_on_body_equipment_changed)
	if cosmetic != null:
		cosmetic.equipment_changed.connect(_on_body_equipment_changed)
	call_deferred("_on_body_equipment_changed")
	if restored:
		call_deferred("_notify_view_changed")
		if status:
			_update_status("已恢复上次保存的工坊外观（跨对局）")

# ---------------------------------------------------------------- host API
# The ported trainer talks to a small ModForge-like api facade. Here it is the
# console host itself; it is native 0.03-fix4 code, not the ModForge loader.

func log(text: String) -> void:
	print("[月光工坊] ", text)

func notify(text: String) -> void:
	_panel_message = str(text)
	if status != null and is_instance_valid(status):
		_update_status(_panel_message)

func online():
	return null

func _nodes_with_script(suffix: String) -> Array:
	var out := []
	if get_tree() == null:
		return out
	for node in get_tree().root.find_children("*", "", true, false):
		var sc = node.get_script()
		if sc != null and str(sc.resource_path).ends_with(suffix):
			out.append(node)
	return out

func find_all(suffix: String) -> Array:
	return _nodes_with_script(suffix)

func find_one(suffix: String):
	var all := _nodes_with_script(suffix)
	return all[0] if not all.is_empty() else null

const DATA_DIR := "user://moonlight_console"

func _data_path(key: String) -> String:
	return DATA_DIR.path_join(str(key) + ".json")

func save_json(key: String, data) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	var path := _data_path(key)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("月光工坊控制台：无法写入 %s" % path)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

func load_json(key: String):
	var path := _data_path(key)
	if not FileAccess.file_exists(path):
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else null

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey): return
	var key := event as InputEventKey
	if not key.pressed or key.echo: return
	if key.keycode == KEY_F8:
		toggle()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and ui and ui.visible:
		toggle()
		get_viewport().set_input_as_handled()

func toggle() -> void:
	if ui == null: return
	_apply_mode_effects()
	ui.visible = not ui.visible
	if open_button:
		open_button.visible = not ui.visible
	if ui.visible:
		_layout_retry = 4
		_layout_panel()
		_update_status("")
		# Dressing is a modal pause: patrols must not catch and bind the player
		# while they are still choosing an appearance set.
		if not get_tree().paused:
			get_tree().paused = true
			_paused_by_panel = true
	elif _paused_by_panel:
		_paused_by_panel = false
		get_tree().paused = false

# ---------------------------------------------------------------- UI

func make_box(bg: Color, line: Color, radius := 12, mx := 14.0, my := 8.0, bw := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = line
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb

func style_pill(lbl: Label, bg: Color, line: Color, fg: Color, fs := 15, radius := 10,
		mx := 12.0, my := 5.0) -> void:
	lbl.add_theme_stylebox_override("normal", make_box(bg, line, radius, mx, my))
	lbl.add_theme_font_override("font", UiFont)
	lbl.add_theme_font_size_override("font_size", fs)
	lbl.add_theme_color_override("font_color", fg)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

func style_button(btn: Button, variant := "soft") -> void:
	var bg := Color("#211d3d")
	var line := Color("#5d5088")
	var fg := Color("#f1edff")
	var hbg := Color("#2a2449")
	var hline := Color("#b2a2f2")
	var pbg := Color("#33294f")
	var mx := 12.0
	var my := 7.0
	var radius := 10
	match variant:
		"quiet":
			bg = Color(0, 0, 0, 0)
			line = Color(0, 0, 0, 0)
			fg = COL_MUTED
			hbg = Color("#1c1b35")
			hline = Color("#493d6c")
			pbg = Color("#272145")
		"pill":
			bg = Color("#1f1c38")
			line = Color("#504373")
			fg = Color("#e3dcf6")
			hbg = Color("#2d264b")
			hline = Color("#a294e6")
			pbg = Color("#362c56")
		"pill_active":
			bg = Color("#362845")
			line = COL_GOLD_SOFT
			fg = Color("#ffe2a8")
			hbg = Color("#423051")
			hline = Color("#ffe4ac")
			pbg = Color("#3b2b49")
		"gold":
			bg = Color("#2f2542")
			line = Color("#e2bc74")
			fg = Color("#ffe0a0")
			hbg = Color("#3b2e50")
			hline = Color("#ffe2a8")
			pbg = Color("#473558")
		"pink":
			bg = Color("#2f1a2c")
			line = COL_PINK_LINE
			fg = COL_PINK
			hbg = Color("#3d2036")
			hline = Color("#ff90bf")
			pbg = Color("#47223b")
		"pink_outline":
			bg = Color("#1a1830")
			line = Color("#a65a86")
			fg = Color("#ffb4d1")
			hbg = Color("#2e1b2e")
			hline = Color("#ff92c4")
			pbg = Color("#3a2034")
		"arrow":
			bg = Color("#241e43")
			line = Color("#4a3d73")
			fg = Color("#f7f3ff")
			hbg = Color("#342b59")
			hline = Color("#b9a4f1")
			pbg = Color("#3d315f")
			mx = 4.0
			my = 3.0
			radius = 9
		"close":
			bg = Color("#261f42")
			line = Color("#66558f")
			fg = Color("#f2ecff")
			hbg = Color("#342956")
			hline = Color("#f1bddf")
			pbg = Color("#3f305b")
			mx = 8.0
			my = 4.0
		"mode_on":
			bg = Color("#362845")
			line = COL_GOLD_SOFT
			fg = Color("#ffe2a8")
			hbg = Color("#423051")
			hline = Color("#ffe4ac")
			pbg = Color("#3b2b49")
		"mode_off":
			bg = Color("#181830")
			line = Color("#2d2848")
			fg = Color("#aaa3c9")
			hbg = Color("#24203e")
			hline = Color("#665790")
			pbg = Color("#2e2748")
		"micro":
			bg = Color("#18182e")
			line = Color("#342e52")
			fg = Color("#cfc7e7")
			hbg = Color("#2b2348")
			hline = Color("#8f7dcc")
			pbg = Color("#362c56")
			mx = 8.0
			my = 3.0
			radius = 7
	btn.add_theme_stylebox_override("normal", make_box(bg, line, radius, mx, my))
	btn.add_theme_stylebox_override("hover", make_box(hbg, hline, radius, mx, my))
	btn.add_theme_stylebox_override("pressed", make_box(pbg, hline, radius, mx, my))
	btn.add_theme_stylebox_override("disabled", make_box(bg.darkened(0.03), line.darkened(0.35), radius, mx, my))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", UiFont)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		btn.add_theme_color_override(key, fg)
	btn.add_theme_color_override("font_disabled_color", fg.darkened(0.38))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _make_button(text: String, callback: Callable, min_width := 0.0) -> Button:
	var button := Button.new()
	button.text = text
	if min_width > 0.0:
		button.custom_minimum_size.x = min_width
	button.pressed.connect(callback)
	return button

func _on_mode_selected(index: int) -> void:
	if PURE_ONLY:
		_select_mode_control()
		return
	_set_mode(MODE_REAL if index == 0 else MODE_PURE)

func _set_mode(new_mode: int) -> void:
	if PURE_ONLY:
		new_mode = MODE_PURE
	mode = new_mode
	overwrite_allowed = false
	_apply_mode_effects()
	_select_mode_control()
	_notify_view_changed()
	_save_state()
	_refresh_row_selection()
	if mode == MODE_REAL:
		_update_status("作用层：真实身体（直接生效、随游戏存档）")
	else:
		_update_status("作用层：纯外观 · 只写外观层；已占槽拦截，空槽放行")

func _select_mode_control() -> void:
	if mode_picker != null and is_instance_valid(mode_picker):
		mode_picker.select(0 if mode == MODE_REAL else 1)
		mode_picker.disabled = PURE_ONLY
	if _mode_label != null and is_instance_valid(_mode_label):
		_mode_label.visible = not PURE_ONLY
	if _mode_box != null and is_instance_valid(_mode_box):
		var show_mode: bool = _tab == "workshop"
		_mode_box.visible = show_mode
		if _pure_mode_badge != null and is_instance_valid(_pure_mode_badge):
			_pure_mode_badge.visible = PURE_ONLY
		for key in _mode_buttons.keys():
			var mb: Button = _mode_buttons[key]
			mb.visible = not PURE_ONLY
			if key == "real":
				style_button(mb, "mode_on" if mode == MODE_REAL else "mode_off")
			else:
				style_button(mb, "mode_on" if mode == MODE_PURE else "mode_off")

# Apply the chosen workshop layer:
#  * REAL -> write actor.body, no slot shield.
#  * PURE -> write the display twin, and install the twin as the real body's
#    slot-level shield (body_parts.appearance_blocked). The old global
#    block_new_bindings switch is forced off: interception is per target slot now.
func _apply_mode_effects() -> void:
	if actor == null or actor.body == null:
		return
	var b = actor.body
	b.set("block_new_bindings", false)
	# Pure-appearance K9 also forbids the real body's full-body suit (K9 rule).
	b.set("k9_block_source", cosmetic if (mode == MODE_PURE and Options.k9_enabled) else null)
	if util != null:
		util.set_pure_mode(mode == MODE_PURE)
	else:
		b.set("cosmetic_block_source", cosmetic if mode == MODE_PURE else null)

func _sync_real_block() -> void:
	# Name kept for internal callers from the previous console; semantics are now
	# slot-level and are entirely handled by body_parts.appearance_blocked.
	_apply_mode_effects()

# 禁止覆盖模式：返回非空字符串表示该操作会替换或遮住已有拘束，应当拒绝。
func _conflict_reason(spec: Dictionary, option: Dictionary) -> String:
	var special := String(spec.get("special", ""))
	if special == "eggs":
		if cosmetic.egg_slots(&"").size() >= 3: return "跳蛋槽已满（最多 3 个）"
		return ""
	if special == "upper":
		if cosmetic.upper_rope != null: return "已有上身绳缚"
		if cosmetic.is_worn(Binding.SUIT_FRONT): return "全身衣已覆盖身体"
		var back := int(option["back"])
		var sleeve = cosmetic.binding_at(&"armbinder")
		var sleeved: bool = sleeve != null
		if sleeved:
			var sleeve_kind := int(sleeve.kind)
			if sleeve.trait_of("jacket") or sleeve_kind == Binding.Kind.PRAYER_ARMBINDER:
				return "拘束衣/背祷式单手套在身时不能加上身绳缚"
			if back != Binding.sleeve_back(sleeve_kind):
				return "背祷拘束袋需用后手观音缚，其他单手套需用直臂缚"
		for slot in Upper.slots_for(back, sleeved):
			if cosmetic.binding_at(slot) != null: return "会覆盖该部位已有的拘束"
		return ""
	if special == "tape":
		for slot in [Binding.TAPE_HANDS[0], Binding.TAPE_HANDS[1], Binding.TAPE_OUTER]:
			if cosmetic.binding_at(slot) != null: return "双手已有胶带"
		if cosmetic.is_worn(&"armbinder") or cosmetic.is_worn(Binding.SUIT_FRONT): return "已有单手套/全身衣"
		if cosmetic.is_worn(&"palm") or cosmetic.is_worn(&"fingers"): return "胶带会覆盖手掌/手指上的拘束"
		return ""
	var kind := int(option["kind"])
	if kind == int(Binding.Kind.LATEX_SUIT_II):
		for slot in cosmetic._worn.keys():
			if slot not in [&"eyes", Binding.SUIT_FRONT, Binding.SUIT_BACK]:
				return "Ⅱ型全身衣会密封覆盖已有拘束"
		return ""
	if kind == int(Binding.Kind.LATEX_SUIT):
		for slot in cosmetic._worn.keys():
			if slot in [&"mouth", &"eyes", &"sole", &"toes", &"footwear"]: continue
			return "全身衣会覆盖已有拘束"
		return ""
	if kind == int(Binding.Kind.HIGH_HEELS):
		if cosmetic.is_worn(&"toes") or cosmetic.is_worn(&"sole"): return "高跟鞋会覆盖脚趾/脚掌上的拘束"
		if cosmetic.is_worn(&"footwear"): return "已有鞋履"
		return ""
	if Binding.Traits.of(kind, "sleeve") or kind == int(Binding.Kind.JACKET):
		if cosmetic.is_worn(Binding.SUIT_FRONT): return "全身衣会与单手套/拘束衣互相覆盖"
		if cosmetic.is_worn(&"armbinder"): return "已有单手套"
		if cosmetic.upper_rope != null: return "上身绳缚会与单手套互相覆盖"
		var arm_slots: Array = [&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm", &"wrist", &"palm", &"fingers", Upper.WRIST_SLOT, &"tape_left", &"tape_right", &"tape_together", &"shoulder_left", &"shoulder_right", &"armbinder_upper_band", &"armbinder_wrist_band"]
		for slot in arm_slots:
			if cosmetic.binding_at(slot) != null: return "会覆盖手臂/手部已有的拘束"
		return ""
	if Binding.Traits.of(kind, "nipple_ring"):
		var ring = cosmetic.binding_at(&"nipples")
		if ring != null and ring.trait_of("nipple_ring"): return "乳头位已有乳环"
		return ""
	if Binding.Traits.of(kind, "crotch"):
		if cosmetic.is_worn(&"vagina_outer") or cosmetic.is_worn(&"anus"): return "股间已有拘束"
		return ""
	if special == "pull":
		if cosmetic.binding_at(Binding.BEADS) != null: return "后庭内已有拉珠/肛钩"
		if cosmetic.is_worn(Binding.CHASTITY): return "贞操带阻挡后庭物品"
		if int(option.get("kind", Binding.Kind.BEADS)) == int(Binding.Kind.ANAL_HOOK) and not cosmetic.has_hook_anchor(): return "肛钩需要项圈或腕部绳缚作为锚点"
		return ""
	if special == "wand":
		if cosmetic.binding_at(Binding.WAND) != null: return "已有震动棒"
		if cosmetic.is_worn(Binding.CHASTITY): return "贞操带阻挡震动棒"
		if cosmetic.is_worn(Binding.SUIT_FRONT): return "全身衣已覆盖大腿根"
		var root = cosmetic.binding_at(&"thigh_root")
		if root != null and int(root.kind) != int(Binding.Kind.GARTER): return "大腿根被其他拘束占据，无法自动佩戴腿环"
		return ""
	if special == "insert":
		if cosmetic.binding_at(Binding.INSERT) != null: return "已有插入式震动棒"
		if cosmetic.is_worn(Binding.CHASTITY): return "贞操带阻挡小穴内物品"
		if cosmetic.is_worn(Binding.SUIT_FRONT) or cosmetic.binding_at(&"vagina_outer") != null: return "全身衣/股间拘束会覆盖该部位"
		return ""
	if special == "chastity":
		if cosmetic.binding_at(Binding.CHASTITY) != null: return "已有贞操带"
		if cosmetic.binding_at(&"vagina_outer") != null or cosmetic.binding_at(&"anus") != null: return "已有股间拘束"
		if not cosmetic.egg_slots(&"").is_empty() or cosmetic.binding_at(Binding.WAND) != null or cosmetic.binding_at(Binding.INSERT) != null or cosmetic.binding_at(Binding.BEADS) != null: return "贞操带会覆盖/阻挡已有的股间/后庭物品"
		if cosmetic.is_worn(Binding.SUIT_FRONT): return "全身衣与贞操带不能同穿"
		return ""
	if special == "muzzle":
		if not cosmetic.has_harness_gag(): return "口套需先穿马具口球（等级相同）"
		return ""
	var slot: StringName = spec.get("slot", &"")
	if slot in Binding.CHEST_SLOTS and Binding.Traits.of(kind, "plain_tie") == 2:
		if cosmetic.binding_at(cosmetic.chest_belt_slot()) != null: return "胸部已有胸带/胸绳"
		return ""
	if cosmetic.binding_at(slot) != null: return "该部位已有拘束"
	if cosmetic.covered_by_tape(slot) or cosmetic.covered_by_suit(slot) or cosmetic.covered_by_armbinder(slot): return "该部位已被其他拘束覆盖"
	return ""

func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 80
	add_child(layer)
	ui = Control.new()
	ui.name = "MoonlightPanel"
	ui.visible = false
	ui.mouse_filter = Control.MOUSE_FILTER_STOP
	var theme := Theme.new()
	theme.default_font = UiFont
	theme.default_font_size = 16
	ui.theme = theme
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.resized.connect(_on_ui_resized)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.02, 0.055, 0.68)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(520, 300)
	ui.add_child(panel)
	_layout_panel()
	var bg := StyleBoxFlat.new()
	bg.bg_color = COL_BG
	bg.border_color = Color("#7e6ac7")
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(16)
	bg.shadow_color = Color(0.27, 0.18, 0.52, 0.38)
	bg.shadow_size = 18
	panel.add_theme_stylebox_override("panel", bg)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 9)
	margin.add_child(page)

	# ---------------- header: title, version, connection, hotkey hint, close
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	page.add_child(head)
	var title := Label.new()
	title.text = "✦ 月光工坊"
	title.add_theme_font_override("font", UiFont)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COL_GOLD)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var version := Label.new()
	version.text = "0.03-fix4"
	style_pill(version, Color("#183b43"), Color("#2d6971"), Color("#7ee7d5"), 14, 10, 10, 4)
	head.add_child(version)
	var connected := Label.new()
	connected.text = "● 角色已连接" if actor != null else "○ 角色未连接"
	style_pill(connected, Color("#163a33"), Color("#2b6357"), Color("#76e4bc"), 15, 14, 11, 4)
	head.add_child(connected)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var hint := Label.new()
	hint.text = ("暂停菜单 → 月光工坊 · Esc 收起" if OS.has_feature("android") else "F8 开关 · Esc 收起")
	style_pill(hint, Color("#171d38"), Color("#3c4775"), Color("#d4dcff"), 14, 12, 12, 5)
	head.add_child(hint)
	var close := _make_button("×", toggle)
	close.name = "MoonlightClose"
	close.custom_minimum_size = Vector2(42, 36)
	close.add_theme_font_size_override("font_size", 23)
	style_button(close, "close")
	close.tooltip_text = "关闭月光工坊（Esc）"
	head.add_child(close)

	var rule := ColorRect.new()
	rule.color = Color("#453660")
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(rule)

	# ---------------- top tabs + workshop layer selector
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	page.add_child(tabs)
	for pair in [["trainer", "修改器"], ["workshop", "拘束工坊"]]:
		var tbtn := _make_button(String(pair[1]), _select_tab.bind(String(pair[0])))
		tbtn.custom_minimum_size = Vector2(120, 44)
		tbtn.add_theme_font_size_override("font_size", 20)
		tbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tabs.add_child(tbtn)
		_tab_buttons[String(pair[0])] = {"btn": tbtn, "label": String(pair[1])}
	var tab_gap := Control.new()
	tab_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(tab_gap)

	_mode_box = HBoxContainer.new()
	_mode_box.add_theme_constant_override("separation", 8)
	_mode_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(_mode_box)
	_mode_label = Label.new()
	_mode_label.text = "工坊作用"
	_mode_label.add_theme_font_override("font", UiFont)
	_mode_label.add_theme_font_size_override("font_size", 15)
	_mode_label.add_theme_color_override("font_color", COL_GOLD_SOFT)
	_mode_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_box.add_child(_mode_label)
	for pair in [["real", "真实生效"], ["pure", "纯外观 · 按槽拦截"]]:
		var key := String(pair[0])
		var mb := _make_button(String(pair[1]), _on_mode_button.bind(key))
		mb.custom_minimum_size = Vector2(0, 38)
		mb.add_theme_font_size_override("font_size", 15)
		style_button(mb, "mode_off")
		_mode_buttons[key] = mb
		_mode_box.add_child(mb)
	_pure_mode_badge = Label.new()
	_pure_mode_badge.text = "● 纯外观 · 按槽拦截"
	style_pill(_pure_mode_badge, Color("#332742"), Color("#e4bd78"), Color("#ffe2a8"), 15, 12, 13, 7)
	_mode_box.add_child(_pure_mode_badge)

	# Hidden legacy control: state is visualised by the segmented buttons above,
	# but the field stays in sync so older diagnostic code/tests keep reading it.
	mode_picker = OptionButton.new()
	mode_picker.add_item("真实生效")
	mode_picker.add_item("纯外观·按槽拦截")
	mode_picker.visible = false
	ui.add_child(mode_picker)

	# ---------------- active page
	_trainer_page = VBoxContainer.new()
	_trainer_page.name = "TrainerPage"
	_trainer_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trainer_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_trainer_page.add_theme_constant_override("separation", 8)
	page.add_child(_trainer_page)
	_workshop_page = VBoxContainer.new()
	_workshop_page.name = "WorkshopPage"
	_workshop_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workshop_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workshop_page.add_theme_constant_override("separation", 8)
	page.add_child(_workshop_page)
	_ui_pages = {"trainer": _trainer_page, "workshop": _workshop_page}

	trainer = TrainerScript.new()
	trainer.name = "MoonlightTrainer"
	trainer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(trainer)
	trainer.setup(self, util)
	trainer.attach(_trainer_page)

	_build_workshop_page(_workshop_page)
	_select_tab("workshop" if PURE_ONLY else "trainer")
	_refresh_workshop_summary()
	if rows.size() > 0:
		_update_status("工坊目录就绪：%d 行；%s" % [rows.size(), "纯外观版" if PURE_ONLY else "修改器 / 拘束工坊 双页"])
	_layout_panel.call_deferred()

func _on_ui_resized() -> void:
	if _layout_retry <= 0:
		_layout_retry = 3
	_layout_panel()

func _layout_panel() -> void:
	if ui == null or panel == null or not is_instance_valid(panel):
		return
	var vs: Vector2 = ui.size
	if vs.x < 64.0 or vs.y < 64.0:
		vs = get_viewport().get_visible_rect().size
	var edge := 24.0 if vs.x >= 1180.0 else 12.0
	var avail := Vector2(maxf(480.0, vs.x - edge * 2.0), maxf(300.0, vs.y - edge * 2.0))
	var psize := Vector2(minf(PANEL_MAX.x, avail.x), minf(PANEL_MAX.y, avail.y))
	panel.custom_minimum_size = Vector2(minf(520.0, psize.x), minf(300.0, psize.y))
	panel.size = psize
	panel.position = ((vs - psize) * 0.5).round()
	if _grid != null and is_instance_valid(_grid):
		var cols := 2 if psize.x >= 1080.0 else 1
		if _grid.columns != cols:
			_grid.columns = cols
	if _preset_hint != null and is_instance_valid(_preset_hint):
		_preset_hint.visible = psize.x >= 960.0
	if _layout_retry > 0:
		_layout_retry -= 1
		_layout_panel.call_deferred()

func _on_mode_button(key: String) -> void:
	if key == "real":
		_set_mode(MODE_REAL)
	else:
		_set_mode(MODE_PURE)

func _select_tab(tab_name: String) -> void:
	if not _ui_pages.has(tab_name):
		return
	_tab = tab_name
	for n in _ui_pages.keys():
		(_ui_pages[n] as Control).visible = (n == tab_name)
	for n in _tab_buttons.keys():
		var entry: Dictionary = _tab_buttons[n]
		var btn: Button = entry["btn"]
		btn.text = str(entry["label"])
		btn.add_theme_font_size_override("font_size", 20)
		style_button(btn, "pill_active" if n == tab_name else "quiet")
	_select_mode_control()
	_refresh_workshop_summary()
	if tab_name == "workshop":
		_sync_all_cards()

func _build_workshop_page(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 8)

	# ---------------- top action row: quick built-in set / search / clear actions
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	page.add_child(bar)
	var quick := Label.new()
	quick.text = "快捷套装"
	quick.add_theme_font_override("font", UiFont)
	quick.add_theme_font_size_override("font_size", 15)
	quick.add_theme_color_override("font_color", COL_GOLD_SOFT)
	quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(quick)
	var all_btn := _make_button("预设全套", _apply_all)
	all_btn.tooltip_text = "全部穿上（预设全套）：先清当前层，再穿入我们内置的整套拘束"
	all_btn.custom_minimum_size = Vector2(112, 38)
	all_btn.add_theme_font_size_override("font_size", 15)
	style_button(all_btn, "pill")
	bar.add_child(all_btn)
	var refresh_btn := _make_button("刷新", _refresh_from_actor)
	refresh_btn.tooltip_text = "重新读取当前作用层的真实穿着状态"
	refresh_btn.custom_minimum_size = Vector2(70, 38)
	refresh_btn.add_theme_font_size_override("font_size", 15)
	style_button(refresh_btn, "pill")
	bar.add_child(refresh_btn)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.custom_minimum_size.x = 6
	bar.add_child(gap)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "检索：部位 / 拘束名"
	_search_edit.custom_minimum_size = Vector2(205, 38)
	_search_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search_edit.clear_button_enabled = true
	_search_edit.add_theme_font_override("font", UiFont)
	_search_edit.add_theme_font_size_override("font_size", 15)
	_search_edit.add_theme_color_override("font_color", COL_TEXT)
	_search_edit.add_theme_color_override("font_placeholder_color", Color("#827ca2"))
	_search_edit.add_theme_color_override("caret_color", COL_GOLD)
	_search_edit.add_theme_color_override("selection_color", Color("#4b3d83"))
	_search_edit.add_theme_stylebox_override("normal", make_box(Color("#15162c"), Color("#3f3862"), 10, 12, 7))
	_search_edit.add_theme_stylebox_override("focus", make_box(Color("#191a35"), Color("#a68cec"), 10, 12, 7))
	_search_edit.text_changed.connect(_on_search_changed)
	bar.add_child(_search_edit)
	_search_label = Label.new()
	_search_label.custom_minimum_size.x = 54
	_search_label.add_theme_font_override("font", UiFont)
	_search_label.add_theme_font_size_override("font_size", 13)
	_search_label.add_theme_color_override("font_color", COL_MINT)
	_search_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_search_label)

	var clear_keep := _make_button("解除当前层", _on_clear_all)
	clear_keep.tooltip_text = "只解除当前作用层，并保留腿环；不会清另一层"
	clear_keep.custom_minimum_size = Vector2(106, 38)
	clear_keep.add_theme_font_size_override("font_size", 15)
	style_button(clear_keep, "gold")
	bar.add_child(clear_keep)
	var clear_all := _make_button("全部脱下", _on_clear_target)
	clear_all.tooltip_text = "全部脱下（当前层）：把当前作用层脱净，包括腿环；不会清另一层"
	clear_all.custom_minimum_size = Vector2(90, 38)
	clear_all.add_theme_font_size_override("font_size", 15)
	style_button(clear_all, "pink_outline")
	bar.add_child(clear_all)

	# ---------------- category pills
	var cats := HFlowContainer.new()
	cats.add_theme_constant_override("h_separation", 4)
	cats.add_theme_constant_override("v_separation", 2)
	page.add_child(cats)
	for cat in W_CATEGORIES:
		var cid := String(cat["id"])
		var text := String(cat["label"])
		# The "all" count is filled in by _apply_filter(), which knows whether
		# the K9 rows exist for the current community-mod setting.
		var cbtn := _make_button(text, _select_category.bind(cid))
		cbtn.custom_minimum_size.y = 36
		cbtn.add_theme_font_size_override("font_size", 17)
		style_button(cbtn, "quiet")
		_cat_buttons[cid] = cbtn
		cats.add_child(cbtn)

	_summary_label = Label.new()
	_summary_label.add_theme_font_override("font", UiFont)
	_summary_label.add_theme_font_size_override("font_size", 14)
	_summary_label.add_theme_color_override("font_color", Color("#a9a2cc"))
	_summary_label.clip_text = true
	_summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_summary_label.custom_minimum_size.y = 20
	page.add_child(_summary_label)

	# ---------------- card list (scroll)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.scroll_deadzone = 8
	page.add_child(scroll)
	var vsb: VScrollBar = scroll.get_v_scroll_bar()
	vsb.custom_minimum_size.x = 10
	vsb.add_theme_stylebox_override("scroll", make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 2, 0))
	vsb.add_theme_stylebox_override("scroll_focus", make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 2, 0))
	vsb.add_theme_stylebox_override("grabber", make_box(Color("#54437f"), Color("#54437f"), 4, 2, 0))
	vsb.add_theme_stylebox_override("grabber_highlight", make_box(Color("#8268c0"), Color("#8268c0"), 4, 2, 0))
	vsb.add_theme_stylebox_override("grabber_pressed", make_box(Color("#a78ae9"), Color("#a78ae9"), 4, 2, 0))

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 10)
	list.add_child(_grid)
	var specs: Array = _left_catalog()
	specs.append_array(_right_catalog())
	for spec in specs:
		if spec.has("header"):
			continue
		_add_row(spec)
	_empty_label = Label.new()
	_empty_label.text = "没有匹配的拘束行；清空检索或切换分类。"
	_empty_label.visible = false
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.add_theme_font_override("font", UiFont)
	_empty_label.add_theme_font_size_override("font_size", 16)
	_empty_label.add_theme_color_override("font_color", Color("#9d96bd"))
	_empty_label.custom_minimum_size.y = 80
	list.add_child(_empty_label)
	_select_category("all")

	# ---------------- last action status line
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_override("font", UiFont)
	status.add_theme_font_size_override("font_size", 15)
	status.add_theme_color_override("font_color", Color("#7ee7c4"))
	status.custom_minimum_size.y = 22
	page.add_child(status)

	# ---------------- bottom preset bar (reference-style)
	var preset_bar := PanelContainer.new()
	preset_bar.add_theme_stylebox_override("panel", make_box(Color("#17162b"), Color("#60456f"), 10, 12, 6))
	page.add_child(preset_bar)
	var pbox := HBoxContainer.new()
	pbox.add_theme_constant_override("separation", 5)
	preset_bar.add_child(pbox)
	for n in range(1, PRESET_COUNT + 1):
		var num: int = n
		var pl := Label.new()
		pl.text = "预设%d" % n
		pl.add_theme_font_override("font", UiFont)
		pl.add_theme_font_size_override("font_size", 14)
		pl.add_theme_color_override("font_color", Color("#c8c0df"))
		pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbox.add_child(pl)
		var save_b := _make_button("存", _save_preset.bind(num))
		save_b.custom_minimum_size = Vector2(34, 30)
		save_b.add_theme_font_size_override("font_size", 13)
		style_button(save_b, "micro")
		save_b.tooltip_text = "保存预设%d（当前作用层的完整穿着和下拉选择）" % n
		pbox.add_child(save_b)
		var use_b := _make_button("用", _load_preset.bind(num))
		use_b.custom_minimum_size = Vector2(34, 30)
		use_b.add_theme_font_size_override("font_size", 13)
		style_button(use_b, "micro")
		use_b.tooltip_text = "读取预设%d到当前作用层" % n
		pbox.add_child(use_b)
		var del_b := _make_button("删", _delete_preset.bind(num))
		del_b.custom_minimum_size = Vector2(34, 30)
		del_b.add_theme_font_size_override("font_size", 13)
		style_button(del_b, "pink_outline")
		del_b.tooltip_text = "删除预设%d" % n
		pbox.add_child(del_b)
		if n < PRESET_COUNT:
			var sg := Control.new()
			sg.custom_minimum_size.x = 7
			pbox.add_child(sg)
	var pspacer := Control.new()
	pspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pbox.add_child(pspacer)
	_preset_hint = Label.new()
	_preset_hint.text = "◀ ▶ 选款 · 点名字展开 · 已穿可直接换"
	_preset_hint.add_theme_font_override("font", UiFont)
	_preset_hint.add_theme_font_size_override("font_size", 13)
	_preset_hint.add_theme_color_override("font_color", Color("#928bae"))
	_preset_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pbox.add_child(_preset_hint)

func _refresh_from_actor() -> void:
	_apply_mode_effects()
	_refresh_row_selection()
	_refresh_workshop_summary()
	_update_status("已刷新当前%s层状态" % ("真实" if mode == MODE_REAL else "外观"))

func _select_category(cid: String) -> void:
	if not _cat_buttons.has(cid):
		return
	_cat = cid
	for key in _cat_buttons.keys():
		var b: Button = _cat_buttons[key]
		style_button(b, "pill_active" if key == cid else "quiet")
		b.add_theme_font_size_override("font_size", 17)
	_apply_filter()

func _row_category(key: String) -> String:
	for cid in W_CAT_KEYS.keys():
		if key in W_CAT_KEYS[cid]:
			return String(cid)
	return "all"

func _fill_column(_column: VBoxContainer, _specs: Array) -> void:
	# Kept as a no-op for old diagnostic callers; the new UI is one responsive grid.
	pass

func _add_row(spec: Dictionary) -> void:
	var key := String(spec["key"])
	var options: Array = spec["options"]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 68)
	card.add_theme_stylebox_override("panel", make_box(COL_CARD, COL_CARD_LINE, 11, 11, 6))
	_grid.add_child(card)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	card.add_child(line)
	var dot := Label.new()
	dot.text = "○"
	dot.custom_minimum_size.x = 18
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_font_override("font", UiFont)
	dot.add_theme_font_size_override("font_size", 18)
	dot.add_theme_color_override("font_color", Color("#7b76a1"))
	line.add_child(dot)

	var name_label := Label.new()
	name_label.text = String(W_SHORT_LABELS.get(key, spec["label"]))
	name_label.tooltip_text = String(spec["label"])
	name_label.custom_minimum_size.x = 122
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.add_theme_font_override("font", UiFont)
	name_label.add_theme_font_size_override("font_size", 17)
	name_label.add_theme_color_override("font_color", Color("#f3efff"))
	line.add_child(name_label)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.custom_minimum_size = Vector2(42, 42)
	prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_btn.add_theme_font_size_override("font_size", 18)
	style_button(prev_btn, "arrow")
	prev_btn.tooltip_text = "上一款（点中间名字可展开全部款式）"
	prev_btn.pressed.connect(_cycle_option.bind(key, -1))
	line.add_child(prev_btn)

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_theme_constant_override("separation", 0)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	center.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	center.tooltip_text = "点中间展开全部款式；◀ ▶ 可逐款切换"
	center.gui_input.connect(_on_option_label_input.bind(key))
	line.add_child(center)
	var option_label := Label.new()
	option_label.text = (String(options[0]["name"]) + " ▾") if not options.is_empty() else "▾"
	option_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	option_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	option_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	option_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	option_label.add_theme_font_override("font", UiFont)
	option_label.add_theme_font_size_override("font_size", 17)
	option_label.add_theme_color_override("font_color", COL_CYAN)
	center.add_child(option_label)
	var state_label := Label.new()
	state_label.visible = false
	state_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	state_label.clip_text = true
	state_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_label.add_theme_font_override("font", UiFont)
	state_label.add_theme_font_size_override("font_size", 13)
	state_label.add_theme_color_override("font_color", COL_MINT)
	center.add_child(state_label)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.custom_minimum_size = Vector2(42, 42)
	next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_btn.add_theme_font_size_override("font_size", 18)
	style_button(next_btn, "arrow")
	next_btn.tooltip_text = "下一款（点中间名字可展开全部款式）"
	next_btn.pressed.connect(_cycle_option.bind(key, 1))
	line.add_child(next_btn)

	var action_btn := Button.new()
	action_btn.text = "戴上"
	action_btn.custom_minimum_size = Vector2(78, 40)
	action_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action_btn.add_theme_font_size_override("font_size", 16)
	style_button(action_btn, "soft")
	action_btn.pressed.connect(_on_card_action.bind(key))
	line.add_child(action_btn)

	var aux_btn: Button = null
	if key == "eggs":
		aux_btn = _make_button("清空", _on_remove.bind(key))
		aux_btn.custom_minimum_size = Vector2(54, 40)
		aux_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		aux_btn.add_theme_font_size_override("font_size", 14)
		style_button(aux_btn, "pink_outline")
		aux_btn.visible = false
		aux_btn.tooltip_text = "取下当前层的全部跳蛋"
		line.add_child(aux_btn)

	var picker := OptionButton.new()
	picker.visible = false
	for option in options:
		picker.add_item(String(option["name"]))
	picker.item_selected.connect(_on_picker_selected.bind(key))
	card.add_child(picker)
	_style_picker_popup(picker)

	rows[key] = {"spec": spec, "picker": picker, "line": card, "card": card, "dot": dot,
		"short": name_label, "name": option_label, "state": state_label,
		"action": action_btn, "aux": aux_btn}

func _style_picker_popup(picker: OptionButton) -> void:
	var popup: PopupMenu = picker.get_popup()
	popup.add_theme_font_override("font", UiFont)
	popup.add_theme_font_size_override("font_size", 17)
	popup.add_theme_color_override("font_color", COL_TEXT)
	popup.add_theme_color_override("font_hover_color", Color("#ffe3a8"))
	popup.add_theme_color_override("font_disabled_color", COL_MUTED)
	popup.add_theme_stylebox_override("panel", make_box(Color("#17172e"), Color("#7461aa"), 10, 8, 8))
	popup.add_theme_stylebox_override("hover", make_box(Color("#30284f"), Color("#806ab8"), 7, 10, 6))
	popup.add_theme_constant_override("v_separation", 5)

func _on_option_label_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_open_option_popup(key)

func _open_option_popup(key: String) -> void:
	if not rows.has(key):
		return
	if _k9_paw_row_locked(key):
		notify("K9 前爪/后爪已锁定：只能整套卸下；只允许更换尾巴")
		return
	var r: Dictionary = rows[key]
	var picker: OptionButton = r["picker"]
	if picker.item_count <= 0:
		return
	var popup: PopupMenu = picker.get_popup()
	var label: Label = r["name"]
	var screen := get_viewport().get_visible_rect().size
	var w := 460
	var h := mini(520, picker.item_count * 37 + 26)
	var pos := label.get_global_rect().position + Vector2(0, label.get_global_rect().size.y + 4)
	var x := clampf(pos.x - 100.0, 12.0, maxf(12.0, screen.x - w - 12.0))
	var y := pos.y
	if y + h > screen.y - 12.0:
		y = maxf(12.0, label.get_global_rect().position.y - h - 4.0)
	popup.popup(Rect2i(Vector2i(int(x), int(y)), Vector2i(w, h)))

func _on_picker_selected(_index: int, key: String) -> void:
	if not rows.has(key):
		return
	if _k9_paw_row_locked(key):
		var picker_reset: OptionButton = rows[key]["picker"]
		var spec_reset: Dictionary = rows[key]["spec"]
		var worn_reset := _worn_option_index(key, spec_reset, _target_body())
		if worn_reset >= 0 and worn_reset < picker_reset.item_count:
			picker_reset.select(worn_reset)
		_sync_card(key)
		notify("K9 前爪/后爪已锁定：只能整套卸下；只允许更换尾巴")
		return
	_save_state()
	_sync_card(key)
	var picker: OptionButton = rows[key]["picker"]
	var spec: Dictionary = rows[key]["spec"]
	if picker.selected >= 0 and picker.selected < (spec["options"] as Array).size():
		var option: Dictionary = spec["options"][picker.selected]
		_update_status("已选择：%s · 点【戴上】或【换上】生效" % String(option["name"]))

func _cycle_option(key: String, delta: int) -> void:
	if not rows.has(key):
		return
	if _k9_paw_row_locked(key):
		notify("K9 前爪/后爪已锁定：只能整套卸下；只允许更换尾巴")
		return
	var picker: OptionButton = rows[key]["picker"]
	if picker.item_count <= 1:
		return
	var idx := posmod(picker.selected + delta, picker.item_count)
	picker.select(idx)
	_on_picker_selected(idx, key)

func _on_card_action(key: String) -> void:
	if not rows.has(key):
		return
	if key == "eggs":
		_on_wear(key)
		return
	if _k9_paw_row_locked(key):
		# 前/后爪在身时只读：按钮恒为整套卸下
		_on_remove(key)
		return
	var info := _row_worn_info(key)
	var picker: OptionButton = rows[key]["picker"]
	if int(info["index"]) >= 0 and int(info["index"]) == picker.selected:
		_on_remove(key)
	else:
		_on_wear(key)

func _row_worn_info(key: String) -> Dictionary:
	if not rows.has(key):
		return {"index": -1, "name": "", "active": false, "count": 0}
	var spec: Dictionary = rows[key]["spec"]
	var target = _target_body()
	if target == null:
		return {"index": -1, "name": "", "active": false, "count": 0}
	if key == "eggs":
		var slots: Array = target.egg_slots(&"")
		var n := 0
		var anus_n := 0
		var vag_n := 0
		for slot in slots:
			var it = target.binding_at(slot)
			if it != null and it.kind == Binding.Kind.VIBRATION_EGG:
				n += 1
				var site := String(it.egg_site)
				if site == "anus_inner":
					anus_n += 1
				elif site == "vagina_inner":
					vag_n += 1
		var bits: Array = []
		if anus_n > 0:
			bits.append("后庭内×%d" % anus_n)
		if vag_n > 0:
			bits.append("小穴内×%d" % vag_n)
		var capacity := Binding.EGG_SLOTS.size() - slots.size() + n
		var nm := ""
		if n > 0:
			nm = "%d/%d · %s" % [n, capacity, " ".join(bits)]
		return {"index": -1, "name": nm, "active": n > 0, "count": n, "capacity": capacity}
	var idx := _worn_option_index(key, spec, target)
	var nm2 := ""
	if idx >= 0 and idx < (spec["options"] as Array).size():
		nm2 = String(spec["options"][idx]["name"])
	return {"index": idx, "name": nm2, "active": idx >= 0, "count": 1 if idx >= 0 else 0}

func _sync_card(key: String) -> void:
	if not rows.has(key):
		return
	var r: Dictionary = rows[key]
	var spec: Dictionary = r["spec"]
	var options: Array = spec["options"]
	var picker: OptionButton = r["picker"]
	var idx: int = clampi(picker.selected, 0, maxi(0, options.size() - 1))
	var opt_name := String(options[idx]["name"]) if not options.is_empty() else ""
	var info := _row_worn_info(key)
	var active: bool = bool(info["active"])
	var worn_idx: int = int(info["index"])
	var worn_name: String = String(info["name"])
	var card: PanelContainer = r["card"]
	card.add_theme_stylebox_override("panel", make_box(COL_CARD_ON if active else COL_CARD, COL_PINK_LINE if active else COL_CARD_LINE, 11, 11, 6))
	var dot: Label = r["dot"]
	dot.text = "●" if active else "○"
	dot.add_theme_color_override("font_color", COL_MINT if active else Color("#7b76a1"))
	var option_label: Label = r["name"]
	option_label.text = opt_name + " ▾"
	option_label.tooltip_text = opt_name + "\n点名字展开全部款式；◀ ▶ 可逐款切换"
	var state_label: Label = r["state"]
	state_label.visible = active
	if key == "eggs":
		state_label.text = worn_name
	else:
		state_label.text = ("已穿：" + worn_name) if active else ""
	var action: Button = r["action"]
	if _is_k9_row(key) and _k9_enabled():
		# K9 三行联动：前/后爪在身时锁定，只允许换尾巴；任一行「卸下」都整套卸。
		var k9_info := _k9_set_info(_target_body())
		var k9_any: bool = int(k9_info["count"]) > 0
		var own_worn := false
		if key == "k9_front":
			own_worn = k9_info["front"] != null
		elif key == "k9_hind":
			own_worn = k9_info["hind"] != null
		else:
			own_worn = k9_info["tail"] != null
		if _k9_paw_row_locked(key):
			option_label.text = (worn_name if worn_name != "" else opt_name) + "（已锁定）"
			option_label.tooltip_text = "K9 前爪/后爪在身时锁定：只能整套卸下；尾巴可单独更换"
		action.disabled = false
		if key == "k9_tail" and own_worn and picker.selected != worn_idx:
			action.text = "换上"
			style_button(action, "gold")
			action.tooltip_text = "只更换 K9 尾巴（2/3/4 级），前爪、后爪保持不变"
		elif own_worn:
			action.text = "卸下"
			style_button(action, "pink")
			action.tooltip_text = "卸下 K9 整套（前爪、后爪、尾巴一起；强制卸除，无视锁）"
		else:
			action.text = "戴上"
			style_button(action, "soft")
			action.tooltip_text = ("补齐这一件 K9 部件" if k9_any else "一次戴上 K9 前爪、后爪、尾巴（按三行当前选择）")
	elif key == "eggs":
		var n: int = int(info["count"])
		var capacity: int = info.get("capacity", Binding.EGG_SLOTS.size())
		action.disabled = n >= capacity
		action.text = "已满" if action.disabled else "戴上"
		style_button(action, "soft")
		action.tooltip_text = "按当前选择的位置再戴一个跳蛋（最多 %d 个，可叠加）" % capacity
	else:
		action.disabled = false
		if active and worn_idx == idx:
			action.text = "取下"
			style_button(action, "pink")
			action.tooltip_text = "从当前作用层取下这一行的拘束"
		elif active:
			action.text = "换上"
			style_button(action, "gold")
			action.tooltip_text = "直接换成当前选中的款式（会先脱这一行原物）"
		else:
			action.text = "戴上"
			style_button(action, "soft")
			action.tooltip_text = "把当前选中的款式穿到当前作用层"
	var aux = r.get("aux")
	if aux is Button:
		(aux as Button).visible = key == "eggs" and active

func _sync_all_cards() -> void:
	for key in rows.keys():
		_sync_card(String(key))

func _on_search_changed(_text: String) -> void:
	_apply_filter()

func _apply_filter() -> void:
	_sync_neck_options()
	if _search_edit == null or not is_instance_valid(_search_edit) or _search_label == null:
		return
	var q := _search_edit.text.strip_edges().to_lower()
	var shown := 0
	var allowed: Array = []
	if _cat != "all" and W_CAT_KEYS.has(_cat):
		allowed = W_CAT_KEYS[_cat]
	# K9 rows follow the external community-mod switch (社区模组 → K9 收押).
	# While it is off they are not counted, not searchable and not shown.
	# K9 rows are offered on both layers while the community mod is on. On the
	# pure layer they drive the twin and make the character really crawl.
	var k9_on: bool = Options.k9_enabled
	var total := 0
	for key in rows:
		var r: Dictionary = rows[key]
		var spec: Dictionary = r["spec"]
		var is_k9: bool = String(key) in K9_ROW_KEYS
		if not is_k9 or k9_on:
			total += 1
		var hit: bool = q == ""
		if hit and _cat != "all":
			hit = key in allowed
		if not hit and q != "" and (q == "" or _cat == "all" or key in allowed):
			var hay := String(key) + " " + String(spec.get("label", ""))
			for option in spec["options"]:
				hay += " " + String(option.get("name", ""))
			hit = hay.to_lower().find(q) >= 0
		if is_k9 and not k9_on:
			hit = false
		if r.has("line") and r["line"] != null and is_instance_valid(r["line"]):
			(r["line"] as Control).visible = hit
		if hit:
			shown += 1
	_search_label.text = "%d / %d" % [shown, total]
	if _cat_buttons.has("all"):
		(_cat_buttons["all"] as Button).text = "全部(%d)" % total
	if _empty_label != null and is_instance_valid(_empty_label):
		_empty_label.visible = shown == 0


func _std(key: String, label: String, slot: StringName, options: Array, special := "") -> Dictionary:
	return {"key": key, "label": label, "slot": slot, "options": options, "special": special}

func _opts_grade(kinds: Array) -> Array:
	var list: Array = []
	for kind in kinds:
		list.append({"name": String(Binding.Traits.row(kind)["name"]), "kind": kind})
		list.append({"name": Binding.belt_name(kind, true), "kind": kind, "advanced": true})
		list.append({"name": Binding.belt_name(kind, false, true), "kind": kind, "navy": true})
	return list

func _ties(slot: StringName) -> Array:
	var kinds := [Binding.kind_for(slot)]
	kinds.append(Binding.kind_for(slot, Binding.Family.ROPE))
	return _opts_grade(kinds)

func _opts_base() -> Array:
	return _ties(&"wrist")

func _opts_fine() -> Array:
	return _ties(&"fingers")

func _named(kinds: Array) -> Array:
	var choices := []
	for kind in kinds:
		var data := Binding.Traits.row(kind)
		choices.append({"name": data.name, "kind": kind})
		if data.has("dildo_name"):
			choices.append({"name": data.dildo_name, "kind": kind, "dildo": true})
	return choices

# Keep the old preset indices stable. Newly registered mouth pieces follow them.
func _mouth_options() -> Array:
	var kinds := Binding.CHOICES_BY_SLOT[&"mouth"].duplicate()
	var opener := kinds.find(Binding.Kind.OPENER)
	kinds.remove_at(opener)
	kinds.insert(kinds.find(Binding.Kind.X_GAG) + 1, Binding.Kind.OPENER)
	var wad := kinds.find(Binding.Kind.CLOTH_WAD)
	kinds.remove_at(wad)
	kinds.insert(kinds.find(Binding.Kind.OPENER) + 1, Binding.Kind.CLOTH_WAD)
	var plug := kinds.find(Binding.Kind.MOUTH_PLUG)
	kinds.remove_at(plug)
	kinds.insert(kinds.find(Binding.Kind.CLOTH_WAD) + 1, Binding.Kind.MOUTH_PLUG)
	return _named(kinds)

func _neck_options() -> Array:
	var kinds := []
	for kind in Binding.Kind.values():
		if Binding.Traits.row(kind).family != Binding.Family.COLLAR: continue
		if kind == Binding.Kind.SHOCK_COLLAR and not Options.shock_collar_enabled: continue
		kinds.append(kind)
	return _opts_grade(kinds)

func _sync_neck_options() -> void:
	if not rows.has("neck"): return
	var row: Dictionary = rows.neck
	var options: Array = row.spec.options
	if (options.back().kind == Binding.Kind.SHOCK_COLLAR) == Options.shock_collar_enabled: return
	var picker: OptionButton = row.picker
	var selected := picker.selected
	row.spec.options = _neck_options()
	picker.clear()
	for option in row.spec.options: picker.add_item(option.name)
	picker.select(selected if selected < picker.item_count else 0)
	_sync_card("neck")

func _arm_options() -> Array:
	var kinds := [Binding.kind_for(&"armbinder")]
	kinds.append_array(Binding.CHOICES_BY_SLOT[&"armbinder"])
	for kind in Binding.Kind.values():
		if Binding.Traits.of(kind, "prayer_sleeve"): kinds.append(kind)
	return _named(kinds)

func _suits() -> Array:
	return _named(Binding.Kind.values().filter(func(kind): return Binding.Traits.of(kind, "full_suit") > 0))

func _inserts() -> Array:
	return _named(Binding.Kind.values().filter(func(kind): return Binding.Traits.of(kind, "insert_pulse") > 0))

func _pull_options() -> Array:
	var choices := []
	for level in Binding.BEAD_SIZES:
		choices.append({"name": "拉珠·" + Binding.BEAD_SIZES[level].label, "kind": Binding.Kind.BEADS, "level": level})
	choices.append({"name": "肛钩（需项圈/腕绳）", "kind": Binding.Kind.ANAL_HOOK, "level": 3})
	return choices

func _k9_paw_options(kind: int) -> Array:
	var list: Array = []
	var base := "K9 前爪套" if kind == Binding.Kind.K9_FRONT else "K9 后爪套"
	for spec in [Binding.K9Catalog.LIGHT, Binding.K9Catalog.STANDARD, Binding.K9Catalog.PLUS]:
		var suffix := String((Binding.K9Catalog.PAWS[spec] as Dictionary).get("suffix", ""))
		list.append({"name": base + suffix, "kind": kind, "k9_spec": spec})
	return list

func _left_catalog() -> Array:
	var rows: Array = []
	rows.append({"header": "头颈"})
	var mouth_options := _mouth_options()
	rows.append(_std("mouth", "口部", &"mouth", mouth_options))
	rows.append(_std("muzzle", "口套", Binding.MUZZLE, [
		{"name": "口套（需马具口球）", "kind": Binding.Kind.MUZZLE},
	], "muzzle"))
	rows.append(_std("eyes", "眼部", &"eyes", [{"name": "皮革眼罩", "kind": Binding.Kind.BLINDFOLD}]))
	rows.append(_std("neck", "颈部", &"neck", _neck_options()))
	rows.append({"header": "手臂"})
	rows.append(_std("armbinder", "单手套/拘束衣", &"armbinder", _arm_options(), "armbinder"))
	rows.append(_std("mid_upper_arm", "大臂上侧", &"mid_upper_arm", _opts_base()))
	rows.append(_std("above_elbow", "手肘上方", &"above_elbow", _opts_base()))
	rows.append(_std("below_elbow", "手肘下方", &"below_elbow", _opts_base()))
	rows.append(_std("mid_forearm", "小臂中间", &"mid_forearm", _opts_base()))
	var wrist: Array = [{"name": "手铐", "kind": Binding.Kind.HANDCUFFS}]
	wrist.append_array(_opts_base())
	rows.append(_std("wrist", "手腕", &"wrist", wrist))
	rows.append(_std("palm", "手掌", &"palm", _opts_fine()))
	var fingers := _opts_fine()
	fingers.append({"name": "手指铐", "kind": Binding.Kind.FINGER_CUFFS})
	rows.append(_std("fingers", "手指", &"fingers", fingers))
	rows.append(_std("tape", "双手胶带", &"tape_left", _named([Binding.kind_for(Binding.TAPE_HANDS[0]), Binding.kind_for(Binding.TAPE_OUTER)]), "tape"))
	return rows

func _right_catalog() -> Array:
	var rows: Array = []
	rows.append({"header": "躯干"})
	rows.append(_std("suit", "全身", &"suit", _suits()))
	# The chest row is the one place where leather and rope share a slot. Leather
	# belts keep their own grades; the chest rope follows the worn upper rope
	# (same grade and colour as the set that anchors it) instead of offering
	# three independent grades.
	var chest_options := _opts_base().slice(0, 3)
	chest_options[0]["name"] = "普通皮革胸带（红）"
	chest_options[1]["name"] = "高级皮革胸带（黑）"
	chest_options[2]["name"] = "强化皮革胸带（蓝）"
	chest_options.append({"name": "胸绳（随上身绳缚）", "kind": Binding.Kind.ROPE, "follow_upper": true})
	rows.append(_std("chest", "胸部胸带/胸绳", &"nipples", chest_options, "chest"))
	rows.append(_std("ring", "乳环", &"nipples", _named(Binding.CHOICES_BY_SLOT[&"nipples"]), "ring"))
	var upper_combos: Array = [
		{"name": "箱式＋日式后缚", "front": Upper.Front.BOX, "back": Upper.Back.JAPANESE},
		{"name": "箱式＋直臂缚", "front": Upper.Front.BOX, "back": Upper.Back.STRAIGHT},
		{"name": "箱式＋后手观音缚", "front": Upper.Front.BOX, "back": Upper.Back.PRAYER},
		{"name": "日式前缚＋日式后缚", "front": Upper.Front.JAPANESE, "back": Upper.Back.JAPANESE},
		{"name": "日式前缚＋直臂缚", "front": Upper.Front.JAPANESE, "back": Upper.Back.STRAIGHT},
		{"name": "日式前缚＋后手观音缚", "front": Upper.Front.JAPANESE, "back": Upper.Back.PRAYER},
	]
	# Six ties × three fittings. Order is combo-major so v1 files (six plain ties)
	# migrate with index = old * 3, which is exactly the 2级·普通·浅棕 choice.
	var upper_options: Array = []
	for combo in upper_combos:
		for grade in [2, 3, 4]:
			upper_options.append({
				"name": "%s（%d级·%s·%s）" % [combo["name"], grade, Binding.BELT_GRADES[grade - 2], ROPE_COLORS[grade - 2]],
				"front": combo["front"], "back": combo["back"], "grade": grade,
			})
	rows.append(_std("upper", "上身绳缚", &"", upper_options, "upper"))
	rows.append({"header": "双腿"})
	var thigh_root := _opts_base()
	thigh_root.append({"name": "腿环", "kind": Binding.Kind.GARTER})
	rows.append(_std("thigh_root", "大腿根", &"thigh_root", thigh_root))
	rows.append(_std("mid_thigh", "大腿中部", &"mid_thigh", _opts_base()))
	rows.append(_std("above_knee", "膝盖上方", &"above_knee", _opts_base()))
	rows.append(_std("below_knee", "膝盖下方", &"below_knee", _opts_base()))
	rows.append(_std("mid_calf", "小腿中间", &"mid_calf", _opts_base()))
	var ankle := _opts_base()
	for kind in Binding.CUFFS_BY_SLOT[&"ankle"]:
		ankle.append({"name": String(Binding.Traits.row(kind)["name"]), "kind": kind})
		if Binding.Traits.of(kind, "upgradable"):
			ankle.append({"name": Binding.belt_name(kind, true), "kind": kind, "advanced": true})
			ankle.append({"name": Binding.belt_name(kind, false, true), "kind": kind, "navy": true})
	rows.append(_std("ankle", "脚踝", &"ankle", ankle))
	rows.append(_std("sole", "脚掌", &"sole", _opts_fine()))
	var toes := _opts_fine()
	toes.append({"name": "趾铐", "kind": Binding.Kind.TOE_CUFFS})
	rows.append(_std("toes", "脚趾", &"toes", toes))
	rows.append(_std("footwear", "鞋履", &"footwear", [{"name": "高跟鞋", "kind": Binding.Kind.HIGH_HEELS}]))
	rows.append(_std("crotch", "股间", &"vagina_outer",
		_ties(&"vagina_outer"), "crotch"))
	rows.append(_std("chastity", "贞操带", Binding.CHASTITY, [
		{"name": "贞操带（普通）", "kind": Binding.Kind.CHASTITY_BELT},
		{"name": "贞操带（高级）", "kind": Binding.Kind.CHASTITY_BELT, "advanced": true},
		{"name": "贞操带（强化）", "kind": Binding.Kind.CHASTITY_BELT, "navy": true},
	], "chastity"))
	rows.append({"key": "eggs", "label": "跳蛋（可叠加）", "special": "eggs", "options": [
		{"name": "后庭内", "site": &"anus_inner"},
		{"name": "小穴内", "site": &"vagina_inner"},
	]})
	rows.append(_std("beads", "后庭内（拉珠/肛钩）", Binding.BEADS, _pull_options(), "pull"))
	rows.append(_std("wand", "震动棒（大腿根）", Binding.WAND, [
		{"name": "震动棒（3级）", "kind": Binding.Kind.WAND, "level": 3},
		{"name": "震动棒（4级）", "kind": Binding.Kind.WAND, "level": 4},
	], "wand"))
	rows.append(_std("insert", "插入式震动棒", Binding.INSERT, _inserts(), "insert"))
	# K9 收押 (community mod). The rows are always built so the gate can be
	# re-evaluated on refresh, but they are only shown while Options.k9_enabled
	# is true; see _apply_filter(), _snapshot_state() and _restore_snapshot().
	rows.append(_std("k9_front", "K9 前爪套", &"armbinder", _k9_paw_options(Binding.Kind.K9_FRONT), "k9_front"))
	rows.append(_std("k9_hind", "K9 后爪套", &"thigh_root", _k9_paw_options(Binding.Kind.K9_HIND), "k9_hind"))
	rows.append(_std("k9_tail", "K9 尾巴（后庭内）", &"", [
		{"name": "K9 尾巴（2级）", "kind": Binding.Kind.K9_TAIL, "level": 2},
		{"name": "K9 尾巴（3级）", "kind": Binding.Kind.K9_TAIL, "level": 3},
		{"name": "K9 尾巴（4级）", "kind": Binding.Kind.K9_TAIL, "level": 4},
	], "k9_tail"))
	return rows

# ---------------------------------------------------------------- actions

func _is_k9_row(key: String) -> bool:
	return key in K9_ROW_KEYS

func _k9_enabled() -> bool:
	return actor != null and Options.k9_enabled

func _k9_target_enabled(target) -> bool:
	return actor != null and target != null and Options.k9_enabled and (target == actor.body or target == actor.cosmetic_body)

# Real-body K9 parts actually worn. Kind-checked, so a normal sleeve in the
# armbinder slot is never mistaken for a K9 paw.
func _k9_set_info(target) -> Dictionary:
	var front = null
	var hind = null
	var tail = null
	if target != null:
		var f = target.binding_at(&"armbinder")
		if f != null and int(f.kind) == int(Binding.Kind.K9_FRONT):
			front = f
		var h = target.binding_at(&"thigh_root")
		if h != null and int(h.kind) == int(Binding.Kind.K9_HIND):
			hind = h
		for slot in Binding.EGG_SLOTS:
			var item = target.binding_at(slot)
			if item != null and int(item.kind) == int(Binding.Kind.K9_TAIL):
				tail = item
				break
	return {"front": front, "hind": hind, "tail": tail,
		"count": (1 if front != null else 0) + (1 if hind != null else 0) + (1 if tail != null else 0)}

# The K9 portrait host (mods/k9/ending.gd) is only installed when the run has
# the K9 收押 term. The workshop can fit K9 on either layer in any run, so keep
# the standalone K9 portrait card attached whenever the displayed K9 body wears
# K9 parts. When the official host already added its card, this is a no-op.
func _on_body_equipment_changed() -> void:
	_k9_portrait_sync()

func _k9_portrait_sync() -> void:
	if actor == null or actor.body == null or not is_instance_valid(actor.body):
		return
	var target = actor.k9_portrait_body() if actor.has_method("k9_portrait_body") else actor.body
	if target == null or int(_k9_set_info(target)["count"]) == 0:
		return
	var host = _k9_portrait_host()
	if host == null or host.get_node_or_null("K9Portrait") != null:
		return
	# In a run with the K9 收押 term, official ending.gd adds its own card in a
	# deferred watch queued when the player was created. Let it run first (one
	# deferred retry) so the workshop never creates a second K9Portrait.
	if actor.get_node_or_null("K9Ending") != null and not _k9_portrait_deferred:
		_k9_portrait_deferred = true
		_k9_portrait_sync.call_deferred()
		return
	_k9_portrait_deferred = false
	_ensure_k9_portrait(host)

func _k9_portrait_host():
	if actor == null:
		return null
	var parent = actor.get_parent()
	if parent == null:
		return null
	var panel = parent.get_node_or_null("Overlay/Location/CommandPanel")
	if panel == null or panel.get("portrait") == null:
		return null
	return panel.portrait

func _ensure_k9_portrait(host) -> void:
	if host == null:
		return
	if host.get_node_or_null("K9Portrait") != null:
		return
	var card = preload("res://mods/k9/portrait.gd").new()
	# Only used for ending.matches(); without the K9 term it is always false.
	var stand_in = preload("res://mods/k9/ending.gd").new()
	card.panel = actor.get_parent().get_node("Overlay/Location/CommandPanel")
	card.actor = actor
	card.ending = stand_in
	card.tree_exited.connect(func():
		if is_instance_valid(stand_in):
			stand_in.free()
	)
	host.add_child(card)

# Front/hind paw rows are read-only once that paw is worn: only the tail may
# be swapped; a missing part may still be filled in, and any row can unload
# the whole set.
func _k9_paw_row_locked(key: String) -> bool:
	if key != "k9_front" and key != "k9_hind":
		return false
	if not _k9_enabled():
		return false
	var info := _k9_set_info(_target_body())
	return info["front"] != null if key == "k9_front" else info["hind"] != null

# Force-remove the worn K9 trio as one action. Locks are not consulted (the
# console forces removal everywhere); other gear in those slots is untouched.
func _erase_k9_set(target) -> bool:
	if target == null:
		return false
	var removed := false
	var front = target.binding_at(&"armbinder")
	if front != null and int(front.kind) == int(Binding.Kind.K9_FRONT):
		target.erase_equipment(&"armbinder", &"")
		removed = true
	var hind = target.binding_at(&"thigh_root")
	if hind != null and int(hind.kind) == int(Binding.Kind.K9_HIND):
		target.erase_equipment(&"thigh_root", &"")
		removed = true
	for slot in Binding.EGG_SLOTS:
		var tail = target.binding_at(slot)
		if tail != null and int(tail.kind) == int(Binding.Kind.K9_TAIL):
			target.erase_equipment(slot, &"")
			removed = true
	if removed:
		target.settle_equipment()
	return removed

# First K9 wear installs the whole trio (front, hind, tail) from the three row
# pickers. Every precheck runs before anything is erased; a failed fit rolls
# the partially installed K9 parts back so no lone paw is left behind.
func _wear_k9_set(target) -> String:
	if target == null:
		return "当前没有可作用的身体"
	var chosen := {}
	for row_key in K9_ROW_KEYS:
		if not rows.has(row_key):
			return "K9 部件行缺失"
		var picker: OptionButton = rows[row_key]["picker"]
		var options: Array = rows[row_key]["spec"]["options"]
		if picker.selected < 0 or picker.selected >= options.size():
			return "K9 选项无效"
		chosen[row_key] = options[picker.selected]
	var front_reason: String = _k9_paw_precheck(target, chosen["k9_front"], rows["k9_front"]["spec"])
	if front_reason != "":
		return front_reason
	var hind_reason: String = _k9_paw_precheck(target, chosen["k9_hind"], rows["k9_hind"]["spec"])
	if hind_reason != "":
		return hind_reason
	var tail_reason: String = _k9_tail_precheck(target)
	if tail_reason != "":
		return tail_reason
	var ok_front: bool = _wear_option(rows["k9_front"]["spec"], chosen["k9_front"], target)
	var ok_hind: bool = ok_front and _wear_option(rows["k9_hind"]["spec"], chosen["k9_hind"], target)
	var ok_tail: bool = ok_front and ok_hind and _wear_option(rows["k9_tail"]["spec"], chosen["k9_tail"], target)
	if not (ok_front and ok_hind and ok_tail):
		_erase_k9_set(target)
		return "未能全部装配（冲突或槽位不允许），已回滚"
	return ""

# Official K9 rules (mods/k9/actions.gd::conflicts) decide whether a paw could
# be fitted after the gear this row owns is removed. Runs before anything is
# erased, so a refused K9 swap keeps the old item.
func _k9_paw_precheck(target, option: Dictionary, spec: Dictionary) -> String:
	if target == null:
		return "当前没有可作用的身体"
	var suit_reason := _k9_suit_guard(target)
	if suit_reason != "":
		return suit_reason
	var kind := int(option.get("kind", -1))
	var slot := StringName(spec.get("slot", &""))
	if target.is_worn(Binding.SUIT_FRONT):
		return "全身衣已覆盖身体，无法佩戴 K9 爪套"
	var probe: Dictionary = (target._worn as Dictionary).duplicate()
	if slot == &"armbinder":
		probe.erase(&"armbinder")
		probe.erase(Binding.JACKET_UPPER)
		probe.erase(Binding.JACKET_WRIST)
	else:
		probe.erase(slot)
	if K9Actions.conflicts(kind, probe):
		if kind == Binding.Kind.K9_FRONT:
			return "K9 前爪与手臂/手部/肩部/上身的其它拘束冲突；先脱下这些拘束"
		return "K9 后爪与腿部其它拘束（大腿/膝盖/小腿）冲突；先脱下这些拘束"
	return ""

func _k9_tail_precheck(target) -> String:
	if target == null:
		return "当前没有可作用的身体"
	var suit_reason := _k9_suit_guard(target)
	if suit_reason != "":
		return suit_reason
	if target.blocked_by_chastity(&"anus_inner") or target.covered_by_suit(&"anus_inner"):
		return "贞操带/全身衣挡住了后庭，无法佩戴 K9 尾巴"
	var has_tail := false
	for slot in Binding.EGG_SLOTS:
		var item = target.binding_at(slot)
		if item != null and item.kind == Binding.Kind.K9_TAIL:
			has_tail = true
	if not has_tail and target.egg_slots(&"").size() >= Binding.EGG_SLOTS.size():
		return "跳蛋槽已满（3 个都被占用）；先清掉一个再戴 K9 尾巴"
	return ""

# K9 cannot share the character with a full-body suit. The twin's own suit is
# caught by the existing checks; in pure mode also refuse to add appearance K9
# while the real body wears a suit (K9 and suit would render as one character).
func _k9_suit_guard(target) -> String:
	if actor == null or target == null:
		return ""
	if target != actor.body and actor.body != null and actor.body.is_worn(Binding.SUIT_FRONT):
		return "真实身体穿着全身衣：K9 与全身衣不能共存，请先脱下全身衣"
	return ""

func _erase_row(spec: Dictionary, target = null) -> void:
	if target == null:
		target = _target_body()
	var special := String(spec.get("special", ""))
	match special:
		"tape":
			for slot in [Binding.TAPE_HANDS[0], Binding.TAPE_HANDS[1], Binding.TAPE_OUTER]:
				target.erase_equipment(slot, &"")
		"chest":
			target.erase_equipment(target.chest_belt_slot(), &"")
		"ring":
			var ring = target.binding_at(&"nipples")
			if ring != null and ring.trait_of("nipple_ring"):
				target.erase_equipment(&"nipples", &"")
		"upper":
			if target.upper_rope:
				target.erase_upper_rope(true)
		"crotch":
			target.erase_equipment(&"vagina_outer", &"")
		"eggs":
			for slot in Binding.EGG_SLOTS:
				var egg = target.binding_at(slot)
				if egg != null and egg.kind == Binding.Kind.VIBRATION_EGG:
					target.erase_equipment(slot, &"")
		"armbinder", "k9_front":
			var sleeve = target.binding_at(&"armbinder")
			if sleeve != null and int(sleeve.kind) == int(Binding.Kind.JACKET):
				target.erase_equipment(Binding.JACKET_UPPER, &"")
				target.erase_equipment(Binding.JACKET_WRIST, &"")
			target.erase_equipment(&"armbinder", &"")
		"k9_tail":
			for slot in Binding.EGG_SLOTS:
				var k9_tail = target.binding_at(slot)
				if k9_tail != null and int(k9_tail.kind) == int(Binding.Kind.K9_TAIL):
					target.erase_equipment(slot, &"")
		"chastity":
			target.erase_equipment(Binding.CHASTITY, &"")
		"pull":
			target.erase_equipment(Binding.BEADS, &"")
		"wand":
			target.erase_equipment(Binding.WAND, &"")
		"insert":
			target.erase_equipment(Binding.INSERT, &"")
		"muzzle":
			target.erase_equipment(Binding.MUZZLE, &"")
		_:
			target.erase_equipment(spec.get("slot", &""), &"")
	target.settle_equipment()

func _on_wear(key: String) -> void:
	if not rows.has(key): return
	var entry: Dictionary = rows[key]
	var spec: Dictionary = entry["spec"]
	if _is_k9_row(key):
		if not Options.k9_enabled:
			notify("K9 收押模组未启用（标题页 → 社区模组 → K9 收押）")
			return
		var k9_info := _k9_set_info(_target_body())
		if int(k9_info["count"]) == 0:
			# 三行联动：初始佩戴一次戴齐前爪、后爪、尾巴
			var set_error := _wear_k9_set(_target_body())
			_after_change(("已戴上 K9 三件套（前爪、后爪、尾巴）") if set_error == "" else ("无法戴上 K9 三件套：" + set_error))
			return
		if _k9_paw_row_locked(key):
			notify("K9 前爪/后爪已锁定：只能整套卸下；只允许更换尾巴")
			return
	var picker: OptionButton = entry["picker"]
	var options: Array = spec["options"]
	if picker.selected < 0 or picker.selected >= options.size(): return
	var option: Dictionary = options[picker.selected]
	# NOTE: we deliberately do not call the old strict-mode pre-filter here.
	# Our complete catalog stays selectable; the fitting reports success/failure
	# with real state feedback below (like the original 原版覆盖规则 mode).
	var ok := _wear_option(spec, option)
	_after_change(("已穿上：" + String(option["name"])) if ok else "无法穿上：" + _wear_failure_reason(spec, option, _target_body()))

func _wear_failure_reason(spec: Dictionary, option: Dictionary, target) -> String:
	# Our catalog never hides a type just because it currently cannot fit; give
	# the specific prerequisite instead of a blanket "failed".
	var special := String(spec.get("special", ""))
	if target != null and special != "k9_front" and special != "k9_hind" and special != "k9_tail":
		var guard_slot := StringName(spec.get("slot", &""))
		if guard_slot == &"armbinder" or guard_slot == &"thigh_root":
			var guard_item = target.binding_at(guard_slot)
			if guard_item != null and (int(guard_item.kind) == int(Binding.Kind.K9_FRONT) or int(guard_item.kind) == int(Binding.Kind.K9_HIND)):
				return "K9 前爪/后爪在身时锁定：请先在 K9 行整套卸下，再换其他拘束"
	if special == "k9_front" or special == "k9_hind":
		var k9_reason := _k9_paw_precheck(target, option, spec)
		if k9_reason != "":
			return k9_reason
		return "K9 爪套未能装配（该槽被占用或当前状态不允许）"
	if special == "k9_tail":
		var tail_reason := _k9_tail_precheck(target)
		if tail_reason != "":
			return tail_reason
		return "K9 尾巴未能装配（后庭位被占用或当前状态不允许）"
	if special == "muzzle" and not target.has_harness_gag():
		return "口套需要先戴马具口球（与口套同等级）"
	if special == "chest" and int(option.get("kind", -1)) == int(Binding.Kind.ROPE) and not target.can_equip_chest_rope():
		return "胸绳需要先有上身绳缚（两侧胸锚点）；先穿好上身绳缚再试"
	if special == "pull" and int(option.get("kind", Binding.Kind.BEADS)) == int(Binding.Kind.ANAL_HOOK) and not target.has_hook_anchor():
		return "肛钩需要项圈或腕部绳缚作为锚点"
	if special == "wand" and target.is_worn(Binding.CHASTITY):
		return "贞操带阻挡震动棒"
	return "与已有拘束冲突或需要前置条件（口套→先穿马具口球；胸绳→先有上身绳缚；肛钩→项圈或腕绳；震动棒→大腿根可戴腿环）；先脱下冲突件再试"

func _wear_option(spec: Dictionary, option: Dictionary, target = null) -> bool:
	if option.get("kind") == Binding.Kind.SHOCK_COLLAR and not Options.shock_collar_enabled: return false
	if target == null:
		target = _target_body()
	if target == null:
		return false
	var special := String(spec.get("special", ""))
	if special == "k9_front" or special == "k9_hind" or special == "k9_tail":
		# K9 is available on either layer (real body or the pure-appearance twin).
		if not Options.k9_enabled or (target != actor.body and target != actor.cosmetic_body):
			return false
	else:
		# While a K9 paw sits in its slot, the ordinary sleeve/garter rows must
		# not quietly replace it: old gear is removed only as a whole K9 set.
		if target != null:
			var guard_slot := StringName(spec.get("slot", &""))
			if guard_slot == &"armbinder" or guard_slot == &"thigh_root":
				var guard_item = target.binding_at(guard_slot)
				if guard_item != null and (int(guard_item.kind) == int(Binding.Kind.K9_FRONT) or int(guard_item.kind) == int(Binding.Kind.K9_HIND)):
					return false
	var real: bool = target == actor.body
	var previous_free_kinds: bool = target.free_kinds
	if real:
		# Real workshop mode is an explicit fitting surface: let any catalogued
		# material be applied for this call, then restore normal material rules.
		target.free_kinds = true
	var ok := false
	match special:
		"eggs":
			ok = StringName(target.equip_egg(option["site"])) != &""
		"upper":
			var had_chest := false
			if target.upper_rope:
				var old_chest = target.binding_at(target.chest_belt_slot())
				had_chest = old_chest != null and old_chest.is_chest_rope
				# Drop the old set without a generic refresh in between: mid-swap the
				# arm anchors are gone, so refresh would detach an independent chest
				# rope before the replacement set can hold it again.
				target.erase_upper_rope(true)
				target.upper_rope = null
				target.upper_back_method = -1
			var grade := int(option.get("grade", 2))
			target.equip_upper_rope(int(option["front"]), int(option["back"]), grade, 1.0)
			ok = target.upper_rope != null and int(target.upper_rope.front) == int(option["front"]) and int(target.upper_rope.back) == int(option["back"]) and int(target.upper_rope.grade) == grade
			if ok and had_chest:
				# A worn chest rope follows the new upper rope's grade and colour.
				var chest_now = target.binding_at(target.chest_belt_slot())
				if chest_now != null and chest_now.is_chest_rope and int(chest_now.level) != grade:
					target.equip_binding(&"nipples", Binding.Kind.ROPE, false, false, grade >= 3, grade >= 4)
		"tape":
			_erase_row(spec, target)
			var kind := int(option["kind"])
			var slot: StringName = Binding.TAPE_HANDS[0] if kind == Binding.Kind.TAPE_SEPARATE else Binding.TAPE_OUTER
			target.equip_binding(slot, kind)
			ok = target.is_worn(slot)
		"pull":
			_erase_row(spec, target)
			var pull_kind := int(option.get("kind", Binding.Kind.BEADS))
			var pull_level := int(option.get("level", 3))
			target.equip_beads(pull_level, false, pull_kind)
			var pull_item = target.binding_at(Binding.BEADS)
			ok = pull_item != null and int(pull_item.kind) == pull_kind and (pull_kind != int(Binding.Kind.BEADS) or int(pull_item.level) == pull_level)
		"wand":
			_erase_row(spec, target)
			var wand_level := int(option.get("level", 3))
			target.equip_wand(-1, wand_level, false)
			var wand_item = target.binding_at(Binding.WAND)
			ok = wand_item != null and int(wand_item.kind) == int(Binding.Kind.WAND) and int(wand_item.level) == wand_level
		"insert":
			_erase_row(spec, target)
			target.equip_insert(-1, false, option.kind)
			var insert_item = target.binding_at(Binding.INSERT)
			ok = insert_item != null and insert_item.kind == option.kind
		"k9_front", "k9_hind":
			# Only reachable while the K9 community mod is on; the row is hidden
			# otherwise. Precheck first so a refused swap never strips old gear.
			if Options.k9_enabled and _k9_paw_precheck(target, option, spec) == "":
				_erase_row(spec, target)
				var paw_kind := int(option.get("kind", -1))
				var paw_spec := String(option.get("k9_spec", ""))
				var paw := Binding.new(paw_kind, 0, false, paw_spec)
				var paw_slot := StringName(spec.get("slot", &""))
				if target.commit_binding(paw_slot, paw):
					var paw_item = target.binding_at(paw_slot)
					ok = paw_item != null and int(paw_item.kind) == paw_kind and String(paw_item.k9_spec) == paw_spec
		"k9_tail":
			if Options.k9_enabled and _k9_tail_precheck(target) == "":
				_erase_row(spec, target)
				var tail_level := int(option.get("level", 2))
				var tail := Binding.new(Binding.Kind.K9_TAIL, tail_level)
				tail.egg_site = &"anus_inner"
				tail.motor.configure(target.motor_tier(tail_level - 1))
				for cand in Binding.EGG_SLOTS:
					if target.is_worn(cand):
						continue
					if target.commit_binding(cand, tail):
						var tail_item = target.binding_at(cand)
						ok = tail_item != null and int(tail_item.kind) == int(Binding.Kind.K9_TAIL) and int(tail_item.level) == tail_level
						break
		_:
			_erase_row(spec, target)
			var kind := int(option["kind"])
			var advanced := bool(option.get("advanced", false))
			var navy := bool(option.get("navy", false))
			if special == "chest" and bool(option.get("follow_upper", false)):
				# A chest rope is not an independent grade: copy the worn upper
				# rope's grade (2/3/4 -> plain/advanced/navy), so colour matches too.
				var upper = target.upper_rope
				advanced = upper != null and int(upper.grade) >= 3
				navy = upper != null and int(upper.grade) >= 4
			target.equip_binding(StringName(spec["slot"]), kind, bool(option.get("dildo", false)), false, advanced, navy)
			# A chest rope/belt moves beside the nipple ring; check where it actually went.
			var check_slot: StringName = target.chest_belt_slot() if special == "chest" else StringName(spec["slot"])
			var item = target.binding_at(check_slot)
			ok = item != null and int(item.kind) == kind and (not bool(option.get("dildo", false)) or item.dildo_gag) and (not advanced or item.advanced) and (not navy or item.navy)
			if special == "chest" and bool(option.get("follow_upper", false)):
				ok = ok and target.upper_rope != null and item != null and int(item.level) == int(target.upper_rope.grade)
	if real:
		target.free_kinds = previous_free_kinds
	target.settle_equipment()
	return ok

# ---------------------------------------------------------------- persistence

func _item_matches_option(item, option: Dictionary, check_dildo := false) -> bool:
	if item == null: return false
	if int(item.kind) != int(option.get("kind", -1)): return false
	if option.has("k9_spec") and String(item.k9_spec) != String(option["k9_spec"]): return false
	if bool(item.advanced) != bool(option.get("advanced", false)): return false
	if bool(item.navy) != bool(option.get("navy", false)): return false
	if check_dildo and bool(item.dildo_gag) != bool(option.get("dildo", false)): return false
	return true

# Maps what a body actually wears back to the panel option that produced it.
func _worn_option_index(key: String, spec: Dictionary, target = null) -> int:
	if target == null:
		target = _target_body()
	if target == null:
		return -1
	var special := String(spec.get("special", ""))
	var options: Array = spec["options"]
	if special == "eggs":
		return -1
	if special == "upper":
		if target.upper_rope == null: return -1
		for i in options.size():
			var option: Dictionary = options[i]
			if int(option["front"]) == int(target.upper_rope.front) and int(option["back"]) == int(target.upper_rope.back) and int(option.get("grade", 2)) == int(target.upper_rope.grade):
				return i
		return -1
	if special == "tape":
		for i in options.size():
			var option: Dictionary = options[i]
			var kind := int(option["kind"])
			var slot: StringName = Binding.TAPE_HANDS[0] if kind == Binding.Kind.TAPE_SEPARATE else Binding.TAPE_OUTER
			if target.is_worn(slot): return i
		return -1
	if special == "pull":
		var pull_item = target.binding_at(Binding.BEADS)
		if pull_item == null: return -1
		for i in options.size():
			var option: Dictionary = options[i]
			if int(pull_item.kind) == int(option.get("kind", Binding.Kind.BEADS)) and (int(option.get("kind", Binding.Kind.BEADS)) != int(Binding.Kind.BEADS) or int(pull_item.level) == int(option.get("level", 3))):
				return i
		return -1
	if special == "wand":
		var wand_item = target.binding_at(Binding.WAND)
		if wand_item == null or int(wand_item.kind) != int(Binding.Kind.WAND): return -1
		for i in options.size():
			if int(wand_item.level) == int(options[i].get("level", 3)): return i
		return -1
	if special == "insert":
		var insert_item = target.binding_at(Binding.INSERT)
		for i in options.size():
			if insert_item != null and insert_item.kind == options[i].kind: return i
		return -1
	if special == "k9_tail":
		for slot in Binding.EGG_SLOTS:
			var k9_tail = target.binding_at(slot)
			if k9_tail != null and int(k9_tail.kind) == int(Binding.Kind.K9_TAIL):
				for i in options.size():
					if int(k9_tail.level) == int(options[i].get("level", 2)):
						return i
				return -1
		return -1
	if special == "k9_front" or special == "k9_hind":
		var paw_item = target.binding_at(StringName(spec.get("slot", &"")))
		if paw_item == null:
			return -1
		for i in options.size():
			if _item_matches_option(paw_item, options[i]):
				return i
		return -1
	var item = null
	if special == "chest":
		item = target.binding_at(target.chest_belt_slot())
	elif special == "ring":
		item = target.binding_at(&"nipples")
		if item == null or not item.trait_of("nipple_ring"): return -1
	else:
		item = target.binding_at(StringName(spec.get("slot", &"")))
	if item == null: return -1
	if special == "chest" and item.is_chest_rope:
		# One chest-rope option covers every grade: the rope follows the upper set.
		return _chest_follow_index(options)
	for i in options.size():
		if _item_matches_option(item, options[i], key == "mouth"):
			return i
	return -1

# Index of the single chest-rope option that follows the worn upper rope.
func _chest_follow_index(options: Array) -> int:
	for i in options.size():
		if bool(options[i].get("follow_upper", false)):
			return i
	return -1

func _snapshot_state(target = null) -> Dictionary:
	if target == null:
		target = _target_body()
	var picks := {}
	var worn := {}
	for key in rows:
		if _is_k9_row(String(key)) and not _k9_target_enabled(target):
			continue
		picks[key] = rows[key]["picker"].selected
		var spec: Dictionary = rows[key]["spec"]
		var index := _worn_option_index(key, spec, target)
		if index >= 0:
			worn[key] = index
	var eggs: Array = []
	if target != null:
		for slot in Binding.EGG_SLOTS:
			var item = target.binding_at(slot)
			if item and int(item.kind) == int(Binding.Kind.VIBRATION_EGG):
				eggs.append(String(item.egg_site))
	return {"picks": picks, "worn": worn, "eggs": eggs}

func _save_state() -> void:
	if not _state_loaded: return
	# The cfg always stores the appearance twin + current layer mode. In real
	# mode the twin may be hidden, but its saved look is kept for switching back.
	var state := _snapshot_state(cosmetic)
	var config := ConfigFile.new()
	config.set_value("cosmetic", "version", STATE_VERSION)
	config.set_value("cosmetic", "mode", mode)
	config.set_value("cosmetic", "overwrite_allowed", false)
	config.set_value("cosmetic", "picks", state["picks"])
	config.set_value("cosmetic", "worn", state["worn"])
	config.set_value("cosmetic", "eggs", state["eggs"])
	var err := config.save(STATE_PATH)
	if err != OK:
		push_warning("Cosmetic restraints: failed to save %s (%s)" % [STATE_PATH, error_string(err)])

func _restore_order() -> Array[String]:
	# A suit goes on before anything it covers; upper rope goes on before the separate chest
	# belt/rope piece, matching the order in which those combinations can be put on by hand.
	return ["suit", "eyes", "mouth", "muzzle", "neck", "upper", "ring", "chest", "armbinder", "k9_front",
		"mid_upper_arm", "above_elbow", "below_elbow", "mid_forearm", "wrist", "palm", "fingers", "tape",
		"thigh_root", "k9_hind", "mid_thigh", "above_knee", "below_knee", "mid_calf", "ankle", "sole", "toes", "footwear", "crotch",
		"chastity", "beads", "wand", "insert", "k9_tail"]

func _restore_snapshot(target, state: Dictionary, select_picks := true) -> bool:
	if target == null or state == null:
		return false
	var picks = state.get("picks", {})
	if select_picks and picks is Dictionary:
		for key in rows:
			if _is_k9_row(String(key)) and not _k9_target_enabled(target): continue
			if not picks.has(key): continue
			var pv = picks[key]
			if not (pv is int or pv is float): continue
			var picker: OptionButton = rows[key]["picker"]
			if key == "chest" and int(pv) >= 3 and int(pv) <= 5:
				# Old files saved three independent chest-rope grades (3/4/5).
				# They all now point at the single follow-upper option.
				var follow := _chest_follow_index(rows[key]["spec"]["options"])
				if follow >= 0: pv = follow
			if int(pv) >= 0 and int(pv) < picker.item_count:
				picker.select(int(pv))
	_clear_body(target)
	var restored_any := false
	var worn_state = state.get("worn", {})
	if worn_state is Dictionary:
		for key in _restore_order():
			if _is_k9_row(key) and not _k9_target_enabled(target): continue
			if not worn_state.has(key) or not rows.has(key): continue
			var spec: Dictionary = rows[key]["spec"]
			var options: Array = spec["options"]
			var idx = worn_state[key]
			if not (idx is int or idx is float): continue
			if key == "chest" and int(idx) >= 3 and int(idx) <= 5:
				idx = _chest_follow_index(options)
			if int(idx) < 0 or int(idx) >= options.size(): continue
			if _wear_option(spec, options[int(idx)], target):
				restored_any = true
	var eggs_state = state.get("eggs", [])
	if eggs_state is Array:
		for site in eggs_state:
			var egg_site := StringName(str(site))
			if egg_site not in Binding.EGG_SITES: continue
			if target.egg_slots(&"").size() >= 3: break
			if StringName(target.equip_egg(egg_site)) != &"":
				restored_any = true
	target.settle_equipment()
	return restored_any

func _load_state() -> bool:
	if not FileAccess.file_exists(STATE_PATH): return false
	var config := ConfigFile.new()
	if config.load(STATE_PATH) != OK: return false
	var version := int(config.get_value("cosmetic", "version", 0))
	if version < 1 or version > STATE_VERSION: return false
	if version >= 3:
		# Old 2 = real, old 0/1 = appearance; new: 2 = real, anything else = pure.
		mode = MODE_REAL if int(config.get_value("cosmetic", "mode", MODE_REAL)) == MODE_REAL else MODE_PURE
	else:
		mode = MODE_PURE
	overwrite_allowed = false
	var picks = config.get_value("cosmetic", "picks", {})
	var worn_state = config.get_value("cosmetic", "worn", {})
	var eggs_state = config.get_value("cosmetic", "eggs", [])
	if version == 1:
		# v1 knew only the six plain ties (2级·普通·浅棕). Re-index both the
		# restored look and the picker to the matching v2 choice.
		for old_state in [picks, worn_state]:
			if old_state is Dictionary and old_state.has("upper"):
				var old_index = old_state["upper"]
				if (old_index is int or old_index is float) and int(old_index) >= 0 and int(old_index) < 6:
					old_state["upper"] = int(old_index) * 3
				else:
					old_state.erase("upper")
	if not (worn_state is Dictionary) and not (eggs_state is Array):
		return false
	var state := {"picks": picks, "worn": worn_state, "eggs": eggs_state}
	return _restore_snapshot(cosmetic, state, true)

# ---------------------------------------------------------------- presets

func _preset_key(n: int) -> String:
	return "preset%d" % n

func _save_preset(n: int) -> void:
	if _target_body() == null:
		notify("还没进入关卡，无法保存预设")
		return
	var state := _snapshot_state()
	save_json(_preset_key(n), state)
	notify("预设%d 已保存（%s层）" % [n, "真实" if mode == MODE_REAL else "外观"])

func _load_preset(n: int) -> void:
	var data = load_json(_preset_key(n))
	if not (data is Dictionary) or not data.has("worn"):
		notify("预设%d 为空或不存在" % n)
		return
	var target = _target_body()
	var res: bool = _restore_snapshot(target, data, true)
	_after_change("已读取预设%d（%s层）：%s · 当前 %d 槽" % [n, "真实" if mode == MODE_REAL else "外观", "已恢复" if res else "没有可恢复部件", target._worn.size()])

func _delete_preset(n: int) -> void:
	var path := _data_path(_preset_key(n))
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		notify("预设%d 已删除" % n)
	else:
		notify("预设%d 本来就不存在" % n)

func _on_pick_selected(_index: int) -> void:
	_save_state()

func _notify_view_changed() -> void:
	if actor == null: return
	var view = actor.view_body()
	if view:
		view.settle_equipment()

func _on_remove(key: String) -> void:
	if not rows.has(key): return
	var spec: Dictionary = rows[key]["spec"]
	if _is_k9_row(key):
		if not Options.k9_enabled:
			return
		var removed := _erase_k9_set(_target_body())
		_after_change("已卸下 K9 三件套（前爪、后爪、尾巴；强制卸除，无视锁）" if removed else "K9 三件套不在身")
		return
	_erase_row(spec)
	_after_change("已脱下")

func _on_clear_target() -> void:
	var target = _target_body()
	if target == null:
		return
	_clear_body(target)
	_after_change("已清理当前%s层" % ["真实" if mode == MODE_REAL else "外观"])

func _refresh_row_selection() -> void:
	var target = _target_body()
	if target != null:
		for key in rows:
			var spec: Dictionary = rows[key]["spec"]
			var index := _worn_option_index(key, spec, target)
			if index >= 0:
				var picker: OptionButton = rows[key]["picker"]
				if index < picker.item_count:
					picker.select(index)
	_apply_filter()
	_sync_all_cards()
	_refresh_workshop_summary()

func _clear_body(target, preserve: Array = []) -> void:
	if target == null: return
	if target.upper_rope:
		target.erase_upper_rope(true)
	# Always remove the first non-preserved slot again: erasing a ring can promote
	# the outer layer into the same slot, so a one-pass key snapshot would leave
	# that promoted piece behind. The whitelisted thigh garter is simply skipped.
	var guard := 0
	while guard < 200:
		guard += 1
		var slot: StringName = &""
		for candidate in target._worn.keys():
			var candidate_item = target._worn[candidate]
			if candidate_item == null or candidate_item.kind not in preserve:
				slot = candidate
				break
		if slot == &"":
			break
		if not target.erase_equipment(slot, &""):
			target._worn.erase(slot)
	target.settle_equipment()

func _clear_all() -> void:
	# Internal helper for the appearance-only set builder.
	_clear_body(cosmetic)

func _on_clear_all() -> void:
	# Release ONLY the current workshop layer. Pure appearance must never wipe
	# real gameplay restraints as a side effect. The thigh garter is whitelisted
	# so its two storage slots stay available (same as the previous console).
	var target = _target_body()
	if target == null:
		return
	_clear_body(target, CLEAR_PRESERVE)
	var kept_garter: bool = target.wears_garter()
	_after_change("已解除当前%s层拘束%s" % ["真实" if mode == MODE_REAL else "外观", "（保留腿环）" if kept_garter else ""])

func _apply_all() -> void:
	var target = _target_body()
	if target == null:
		return
	var real: bool = target == actor.body
	var previous_free_kinds: bool = target.free_kinds
	if real:
		target.free_kinds = true
	_clear_body(target)
	target.equip_binding(&"mouth", Binding.Kind.HARNESS_GAG, true)
	target.equip_binding(&"eyes", Binding.Kind.BLINDFOLD)
	target.equip_binding(&"neck", Binding.Kind.COLLAR, false, false, true)
	target.equip_binding(&"armbinder", Binding.Kind.REINFORCED_ARMBINDER)
	target.equip_binding(&"nipples", Binding.Kind.VIBRATION_RING)
	target.equip_binding(&"nipples", Binding.Kind.BELT, false, false, true)
	target.equip_binding(&"thigh_root", Binding.Kind.GARTER)
	target.equip_binding(&"mid_thigh", Binding.Kind.BELT, false, false, true)
	target.equip_binding(&"above_knee", Binding.Kind.ROPE)
	target.equip_binding(&"below_knee", Binding.Kind.BELT)
	target.equip_binding(&"mid_calf", Binding.Kind.ROPE)
	target.equip_binding(&"ankle", Binding.Kind.LEATHER_ANKLE_CUFFS)
	target.equip_binding(&"sole", Binding.Kind.FINE_ROPE)
	target.equip_binding(&"toes", Binding.Kind.TOE_CUFFS)
	target.equip_binding(&"vagina_outer", Binding.Kind.CROTCH_BELT, false, false, true)
	target.equip_egg(&"vagina_inner")
	target.equip_egg(&"anus_inner")
	target.settle_equipment()
	if real:
		target.free_kinds = previous_free_kinds
	_after_change("已穿上全套真实拘束（直接生效）" if real else "已穿上全套外观拘束（纯外观）")

func _refresh_workshop_summary() -> void:
	if _summary_label == null or not is_instance_valid(_summary_label):
		return
	var target = _target_body()
	if target == null:
		_summary_label.text = "等待进入关卡……"
		return
	var n: int = target._worn.size()
	if mode == MODE_REAL:
		_summary_label.text = "当前作用层：真实身体 · %d 槽 · 直接生效并随游戏存档" % n
	else:
		var showing: bool = actor.view_body() == cosmetic
		var occupied: int = cosmetic._worn.keys().size()
		_summary_label.text = "当前作用层：纯外观 · 外观 %d 槽%s · 只拦已占槽（%d），其余放行" % [n, "（立绘显示中）" if showing else "（空·显示真实身体）", occupied]

func _after_change(message: String) -> void:
	var target = _target_body()
	if target != null:
		target.settle_equipment()
	_apply_mode_effects()
	_save_state()
	_notify_view_changed()
	_refresh_row_selection()
	_update_status(message)

func _update_status(message: String) -> void:
	_refresh_workshop_summary()
	if status == null: return
	var text := ""
	if mode == MODE_REAL:
		text = "真实层 %d 槽（直接生效）" % actor.body._worn.size()
	else:
		text = "外观层 %d 槽（仅外观）｜按槽拦截：已占 %d 槽，其余放行" % [cosmetic._worn.size(), cosmetic._worn.keys().size()]
	if message != "":
		text = message + "  ·  " + text
	status.text = text
