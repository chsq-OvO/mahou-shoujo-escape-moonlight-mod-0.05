extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Playfield := preload("res://factory/playfield.gd")
const DisplayOptions := preload("res://factory/display_options.gd")
const MaxGearHeight := 262.0
const SwappedEquipHeight := 196.0
const SwappedEffectsHeight := 56.0
const Portrait := preload("res://factory/portrait_panel.gd")
const Vital := preload("res://factory/vital_meter.gd")
const Binding := preload("res://player/restraint.gd")
const Gear := preload("res://factory/gear_marks.gd")
const DisplayFont := preload("res://factory/art/fonts/display.otf")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Ink := Style.Ink
const Surface := Style.Enamel
const Line := Style.Edge
const Paper := Style.Paper
const Muted := Style.Quiet
const Highlight := Style.Highlight

@onready var hud = get_parent()
@onready var actor = hud.player
@onready var sheet = hud.get_node("BodyInspector")
@onready var practice = hud.get_node("StruggleTrial")
@onready var spells = hud.get_node("MagicHUD")
@onready var bag = hud.get_node("InventoryBar")
@onready var moves = hud.get_node("TechniqueBar")
@onready var poses: Control = hud.get_node("PostureControls")
var dock := Panel.new()
var item_dock := Panel.new()
var spell_dock := Panel.new()
var side := Panel.new()
var bead_view := preload("res://factory/bead_view.gd").new()
var portrait := Portrait.new()
var portrait_flip := Button.new()
var portrait_zoom := Button.new()
var opacity_rail := Control.new()
var suit_slider := VSlider.new()
var blindfold_slider := VSlider.new()
var portrait_facing := Portrait.Facing.AUTO
var portrait_back_slot: StringName
var _before_preview_slot: StringName
var _before_preview_facing := Portrait.Facing.AUTO
var portrait_view: Control
var portrait_view_layer: CanvasLayer
var big_clip: Control
var portrait_big := Portrait.new()
var big_title := Label.new()
var big_turn := Button.new()
var big_rotate := Button.new()
var big_zoom_out := Button.new()
var big_zoom_in := Button.new()
var big_zoom_label := Label.new()
var big_close := Button.new()
var big_zoom := 1.6
var big_rotated := false
const BIG_ZOOM_MIN := 1.0
const BIG_ZOOM_MAX := 2.8
const BIG_ZOOM_STEP := 0.3
var anatomy := Panel.new()
var anatomy_list := VBoxContainer.new()
var worn_grid := preload("res://factory/worn_grid.gd").new()
var gear_surface := Panel.new()
var quick_slots := worn_grid.buttons
var worn_slots := worn_grid.slots
var worn_title := Label.new()
var _shown_slot: StringName
var _selection_tween: Tween
var selected_heading := Label.new()
var operations := VBoxContainer.new()
var location := Label.new()
var pause_button := Button.new()
var fold := Button.new()
var tab := Panel.new()
var auto_fold := Button.new()
var drawer := Control.new()
var _open := false
var _slide: Tween
var _retract := Timer.new()
var _reveal := 0.0
var status_home: Control
var status_rail := Panel.new()
var _shown_dexterity := -1
var _layout_pending := false
var shortcut_top := 0.0
var _shown_swapped := false
var room_plate := PanelContainer.new()
var shift_home := MarginContainer.new()
var top_bar := Control.new()
var map_header := Control.new()
var run_clock := Label.new()
var _shown_seconds := -1
var meters := HBoxContainer.new()
var endurance := Vital.new("体力", 0, Color("#70e2c1"))
var mana := preload("res://factory/mana_meter.gd").new("魔力", 1, Color("#b7a2ff"))
var pleasure := Vital.new("快感", 2, Color("#f8a5bb"), 0.5)
var fall := Vital.new("摔倒积蓄", 3, Color("#ffbd77"))
var eq_heading := HBoxContainer.new()
var studio_home: Control
var studio_index: int
var worn_count := Label.new()
var first_worn: StringName
var _before_suit: StringName
var equipment_meta := Label.new()
var contact_hint := Label.new()
var _shown_contact := Vector3i.ZERO
var equipment_marks := Gear.new()
var reach_hint := Label.new()
var reach_tint := Style.Mint
var _toe_reach := false
var action_box := VBoxContainer.new()
var action_home: Control
var action_nodes: Array[Control] = []
var preview := preload("res://factory/action_preview.gd").new()
var action_indices: Array[int] = []
var inventory_area := Panel.new()
var side_scroll := preload("res://factory/touch_scroll.gd").new()
var scene_info := VBoxContainer.new()
var observed_item: Object
var last_tool_state: Array = []

func _skin(bg: Color, edge := Line, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	for which in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(which, margin)
	return style

func _surface(node: Panel, bg: Color, host: Control = self) -> void:
	host.add_child(node)
	var style := _skin(bg)
	style.set_corner_radius_all(0)
	style.set_border_width_all(0)
	style.border_width_top = 1 if node == dock or node == item_dock or node == gear_surface else 0
	node.add_theme_stylebox_override("panel", style)

func _place(node: Control, x: float, y: float, w: float, h: float) -> void:
	# Keep the final offsets when a second layout pass places an unchanged control.
	if node.anchors_preset != Control.PRESET_TOP_LEFT:
		node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position = Vector2(x, y)
	node.size = Vector2(w, h)

func _text(node: Label, value: String, points: int, color := Paper) -> void:
	node.text = value
	node.add_theme_font_size_override("font_size", points)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _button(b: Button, label: String) -> void:
	b.text = label
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _skin(Style.Enamel, Line, 6))
	b.add_theme_stylebox_override("hover", _skin(Color("#3e4663"), Style.Quiet, 6))
	b.add_theme_stylebox_override("pressed", _skin(Color("#403e62"), Highlight, 6))
	b.add_theme_stylebox_override("hover_pressed", _skin(Color("#4d4873"), Highlight, 6))
	b.add_theme_color_override("font_color", Paper)
	b.add_theme_color_override("font_pressed_color", Highlight)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _opacity_control(slider: VSlider, title: String, mark: Gear.Mark, accent: Color, change: Callable) -> void:
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 3)
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	opacity_rail.add_child(rail)
	var badge := PanelContainer.new()
	var backing := _skin(Color("#161a31dc"), Color(accent,0.72), 3)
	backing.set_corner_radius_all(12)
	badge.add_theme_stylebox_override("panel", backing)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(badge)
	var icon := TextureRect.new()
	icon.texture = Gear.texture(mark)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(19,19)
	icon.modulate = accent
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)
	slider.value = 100
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_FILL
	slider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slider.accessibility_name = tr("%s不透明度") % tr(title)
	slider.tooltip_text = tr("%s不透明度 · 向下拖动查看内层") % tr(title)
	rail.tooltip_text = slider.tooltip_text
	slider.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	for key in ["slider", "grabber_area", "grabber_area_highlight"]:
		var fill := accent.lightened(0.22) if key == "grabber_area_highlight" else accent
		var track := _skin(Color("#20223bd9") if key == "slider" else fill, Color("#1b1d34d9"))
		track.content_margin_right = 6
		slider.add_theme_stylebox_override(key, track)
	for key in ["grabber","grabber_highlight"]:
		slider.add_theme_icon_override(key,preload("res://factory/art/mana_pointer.svg"))
	rail.add_child(slider)
	var readout := Label.new()
	_text(readout,"100%",13,accent)
	readout.add_theme_stylebox_override("normal",_skin(Color("#11152ae6"),Color(accent,0.55),3))
	readout.position = Vector2(-43,0)
	readout.hide()
	slider.add_child(readout)
	slider.drag_started.connect(readout.show)
	slider.drag_ended.connect(func(_changed: bool): readout.hide())
	slider.visibility_changed.connect(readout.hide)
	slider.value_changed.connect(func(percent: float):
		readout.text = "%d%%" % int(percent)
		slider.tooltip_text = tr("%s不透明度  %d%%") % [tr(title),int(percent)]
		change.call(percent / 100.0))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shown_swapped = DisplayOptions.swapped_ui
	_surface(dock, Color("#0d1225"))
	_surface(item_dock, Color("#0d1225"))
	_surface(side, Style.Ocean)
	_surface(spell_dock, Color("#0d1225"))
	add_child(portrait)
	add_child(portrait_flip)
	add_child(portrait_zoom)
	_button(portrait_flip, "")
	portrait_flip.icon = Gear.texture(Gear.Mark.TURN)
	portrait_flip.add_theme_constant_override("icon_max_width",24)
	portrait_flip.hide()
	portrait_flip.pressed.connect(_flip_portrait)
	_button(portrait_zoom, "放大")
	portrait_zoom.custom_minimum_size = Vector2(68, 34)
	portrait_zoom.z_index = 12
	portrait_zoom.tooltip_text = "放大查看主角立绘（可单独转向、旋转和缩放）"
	portrait_zoom.accessibility_name = portrait_zoom.tooltip_text
	portrait_zoom.pressed.connect(_toggle_portrait_view)
	_build_portrait_view()
	portrait.add_child(opacity_rail)
	opacity_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opacity_control(blindfold_slider, "眼罩", Gear.Mark.MASK, Style.Mint, portrait.set_blindfold_opacity)
	# Use the displayed body (real body in mode 3, cosmetic twin otherwise), so the
	# new opacity slider also works for appearance-only suits.
	_opacity_control(suit_slider, "拘束衣", Gear.Mark.ZIP, Style.Gold, func(value: float): portrait.set_suit_opacity(actor.view_body(),value))
	status_home = sheet.effects.get_parent()
	sheet.selection_changed.connect(_sync_selection)
	sheet.rope_preview_changed.connect(_show_rope_preview)
	add_child(drawer)
	drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawer.clip_contents = true
	_surface(anatomy, Night.Ink, drawer)
	_surface(gear_surface, Color("#1d223c"), drawer)
	anatomy.draw.connect(func():
		Night.wash(anatomy, Rect2(0,0,anatomy.size.x,90),Color("#9591ff20"), Color("#9591ff00"),true)
		Night.line(anatomy,Vector2(13,1),Vector2(anatomy.size.x-12,1))
	)
	anatomy.add_child(anatomy_list)
	_build_equipment_list()
	add_child(top_bar)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.draw.connect(_draw_map_header)
	top_bar.add_child(map_header)
	top_bar.add_child(shift_home)
	shift_home.minimum_size_changed.connect(_queue_layout)
	add_child(tab)
	tab.add_theme_stylebox_override("panel",Style.box(Color("#141b32ed"),Style.Rim,0,0,8))
	add_child(auto_fold)
	auto_fold.flat = true
	auto_fold.toggle_mode = true
	auto_fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	auto_fold.tooltip_text = "自动收起装备栏"
	auto_fold.accessibility_name = auto_fold.tooltip_text
	auto_fold.draw.connect(_draw_switch)
	auto_fold.set_pressed_no_signal(DisplayOptions.auto_fold)
	auto_fold.toggled.connect(_set_auto)
	add_child(status_rail)
	status_rail.add_theme_stylebox_override("panel",Style.box(Color("#11182ce0"),Style.Rim,0,0,8))
	sheet.effects.count_changed.connect(_queue_layout)
	add_child(_retract)
	_retract.one_shot = true
	_retract.wait_time = .28
	_retract.timeout.connect(_peek.bind(false))
	tab.add_child(fold)
	Playfield.folded = DisplayOptions.auto_fold
	fold.flat = true
	fold.toggle_mode = true
	fold.set_pressed_no_signal(Playfield.folded)
	fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	fold.draw.connect(_draw_fold)
	fold.toggled.connect(_fold_panel)
	_update_fold()
	map_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_header.add_child(meters)
	map_header.add_child(run_clock)
	_text(run_clock, "", 18, Muted)
	run_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	run_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	run_clock.accessibility_name = "本局用时"
	if hud.factory: _sync_clock()
	meters.item_rect_changed.connect(top_bar.queue_redraw)
	meters.add_theme_constant_override("separation", 16)
	fall.base_color = pleasure.color
	for meter in [endurance, mana, pleasure, fall]:
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meters.add_child(meter)
	gear_surface.draw.connect(_draw_equipment_header)
	gear_surface.add_child(eq_heading)
	eq_heading.add_theme_constant_override("separation", 7)
	gear_surface.add_child(side_scroll)
	side_scroll.drag_surface = sheet.studio
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.follow_focus = true
	side_scroll.add_child(operations)
	operations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	operations.add_theme_constant_override("separation",4)
	studio_home = sheet.studio.get_parent()
	studio_index = sheet.studio.get_index()
	var title_stack := VBoxContainer.new()
	title_stack.add_theme_constant_override("separation", 0)
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eq_heading.add_child(title_stack)
	_text(selected_heading,"",20,Style.Gold)
	selected_heading.add_theme_font_override("font", DisplayFont)
	selected_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selected_heading.mouse_filter = Control.MOUSE_FILTER_PASS
	selected_heading.resized.connect(_fit_equipment_title)
	title_stack.add_child(selected_heading)
	_text(equipment_meta,"",16,Style.Print)
	equipment_meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	equipment_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var subheading := HBoxContainer.new()
	title_stack.add_child(subheading)
	subheading.add_child(equipment_meta)
	_text(contact_hint, "", 15, Style.Mint)
	contact_hint.hide()
	subheading.add_child(contact_hint)
	var facts := HBoxContainer.new()
	title_stack.add_child(facts)
	facts.add_child(equipment_marks)
	equipment_meta.mouse_filter = Control.MOUSE_FILTER_PASS
	facts.add_child(reach_hint)
	_text(reach_hint, "", 16, Style.Mint)
	reach_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reach_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reach_hint.mouse_filter = Control.MOUSE_FILTER_PASS
	reach_hint.draw.connect(_draw_reach)
	anatomy_list.add_theme_constant_override("separation",7)
	operations.add_child(action_box)
	action_box.add_theme_constant_override("separation", 4)
	action_nodes.assign([sheet.tracks, sheet.effort_buttons, sheet.lock_row, sheet.tool_row, sheet.finish_bar, sheet.cancel])
	action_home = sheet.tracks.get_parent()
	for node in action_nodes:
		action_indices.append(node.get_index())
	sheet.backdrop.visibility_changed.connect(_actions_location)
	practice.shade.visibility_changed.connect(_modal_changed)
	add_child(scene_info)
	room_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	room_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_plate.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top_bar.add_child(room_plate)
	var room_row := HBoxContainer.new()
	room_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_plate.add_child(room_row)
	room_row.add_theme_constant_override("separation",4)
	var room_mark := Control.new()
	room_mark.custom_minimum_size = Vector2(34, 30)
	room_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_row.add_child(room_mark)
	room_mark.draw.connect(func():
		Style.draw_key(room_mark,Vector2(10,20),6,-0.65,Style.Gold)
	)
	room_row.add_child(location)
	pause_button.flat = true
	pause_button.custom_minimum_size = Vector2(46,40)
	pause_button.accessibility_name = "暂停游戏"
	pause_button.draw.connect(func():
		var center := (pause_button.size * 0.5).round()
		var tone := Night.Gold if pause_button.is_hovered() or pause_button.has_focus() else Style.Highlight
		pause_button.draw_circle(center,16,Color(tone,.11),true,-1,true)
		pause_button.draw_arc(center,16,0,TAU,42,Color(tone,.66),1.5,true)
		for offset in [-5, 2]:
			pause_button.draw_rect(Rect2(center + Vector2(offset,-6),Vector2(3,12)), Paper)
	)
	pause_button.tooltip_text = "暂停游戏" if OS.has_feature("mobile") else "暂停游戏（Esc）"
	pause_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	room_row.add_child(pause_button)
	_text(location, "", 20, Paper)
	location.add_theme_font_override("font",DisplayFont)
	location.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var inset := StyleBoxEmpty.new()
	inset.content_margin_left = 0
	location.add_theme_stylebox_override("normal", inset)
	scene_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_info.add_theme_constant_override("separation",16)
	hud.info_panel.reparent(scene_info,false)
	spells.panel.reparent(scene_info,false)
	spells.panel.custom_minimum_size.x = 0
	spells.panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var scene_skin := _skin(Color("#142134f7"),Style.Rim,9)
	scene_skin.border_width_left = 2
	hud.info_panel.add_theme_stylebox_override("panel",scene_skin)
	spells.panel.add_theme_stylebox_override("panel",scene_skin)
	_text(spells.context, "", 16)
	spells.context.hide()
	spells.context.clip_text = true
	spells.context.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	spells.context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	spells.context.add_theme_stylebox_override("normal",Style.box(Color("#111c2cfa"),Style.Rim,8,3,3))
	add_child(spells.context)
	preview.device = spells.device
	for attack in [moves.punch, moves.kick]:
		preview.watch(attack, moves.describe_move)
	add_child(preview)
	for spell in spells.buttons:
		preview.watch(spells.buttons[spell], spells.describe_spell.bind(spell))
	preview.watch(sheet.unlock_spell, spells.describe_spell.bind(actor.unlock_spell()))
	for action in [sheet.struggle, sheet.slip, sheet.untie] + sheet.tool_buttons.values():
		preview.watch(action, sheet.describe_action.bind(action))
	sheet.backdrop.visibility_changed.connect(preview.dismiss)
	practice.shade.visibility_changed.connect(preview.dismiss)
	inventory_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inventory_area.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	add_child(inventory_area)
	bag.panel_bounds = inventory_area
	bag.item_row.reparent(self,false)
	bag.item_row.visibility_changed.connect(_queue_layout)
	bag.caption.clip_text = true
	bag.caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bag.caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	moves.add_theme_constant_override("separation", 5)
	for control: Control in [room_plate, spells.actions, moves, poses, meters, bag, bag.item_row, anatomy_list, operations]:
		control.minimum_size_changed.connect(_queue_layout)
	resized.connect(_layout)
	_layout()
	_actions_location()
	add_child(bead_view)
	move_child(drawer,-1)
	move_child(tab,-1)
	move_child(auto_fold,-1)
	move_child(status_rail,-1)
	move_child(bag.item_row,-1)
	bead_view.visibility_changed.connect(_queue_layout)
	actor.body.durability_changed.connect(_sync_beads)
	actor.body.durability_changed.connect(func():
		if sheet.selected in [&"mouth", Binding.MUZZLE] and actor.body.is_worn(Binding.MUZZLE):
			_sync_equipment_label()
	)
	actor.body.equipment_changed.connect(_equipment_changed)
	if actor.cosmetic_body: actor.cosmetic_body.equipment_changed.connect(_equipment_changed)
	actor.inventory.changed.connect(_refresh_actions)
	actor.posture_changed.connect(func(_p):
		_refresh_actions()
		_sync_equipment_label()
	)
	actor.stamina_changed.connect(_sync_endurance)
	mana.bind(actor)
	actor.pleasure.value_changed.connect(func(_change := 0.0): portrait.refresh_expression(actor.view_body()))
	actor.pleasure.changed.connect(func(): portrait.refresh_expression(actor.view_body()))
	actor.pleasure.value_changed.connect(func(_change := 0.0):
		if portrait_view and portrait_view.visible: portrait_big.refresh_expression(actor.view_body())
	)
	actor.pleasure.changed.connect(func():
		if portrait_view and portrait_view.visible: portrait_big.refresh_expression(actor.view_body())
	)
	_sync_endurance()
	pleasure.display_pleasure(actor.pleasure)
	_sync_fall()
	_equipment_changed()
	apply_opacity(DisplayOptions.hud_opacity)

func apply_opacity(percent: Vector2i) -> void:
	for node: Control in [dock,item_dock,spell_dock,poses,moves,inventory_area,bag]:
		node.modulate.a = percent.x / 100.0
	for node: Control in [side,gear_surface,tab,auto_fold,status_rail,bead_view,portrait_zoom]:
		node.modulate.a = percent.y / 100.0
	_apply_layout_opacity(percent)
	_portrait_background(percent.y)

func _apply_layout_opacity(percent: Vector2i) -> void:
	var swapped := anatomy.get_parent() == self
	spells.actions.modulate.a = (percent.y if swapped else percent.x) / 100.0
	anatomy.modulate.a = (percent.x if swapped else percent.y) / 100.0

func _portrait_background(percent: int) -> void:
	# Only the frame is drawn on this node. Character layers keep their own alpha.
	var alpha := percent / 100.0 if portrait.get_parent() == self else 1.0
	portrait.self_modulate.a = alpha
	portrait_flip.modulate.a = alpha
	opacity_rail.modulate.a = alpha

func _exit_tree() -> void:
	Playfield.folded = false

func _update_fold() -> void:
	fold.tooltip_text = "展开装备栏" if Playfield.folded else "收起装备栏"
	fold.accessibility_name = fold.tooltip_text
	fold.queue_redraw()

func _draw_switch() -> void:
	var active := auto_fold.button_pressed
	var tone := Style.Mint if active else Style.Print
	var y := auto_fold.size.y * .5
	auto_fold.draw_style_box(Style.box(Color("#11182ce8"),Color(tone,.55),0,0,7),Rect2(3,y-12,58,24))
	var font := preload("res://factory/art/fonts/body.otf")
	var label := tr("自动")
	auto_fold.draw_string(font,Vector2(7,y+5),label,HORIZONTAL_ALIGNMENT_CENTER,28,Keys.fit_key(font,label,28,13),tone)
	auto_fold.draw_style_box(Style.box(Color(tone,.25),Color(tone,.7),0,0,6),Rect2(37,y-6,20,12))
	auto_fold.draw_circle(Vector2(51 if active else 43,y),4,tone)

func _set_auto(enabled: bool) -> void:
	DisplayOptions.store_option("interface","auto_fold",enabled)
	fold.set_pressed_no_signal(enabled)
	_fold_panel(enabled)

func _fold_panel(value: bool) -> void:
	if auto_fold.button_pressed and not value:
		auto_fold.set_pressed_no_signal(false)
		DisplayOptions.store_option("interface","auto_fold",false)
	_retract.stop()
	if _slide: _slide.kill()
	_slide = null
	_reveal = 0.0
	_open = false
	Playfield.folded = value
	_update_fold()
	_layout()
	hud.stage._fit_camera()

# A temporary drawer overlays the field. Only explicit folds change the camera.
func _peek(show_panel: bool) -> void:
	_retract.stop()
	if _open == show_panel or not auto_fold.button_pressed: return
	if not show_panel and sheet.finish_bar.visible and not sheet.backdrop.visible: return
	_open = show_panel
	if _slide: _slide.kill()
	if show_panel: _layout()
	var target := Playfield.INSPECTOR if show_panel else 0.0
	_slide = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_slide.tween_method(_move_sidebar,_reveal,target,.18)
	_slide.finished.connect(func():
		_slide = null
		if not _open: _layout()
	)

func _input(event: InputEvent) -> void:
	if get_tree().paused or practice.shade.visible or not is_visible_in_tree(): return
	if status_rail.visible and sheet.effects.selected >= 0:
		if event.is_action_pressed("ui_cancel"):
			sheet.effects.clear_selection()
			get_viewport().set_input_as_handled()
			return
		if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed and not status_rail.get_global_rect().has_point(event.position):
			sheet.effects.clear_selection()
	if not auto_fold.button_pressed: return
	if event is InputEventMouse and bag.item_row.visible and bag.item_row.get_global_rect().has_point(event.position): return
	var hover := event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION
	if hover:
		if event.button_mask or get_viewport().gui_is_dragging(): return
	elif not ((event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed):
		return
	var point: Vector2 = event.position
	if side.get_global_rect().has_point(point):
		_retract.stop()
		# Leave a stable path to the switch when approaching it from the map.
		if hover and point.y > auto_fold.get_global_rect().end.y: _peek(true)
	elif _open:
		if tab.get_global_rect().grow(6).has_point(point):
			_retract.stop()
		elif not hover:
			_peek(false)
		elif _retract.is_stopped():
			_retract.start()

func _draw_fold() -> void:
	var center := (fold.size * .5).round()
	var ink := Style.Gold if fold.is_hovered() or Playfield.folded else Muted
	fold.draw_rect(Rect2(center - Vector2(11,9), Vector2(22,18)),ink,false,1.6)
	fold.draw_rect(Rect2(center + Vector2(3,-6), Vector2(5,12)),ink)
	var tip := -1 if Playfield.folded else 1
	var a := center - Vector2(4,0)
	fold.draw_polyline(PackedVector2Array([a-Vector2(tip*2,4),a+Vector2(tip*2,0),a-Vector2(tip*2,-4)]),ink,1.8,true)

func _build_equipment_list() -> void:
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	anatomy_list.add_child(heading)
	_text(worn_title, "装备", 22, Style.Gold)
	worn_title.add_theme_font_override("font", DisplayFont)
	worn_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(worn_title)
	_text(worn_count, "", 18, Style.Quiet)
	worn_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(worn_count)
	heading.add_child(worn_grid.hint)
	heading.add_theme_constant_override("separation",10)
	sheet.launcher.reparent(heading, false)
	_button(sheet.launcher, "详情")
	sheet.launcher.add_theme_font_size_override("font_size",18)
	Night.action(sheet.launcher,false,10)
	sheet.launcher.icon = Gear.texture(Gear.Mark.BODY)
	sheet.launcher.add_theme_constant_override("icon_max_width",22)
	sheet.launcher.accessibility_name = "全部部位"
	_inspect_hint()
	get_node("/root/KeyboardBindings").changed.connect(_inspect_hint)
	anatomy_list.add_child(worn_grid)
	worn_grid.bind(sheet)
	worn_grid.picked.connect(_quick_select)
	portrait.gui_input.connect(_portrait_input)
	portrait.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	portrait.tooltip_text = "查看部位和装备" if OS.has_feature("mobile") else "点击查看部位 · 滚轮切换装备"

func _inspect_hint() -> void:
	sheet.launcher.tooltip_text = tr("查看部位、属性和装备") if OS.has_feature("mobile") else tr("查看部位、属性和装备（%s）") % Keys.label(&"inspect_body")

func _portrait_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or get_tree().paused: return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if auto_fold.button_pressed and not _open:
			_peek(true)
		else:
			sheet._open()
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not worn_slots.is_empty():
		var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		var index := worn_slots.find(sheet.selected)
		if index < 0: index = -1 if step > 0 else 0
		sheet._select(worn_slots[posmod(index + step, worn_slots.size())])
	else:
		return
	portrait.accept_event()

func _quick_select(slot: StringName) -> void:
	if sheet.backdrop.visible:
		sheet._select(slot)
	elif sheet.selected == slot:
		sheet._open()
	else:
		sheet._select(slot)

func _layout_status(gear_height: float) -> void:
	var strip = sheet.effects
	var in_sheet: bool = sheet.backdrop.is_visible_in_tree()
	status_rail.visible = not in_sheet and not drawer.visible and strip.effect_count > 0
	var host: Control = status_home if in_sheet else (status_rail if status_rail.visible else anatomy_list)
	if strip.get_parent() != host:
		if strip.get_parent() == status_rail: strip.clear_selection()
		strip.reparent(host,false)
		strip.set_sidebar(not in_sheet,status_rail.visible)
	if in_sheet: return
	if not status_rail.visible:
		# The strip absorbs changes in action count to keep shortcuts stable.
		strip.custom_minimum_size.y = SwappedEffectsHeight if anatomy.get_parent() == self else 72.0 + MaxGearHeight - gear_height
		return
	# Leave both log lines above the extra columns and two speech cards below.
	var top := ceilf(tab.get_rect().end.y + 6)
	var bottom: float = spells.context.position.y - 164.0
	if strip.effect_count * (strip.RailIconSize + strip.RailGap) + 3 > bottom - top:
		top = maxf(top,Playfield.HEADER + 90)
	var inner: Vector2 = strip.rail_size(bottom - top - 6)
	strip.custom_minimum_size.y = 0
	_place(status_rail,side.position.x-inner.x-8,top,inner.x+6,inner.y+6)
	_place(strip,3,3,inner.x,inner.y)

func _actions_location() -> void:
	var in_sheet: bool = sheet.backdrop.is_visible_in_tree()
	if in_sheet: _peek(false)
	# The sheet and HUD share one set of buttons, tooltips and live selection.
	var grid_host: Control = sheet.equipped_home if in_sheet else anatomy_list
	if worn_grid.get_parent() != grid_host:
		worn_grid.reparent(grid_host,false)
		if not in_sheet: anatomy_list.move_child(worn_grid,1)
		worn_grid.set_expanded(in_sheet)
	worn_grid.set_horizontal(not in_sheet and DisplayOptions.swapped_ui and not Playfield.folded)
	var host := studio_home if in_sheet else eq_heading
	if sheet.studio.get_parent() != host:
		sheet.studio.compact = not in_sheet
		sheet.studio.custom_minimum_size = Vector2(300,220) if in_sheet else Vector2(108,86)
		sheet.studio.reparent(host,false)
		host.move_child(sheet.studio,studio_index if in_sheet else 0)
	sheet.tracks.vertical = in_sheet
	for i in action_nodes.size():
		var node := action_nodes[i]
		var parent := action_home if in_sheet else action_box
		if node.get_parent() != parent:
			node.reparent(parent, false)
			if in_sheet:
				parent.move_child(node, action_indices[i])
	if not sheet.backdrop.visible:
		sheet.reset_trial()
		sheet._refresh_selected()
	_sync_selection()
	_queue_layout()

func _modal_changed() -> void:
	if not practice.shade.visible:
		_refresh_actions()

func _equipment_changed() -> void:
	worn_grid.refresh()
	worn_count.text = str(worn_grid.worn_count)
	var was_suited := first_worn == Binding.SUIT_FRONT
	first_worn = &""
	var suited: bool = actor.body.effective_binding_at(Binding.SUIT_FRONT) != null
	var just_suited := suited and not was_suited
	if just_suited: _before_suit = sheet.selected
	if suited:
		first_worn = Binding.SUIT_FRONT
	else:
		for point in sheet.points:
			if actor.body.effective_binding_at(point) and not actor.body.covered_by_tape(point):
				first_worn = point
				break
	portrait.show_equipment(actor.view_body(), sheet.rope_preview)
	# Accessories do not move focus away from a deliberately selected empty site.
	var fallback: bool = first_worn != &"" and not sheet.displayed_binding(sheet.selected) and not actor.body.binding_at(first_worn).trait_of("accessory")
	if (fallback or (just_suited and actor.body.covered_by_suit(sheet.selected))) and not sheet.backdrop.visible and not sheet.field_read and not actor.casting_equipment_spell():
		var lost_band: bool = sheet.selected in actor.body.BAND_SITES and actor.body.is_worn(&"armbinder")
		if sheet.selected == Binding.JACKET_WRIST and actor.body.jacket_upper():
			sheet._select(Binding.JACKET_UPPER)
		elif was_suited and not suited and sheet.selected in Binding.SUIT_ZIPS and actor.body.is_worn(_before_suit):
			sheet._select(_before_suit)
		else:
			sheet._select(&"armbinder" if lost_band else first_worn)
	else:
		_sync_selection()

func _flip_portrait() -> void:
	portrait_facing = Portrait.Facing.BACK if portrait.figure.visible else Portrait.Facing.FRONT
	_sync_portrait()

func _build_portrait_view() -> void:
	portrait_view_layer = CanvasLayer.new()
	portrait_view_layer.layer = 70
	add_child(portrait_view_layer)
	portrait_view = Control.new()
	portrait_view.name = "PortraitZoomView"
	portrait_view.visible = false
	portrait_view.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait_view_layer.add_child(portrait_view)
	portrait_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.94)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait_view.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big_clip = Control.new()
	big_clip.name = "BigPortraitClip"
	big_clip.clip_contents = true
	big_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_view.add_child(big_clip)
	portrait_big.framed = false
	big_clip.add_child(portrait_big)
	portrait_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big_title.text = "主角立绘 · 放大查看（下方可单独转身 / 旋转 / 缩放）"
	big_title.add_theme_font_override("font", DisplayFont)
	big_title.add_theme_font_size_override("font_size", 28)
	big_title.add_theme_color_override("font_color", Color("#ffe5b5"))
	big_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	big_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_view.add_child(big_title)
	for b in [big_turn, big_rotate, big_zoom_out, big_zoom_in, big_close]:
		_button(b, "")
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size = Vector2(0, 50)
		portrait_view.add_child(b)
	big_turn.pressed.connect(_flip_portrait)
	big_rotate.pressed.connect(_rotate_big_portrait)
	big_zoom_out.pressed.connect(_zoom_big_portrait.bind(-BIG_ZOOM_STEP))
	big_zoom_in.pressed.connect(_zoom_big_portrait.bind(BIG_ZOOM_STEP))
	big_close.pressed.connect(_close_portrait_view)
	big_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	big_zoom_label.add_theme_font_size_override("font_size", 21)
	big_zoom_label.add_theme_color_override("font_color", Highlight)
	big_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_view.add_child(big_zoom_label)
	_sync_big_controls()

func _toggle_portrait_view() -> void:
	if portrait_view == null: return
	if portrait_view.visible:
		_close_portrait_view()
	else:
		_open_portrait_view()

func _open_portrait_view() -> void:
	portrait_view.visible = true
	_layout_portrait_view()
	_sync_big_portrait()
	_sync_big_controls()

func _close_portrait_view() -> void:
	if portrait_view: portrait_view.visible = false

func _zoom_big_portrait(delta: float) -> void:
	big_zoom = clampf(snappedf(big_zoom + delta, 0.05), BIG_ZOOM_MIN, BIG_ZOOM_MAX)
	if portrait_big:
		portrait_big.scale = Vector2(big_zoom, big_zoom)
	_sync_big_controls()

func _rotate_big_portrait() -> void:
	big_rotated = not big_rotated
	big_zoom = 1.0
	_layout_portrait_view()
	_sync_big_controls()

func _sync_big_controls() -> void:
	if big_turn == null: return
	var has_back: bool = portrait_back_slot != &"" and actor != null and not actor.body.miracle_rank
	if not has_back:
		big_turn.disabled = true
		big_turn.text = "转身：无背面"
		big_turn.tooltip_text = "当前外观没有可显示的背面立绘"
	elif portrait.figure != null and portrait.figure.visible:
		big_turn.disabled = false
		big_turn.text = "转身：看背面"
		big_turn.tooltip_text = "切换到背面立绘"
	else:
		big_turn.disabled = false
		big_turn.text = "转身：看正面"
		big_turn.tooltip_text = "切换回正面立绘"
	big_turn.accessibility_name = big_turn.tooltip_text
	big_rotate.text = "旋转回正" if big_rotated else "旋转90°"
	big_rotate.tooltip_text = "恢复直立（0°）" if big_rotated else "逆时针旋转 90°"
	big_rotate.accessibility_name = big_rotate.tooltip_text
	big_zoom_out.disabled = big_zoom <= BIG_ZOOM_MIN + 0.001
	big_zoom_in.disabled = big_zoom >= BIG_ZOOM_MAX - 0.001
	big_zoom_label.text = "%d%%" % roundi(big_zoom * 100.0)
	big_zoom_out.text = "－ 缩小"
	big_zoom_in.text = "＋ 放大"
	big_close.text = "关闭"
	big_zoom_out.tooltip_text = "缩小立绘"
	big_zoom_in.tooltip_text = "放大立绘"
	big_close.tooltip_text = "关闭放大立绘"
	big_zoom_out.accessibility_name = big_zoom_out.tooltip_text
	big_zoom_in.accessibility_name = big_zoom_in.tooltip_text
	big_close.accessibility_name = big_close.tooltip_text

func _layout_portrait_view() -> void:
	if portrait_view == null or not portrait_view.visible: return
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0: vp = get_viewport_rect().size
	portrait_view.position = Vector2.ZERO
	portrait_view.size = vp
	var side := clampf(vp.x * 0.04, 12.0, 40.0)
	var top := 12.0
	var title_h := 46.0
	var gap := 8.0
	var bottom_h := 54.0
	_place(big_title, side, top, maxf(10.0, vp.x - side * 2.0), title_h)
	var clip_y := top + title_h + gap
	var clip_h := maxf(180.0, vp.y - clip_y - bottom_h - 16.0)
	var clip_w := 0.0
	var clip_x := 0.0
	if big_rotated:
		# Lay the tall portrait sideways so its long side uses the full screen width:
		# on a phone this makes the figure several times larger than the upright HUD frame.
		clip_w = vp.x - side * 2.0
		clip_x = side
		_place(big_clip, clip_x, clip_y, clip_w, clip_h)
		var base_h := minf(clip_w * 0.96, (clip_h / Playfield.PORTRAIT_ASPECT) * 0.96)
		var base_w := base_h * Playfield.PORTRAIT_ASPECT
		portrait_big.size = Vector2(base_w, base_h)
		portrait_big.position = Vector2((clip_w - base_w) * 0.5, (clip_h - base_h) * 0.5)
		portrait_big.pivot_offset = Vector2(base_w * 0.5, base_h * 0.5)
		portrait_big.rotation_degrees = -90.0
	else:
		var base_w := clip_h * Playfield.PORTRAIT_ASPECT
		clip_w = minf(vp.x - side * 2.0, maxf(base_w + 20.0, minf(vp.x * 0.64, base_w * 2.9 + 48.0)))
		clip_x = roundf((vp.x - clip_w) * 0.5)
		_place(big_clip, clip_x, clip_y, clip_w, clip_h)
		portrait_big.size = Vector2(base_w, clip_h)
		portrait_big.position = Vector2((clip_w - base_w) * 0.5, 0.0)
		portrait_big.pivot_offset = Vector2(base_w * 0.5, 0.0)
		portrait_big.rotation_degrees = 0.0
	portrait_big.scale = Vector2(big_zoom, big_zoom)
	var by := clip_y + clip_h + 8.0
	var btn_gap := 8.0
	var total_w := minf(vp.x - side * 2.0, 920.0)
	var start_x := roundf((vp.x - total_w) * 0.5)
	var avail := total_w - btn_gap * 5.0
	var widths := [avail * 0.24, avail * 0.17, avail * 0.14, avail * 0.11, avail * 0.14, avail * 0.20]
	var nodes: Array = [big_turn, big_rotate, big_zoom_out, big_zoom_label, big_zoom_in, big_close]
	var x := start_x
	for i in 6:
		var node: Control = nodes[i]
		_place(node, x, by, widths[i], bottom_h)
		x += widths[i] + btn_gap

func _sync_big_portrait() -> void:
	if portrait_big == null or not portrait_big.is_inside_tree(): return
	if portrait_big.size.x < 10.0 or portrait_big.size.y < 10.0: _layout_portrait_view()
	var view = actor.view_body()
	portrait_big.show_equipment(view, sheet.rope_preview)
	portrait_big.show_facing(view, sheet.selected, portrait_facing)
	portrait_big.refresh_expression(view)
	portrait_big.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if portrait_view and portrait_view.visible and event.is_action_pressed("ui_cancel"):
		_close_portrait_view()
		get_viewport().set_input_as_handled()

func _show_rope_preview() -> void:
	portrait.show_equipment(actor.view_body(), sheet.rope_preview)
	_sync_portrait()
	_layout()

func _sync_beads() -> void:
	bead_view.sync(actor.view_body(),portrait)

func _sync_portrait() -> void:
	var view = actor.view_body()
	var slot := portrait.active_back_slot(view)
	if slot != portrait_back_slot:
		# A temporary fitting must not undo a pinned view of unchanged equipment.
		if slot == &"rope_upper":
			_before_preview_slot = portrait_back_slot
			_before_preview_facing = portrait_facing
		var restore := portrait_back_slot == &"rope_upper" and slot == _before_preview_slot
		portrait_facing = _before_preview_facing if restore else Portrait.Facing.AUTO
		portrait_back_slot = slot
	if sheet.rope_home:
		# Keep a single live portrait, including its facing and animation clock.
		sheet.rope_home.visible = sheet.trying and slot == &"rope_upper"
		var host: Control = sheet.rope_home if sheet.rope_home.visible else self
		if portrait.get_parent() != host:
			portrait.reparent(host, false)
			portrait_flip.reparent(host, false)
			if host == self: move_child(auto_fold,-1)
			_portrait_background(DisplayOptions.hud_opacity.y)
	_sync_beads()
	portrait_flip.visible = slot != &"" and not actor.body.miracle_rank
	portrait_zoom.visible = portrait.get_parent() == self
	portrait.show_facing(view, sheet.selected, portrait_facing)
	var front: bool = not portrait.fixed_outfit and portrait.figure.visible and portrait.get_parent() == self and not actor.body.miracle_rank
	suit_slider.get_parent().visible = front and slot == Binding.SUIT_FRONT
	blindfold_slider.get_parent().visible = front and portrait.blindfold.visible
	opacity_rail.visible = suit_slider.get_parent().visible or blindfold_slider.get_parent().visible
	portrait_flip.text = "看背面" if portrait.figure.visible else "看正面"
	portrait_flip.tooltip_text = "显示背后立绘" if portrait.figure.visible else "显示正面立绘"
	portrait_flip.accessibility_name = portrait_flip.tooltip_text
	if portrait_view and portrait_view.visible:
		_sync_big_portrait()
		_sync_big_controls()

func _sync_selection() -> void:
	if _shown_slot != sheet.selected:
		if quick_slots.has(_shown_slot): quick_slots[_shown_slot].queue_redraw()
		_shown_slot = sheet.selected
		if _selection_tween: _selection_tween.kill()
		worn_grid.selection_phase = 1.0
		if quick_slots.has(_shown_slot) and not sheet.backdrop.visible and drawer.visible:
			_selection_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_selection_tween.tween_method(_animate_choice,0.0,1.0,0.19)
	side_scroll.scroll_vertical = 0
	_sync_portrait()
	_sync_equipment_label()
	_layout()

func _animate_choice(value: float) -> void:
	worn_grid.selection_phase = value
	quick_slots[_shown_slot].queue_redraw()
	gear_surface.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _sync_equipment_label()

func _fit_equipment_title() -> void:
	var points := maxi(14,Keys.fit_key(DisplayFont,tr(selected_heading.text),selected_heading.size.x-2,20))
	if selected_heading.get_theme_font_size("font_size") != points:
		selected_heading.add_theme_font_size_override("font_size",points)

func _sync_equipment_label() -> void:
	var selected_item: Binding = sheet.displayed_binding(sheet.selected)
	var part: String = sheet.names_by_point[sheet.selected]
	if selected_item:
		var combo := selected_item.upper_rope
		if combo:
			selected_heading.text = Binding.Upper.FRONT_NAMES[combo.front] if sheet.selected in Binding.Upper.FRONT_SLOTS else Binding.Upper.BACK_NAMES[combo.back]
		else:
			selected_heading.text = selected_item.display_name
		equipment_meta.text = "小穴外部 · 固定在大腿根" if sheet.selected == Binding.WAND else part
		if sheet.body.suit_hand(sheet.selected):
			equipment_meta.text = tr(part) + (tr(" · 可切割") if selected_item.leaking else tr(" · 针或锋利的铁片"))
		elif selected_item.trait_of("jacket"):
			var belt := "手腕皮带" if selected_item.kind == Binding.Kind.JACKET else "加固皮带"
			var both: bool = actor.body.jacket_upper() and actor.body.jacket_wrist()
			equipment_meta.text = tr(belt) + (tr(" · 挣扎减半") if both else "") + (tr(" · 借力 ×2") if selected_item.hook_assisted else "")
		elif selected_item.kind == Binding.Kind.CHASTITY_BELT:
			if actor.body.miracle_rank:
				equipment_meta.text = "变身中无法徒手解开"
			else:
				equipment_meta.text = "开锁后徒手解开" if selected_item.has_lock else ("可徒手解开" if actor.escape.can_untie(sheet.selected) else "行动不便需降至低")
		elif selected_item.trait_of("inserted") and not selected_item.trait_of("k9") and actor.body.inner_cover():
			equipment_meta.text = tr("先解开%s。") % tr(actor.body.inner_cover().display_name)
		elif sheet.selected == Binding.WAND and actor.body.is_worn(Binding.CHASTITY):
			equipment_meta.text = "贞操带 · 快感减半"
		elif sheet.selected == Binding.PLUG_CORE:
			equipment_meta.text = "挣扎或用挂钩勾出"
		elif selected_item.kind == Binding.Kind.LATEX_SUIT_II:
			equipment_meta.text = "挣扎或切割手部" if selected_item.leaking else "用针或锋利的铁片刺破手部"
		elif selected_item.trait_of("plug_socket"):
			equipment_meta.text = "内件已脱落" if selected_item.plug_open else "内件可单独取出"
		if sheet.selected in [&"mouth", Binding.PLUG_CORE, Binding.MUZZLE] and sheet.body.covered_by_suit(sheet.selected):
			equipment_meta.text = tr("先脱下拘束衣。")
		elif sheet.selected in [&"mouth", Binding.MUZZLE] and sheet.body.is_worn(Binding.MUZZLE):
			equipment_meta.text = sheet.body.muzzle_hint()
		sheet.describe_marks(equipment_marks,selected_item.level,selected_item)
	else:
		selected_heading.text = part if first_worn != &"" else "未穿戴装备"
		equipment_meta.text = "空位" if first_worn != &"" else ""
	selected_heading.tooltip_text = selected_item.display_name if selected_item else selected_heading.text
	equipment_marks.visible = selected_item != null
	equipment_meta.visible = not equipment_meta.text.is_empty()
	equipment_meta.tooltip_text = sheet.full_site_label(sheet.selected) if selected_item else equipment_meta.text
	_fit_equipment_title()
	_sync_contact(selected_item, actor.environment_at(sheet.selected) if selected_item else Vector2i.ZERO)
	var show_reach: bool = selected_item != null and not sheet.backdrop.is_visible_in_tree() and actor.escape.has_reach_hint(sheet.selected)
	reach_hint.visible = show_reach
	if show_reach:
		var escape = actor.escape
		reach_tint = Style.Gold if escape.can_untie(sheet.selected) else Style.Mint
		_toe_reach = escape.toe_assists(sheet.selected) or (escape.toes_reach(sheet.selected) and not escape.hand_reaches(sheet.selected))
		reach_hint.text = "×2" if escape.hand_assists(sheet.selected) else ""
		reach_hint.tooltip_text = sheet.hand_hint(sheet.selected)
		reach_hint.accessibility_name = reach_hint.tooltip_text
		reach_hint.custom_minimum_size.x = 26 if reach_hint.text.is_empty() else 49
		reach_hint.add_theme_color_override("font_color", reach_tint)
		reach_hint.queue_redraw()

func _draw_reach() -> void:
	var center := Vector2(11,roundf(reach_hint.size.y * .5))
	if _toe_reach:
		reach_hint.draw_set_transform(center,0,Vector2.ONE * .52)
		sheet.CommandFace.footprints(reach_hint,reach_tint)
		reach_hint.draw_set_transform(Vector2.ZERO)
	else:
		reach_hint.draw_texture_rect(sheet.CommandFace.symbol_texture(&"hands"), Rect2(center - Vector2(10,10),Vector2(20,20)), false, reach_tint)

func _refresh_actions() -> void:
	if not sheet.backdrop.visible and not practice.shade.visible:
		sheet._refresh_selected()

func _sync_contact(binding: Binding, bonus: Vector2i) -> void:
	var tags := PackedStringArray()
	if binding:
		if bonus.x and binding.allows(Binding.Method.STRUGGLE):
			tags.append(tr("力量 +%d") % bonus.x)
		if bonus.y:
			tags.append(tr("滑脱灵巧 +%d") % bonus.y)
		if binding.wet_left > 0.0: tags.append("湿紧")
	contact_hint.text = " · ".join(tags)
	contact_hint.add_theme_color_override("font_color", Style.Gold if bonus.x and not bonus.y else Style.Mint)
	contact_hint.visible = not tags.is_empty()

func _draw_map_header() -> void:
	var bar := Rect2(Vector2.ZERO,top_bar.size)
	Night.wash(top_bar,bar,Color("#161932"),Night.Ink)
	top_bar.draw_line(Vector2(0,bar.end.y-1),bar.end-Vector2(0,1),Style.Rim)
	Night.line(top_bar,Vector2(23,bar.end.y-1),Vector2(180,bar.end.y-1),Style.Gold)

# A single equipment change can resize several trays in the same frame.
func _queue_layout() -> void:
	if _layout_pending: return
	_layout_pending = true
	_flush_layout.call_deferred()

func _flush_layout() -> void:
	if _layout_pending and is_inside_tree(): _layout()

func _layout() -> void:
	_layout_pending = false
	var width := Playfield.rect(size).size.x
	var remainder := size.x - width
	var tools_width := maxf(shift_home.get_combined_minimum_size().x,clampf(size.x*.30,364,510))
	var header_width := size.x - tools_width
	var stats_height := Playfield.HEADER
	var rail_top := size.y - Playfield.DOCK
	var bag_min: Vector2 = bag.get_combined_minimum_size()
	# When thigh storage adds its two-cell strip above the 8 pockets, reserve the
	# same bottom band in the right equipment column so the thigh cells never sit
	# behind the equipment inspector.
	var bag_reserve := maxf(0.0, bag_min.y - (Playfield.DOCK - 6.0))
	var side_bottom := rail_top - bag_reserve
	var has_item: bool = sheet.displayed_binding(sheet.selected) != null and not sheet.backdrop.is_visible_in_tree()
	var actions_top := 98.0
	var gear_height := 0.0
	if has_item:
		gear_height = minf(actions_top + operations.get_combined_minimum_size().y + 12.0, MaxGearHeight)
	var gear_top := side_bottom - gear_height
	var swapped := DisplayOptions.swapped_ui and not Playfield.folded
	var equip_host: Control = self if swapped else drawer
	if anatomy.get_parent() != equip_host:
		anatomy.reparent(equip_host,false)
		_apply_layout_opacity(DisplayOptions.hud_opacity)
	worn_grid.set_horizontal(swapped and not sheet.backdrop.is_visible_in_tree())
	drawer.visible = not Playfield.folded or _open or (_slide != null and _slide.is_running())
	anatomy.visible = drawer.visible
	gear_surface.visible = has_item and drawer.visible
	_place(top_bar,0,0,size.x,stats_height)
	_place(room_plate,14,floorf((stats_height-40)*.5),0,40)
	_place(scene_info,14,stats_height+10,minf(298,width*.34),0)
	_place(dock, 0, rail_top, width, Playfield.DOCK)
	_place(item_dock, width, rail_top, remainder, Playfield.DOCK)
	_place(shift_home, header_width, 0, tools_width, stats_height)
	_place(fold,0,0,36,36)
	_place(map_header, 12, 0, header_width-24, stats_height)
	var clock_right: float = map_header.size.x - hud.event_log.ToggleSize - 6.0
	_place(run_clock, clock_right - 94.0, 0, 94.0, stats_height)
	var room_end := room_plate.get_combined_minimum_size().x + 24
	var meter_end := (run_clock.position.x if hud.factory else clock_right) - 18.0
	var meter_width := minf(760, meter_end - room_end)
	var meter_x := roundf((room_end + meter_end - meter_width) * .5)
	_place(meters, meter_x, 7, meter_width, stats_height-14)
	var column_w := Playfield.INSPECTOR
	drawer.size = Vector2(column_w,rail_top-stats_height)
	var flip_h := maxf(40.0, portrait_flip.get_combined_minimum_size().y) if portrait_flip.visible else 0.0
	if portrait.get_parent() == self:
		var bar_h := bead_view.BAR_HEIGHT if bead_view.visible else 0.0
		var controls_h := flip_h + bar_h
		var frame := Playfield.portrait_size(size, controls_h)
		frame.y = minf(frame.y,side_bottom-stats_height-controls_h)
		_place(portrait, width-roundf(_reveal), (stats_height + side_bottom - frame.y - controls_h) * 0.5, frame.x, frame.y)
		if opacity_rail.visible:
			# Keep the touch targets inside the portrait without reducing the figure's height.
			var length := minf(168.0, frame.y * 0.27)
			_place(opacity_rail,frame.x - 38,0,36,frame.y)
			_place(blindfold_slider.get_parent(),0,22,36,length)
			_place(suit_slider.get_parent(),0,frame.y - length - 22,36,length)
		if portrait_flip.visible:
			_place(portrait_flip, portrait.position.x, portrait.get_rect().end.y + bar_h, frame.x, flip_h)
	else:
		var preview: Vector2 = sheet.rope_home.custom_minimum_size
		_place(portrait, 0, 40, preview.x, preview.y - flip_h - 40)
		if portrait_flip.visible:
			_place(portrait_flip, 0, preview.y - flip_h, preview.x, flip_h)
	if portrait_view and portrait_view.visible:
		_layout_portrait_view()
	portrait.figure.offset_bottom = -12
	var body_height := gear_top - stats_height
	if not swapped:
		anatomy.scale = Vector2.ONE
		_place(anatomy, 0, 0, column_w, body_height)
		_place(anatomy_list, 10, 10, column_w-20, body_height-20)
	_place(gear_surface, 0, gear_top-stats_height, column_w, gear_height)
	_place(eq_heading, 10, 5, column_w-20, actions_top-12)
	if has_item:
		_place(side_scroll, 10, actions_top, column_w-20, gear_height-actions_top-8.0)
	gear_surface.queue_redraw()
	# Bottom band: poses, techniques and the bag stay put. The centre switches
	# between the spell bar (folded) and the equipped-list block (unfolded).
	var space := clampf((size.x - 1440.0) / 160.0, 0, 1)
	var motion_w := maxf(poses.get_combined_minimum_size().x,roundf(lerpf(254,280,space)))
	var gap := roundf(lerpf(8,14,space))
	var magic_x := 12.0 + motion_w + gap
	var tech_w := maxf(moves.get_combined_minimum_size().x,roundf(lerpf(144,172,space)))
	# Fit just the command row when the selected UI scale leaves too little room.
	var star: Button = hud.transformation_button
	var star_w := star.custom_minimum_size.x + gap if star and star.visible else 0.0
	var fixed_w := magic_x + tech_w + gap*2 + 12 + star_w
	var row_width := maxf(size.x, fixed_w + bag_min.x + spells.minimum_row_width(68))
	# Keep adjacent scaled rectangles on a common binary pixel grid.
	var fit := floorf(size.x / row_width * 256.0) / 256.0
	var room_for_bag: float = row_width - fixed_w - spells.minimum_row_width()
	var bag_w := maxf(bag_min.x,minf(clampf(row_width * .36,520,612),room_for_bag))
	var bag_x := row_width - bag_w - 12
	var tech_x := bag_x - gap - tech_w
	var available := tech_x - gap - magic_x - star_w
	var magic_size: Vector2 = Vector2(available,SwappedEquipHeight) if swapped else spells.fit_row(available)
	magic_x += floorf((available - magic_size.x) * .5)
	for block: Control in [poses,moves,spell_dock,spells.actions,inventory_area,bag]:
		block.scale = Vector2.ONE * fit
	var y := size.y - (Playfield.COMMAND_HEIGHT + 6) * fit
	var pose_h := poses.get_combined_minimum_size().y
	_place(poses,12*fit,size.y - (pose_h + 6)*fit,motion_w,pose_h)
	_place(moves,tech_x*fit,y,tech_w,Playfield.COMMAND_HEIGHT)
	var magic_y := size.y - (magic_size.y + 6)*fit
	_place(spell_dock,(magic_x-5)*fit,magic_y-6*fit,magic_size.x+10,magic_size.y+12)
	if swapped:
		anatomy.scale = Vector2.ONE * fit
		_place(anatomy,magic_x*fit,magic_y,available,SwappedEquipHeight)
		_place(anatomy_list,10,10,available-20,SwappedEquipHeight-20)
		var grid: Vector2 = spells.fit_grid(Vector2(column_w-20,minf(535,body_height-12)))
		spells.actions.scale = Vector2.ONE
		_place(spells.actions,size.x-column_w+10,stats_height+(body_height-grid.y)*.5,grid.x,grid.y)
	else:
		_place(spells.actions,magic_x*fit,magic_y,magic_size.x,magic_size.y)
	if star_w > 0:
		# The transformation occupies a command tile and never covers the room.
		var origin := (Vector2((tech_x-star_w)*fit,y)-spell_dock.position)/fit
		_place(star,origin.x,origin.y,star.custom_minimum_size.x,Playfield.COMMAND_HEIGHT)
	var bag_top := size.y - (6 + bag_min.y)*fit
	_place(inventory_area,(bag_x-6)*fit,bag_top-6*fit,bag_w + 12,bag_min.y + 12)
	_place(bag,bag_x*fit,bag_top,bag_w,bag_min.y)
	spells.context.size = Vector2(290,32)
	_move_sidebar(_reveal)
	_layout_status(gear_height)

# Move only the overlay during a peek. The field and camera stay put.
func _move_sidebar(reveal: float) -> void:
	_reveal = reveal
	var travel := roundf(reveal)
	var x := dock.size.x - travel
	var top := Playfield.HEADER
	_place(tab,x-40,portrait.position.y+1 if portrait.get_parent() == self else top+1,36,36)
	drawer.position = Vector2(size.x - (travel if Playfield.folded else Playfield.INSPECTOR),top)
	auto_fold.visible = portrait.get_parent() == self
	if auto_fold.visible:
		portrait.position.x = x
		portrait_flip.position.x = x
		_place(auto_fold,x+2,tab.position.y,64,36)
		_place(portrait_zoom,x+2,tab.position.y+40,68,34)
	_layout_shortcuts(x)
	bead_view.bounds = Rect2(6,top+6,x-12,spells.context.position.y-top-14)
	bead_view.arrange()
	_place(side,x,top,size.x-x,dock.position.y-top)

# The tray skin extends past its input controls. Align the painted edges.
func _layout_shortcuts(field_right: float) -> void:
	var gap := 8.0
	var fit := spell_dock.scale.x
	var center: Control = anatomy if anatomy.get_parent() == self else spells.actions
	var left: float = center.position.x
	var right := field_right - 12.0
	var bottom := minf(spell_dock.position.y,dock.position.y) - gap
	var tray: HBoxContainer = bag.item_row
	var pad: float = bag.TrayPadding
	var natural := tray.get_combined_minimum_size()
	var top := bottom
	if natural.y > 0:
		var pinned: bool = bag.field_tray()
		var bounds := bag.get_global_rect() as Rect2
		var span := (natural.x + pad*2) * fit
		var width := minf(bounds.size.x, maxf(span, bounds.size.x*.78))
		var start := bounds.end.x - width
		if pinned:
			width = minf(span, right - 12)
			start = minf(left,right - width)
		else:
			bottom = bounds.position.y - 6*fit
		var scale_factor := minf(fit,width / (natural.x + pad*2))
		tray.scale = Vector2.ONE * scale_factor
		var y := bottom - (natural.y + pad*2)*scale_factor
		_place(tray,start+pad*scale_factor,y+pad*scale_factor,width/scale_factor-pad*2,natural.y)
		if tray.visible: top = minf(top,y)
	else:
		_place(tray,right,top,0,0)
	spells.context.position = Vector2(right-spells.context.size.x,top-gap-spells.context.size.y)
	shortcut_top = top

func field_corner() -> Vector2:
	var bottom: float = spells.context.global_position.y if spells.context.visible else shortcut_top
	var popup: PopupMenu = bag.transfer.get_popup()
	if popup.visible and popup.is_embedded(): bottom = minf(bottom,popup.position.y - 6)
	return Vector2(side.global_position.x-5, bottom)

func _draw_equipment_header() -> void:
	var height := eq_heading.position.y + eq_heading.size.y + 3.0
	var w := gear_surface.size.x
	var tint := Color(Style.Gold,0.07 + 0.09 * (1.0 - worn_grid.selection_phase))
	var outer := Color(Style.Gold,0.015)
	gear_surface.draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),Vector2(w,height),Vector2(0,height)]),PackedColorArray([tint,outer,outer,tint]))
	var guide := 14 + (w-28)*worn_grid.selection_phase
	gear_surface.draw_line(Vector2(10,0),Vector2(guide,0),Color(Style.Gold,.56),1)
	Style.spark(gear_surface,Vector2(guide,0),4,Style.Gold)

func _sync_endurance() -> void:
	endurance.display_stamina(actor)

func _sync_fall() -> void:
	var base: float = actor.fall_baseline()
	var maximum: float = actor.fall_limit()
	fall.display(minf(base + actor.balance.added, maximum), maximum, actor.balance.checking(), base)

func _sync_clock() -> void:
	var seconds := floori(hud.factory.run_seconds + 0.000001)
	if seconds == _shown_seconds: return
	_shown_seconds = seconds
	run_clock.text = "%02d:%02d:%02d" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60, seconds % 60]

func _process(_delta: float) -> void:
	# The layout switch can be changed from the pause-menu settings; apply it
	# immediately instead of waiting for the next scene.
	var swapped: bool = DisplayOptions.swapped_ui
	if swapped != _shown_swapped:
		_shown_swapped = swapped
		_actions_location()
		_layout()
	if hud.factory: _sync_clock()
	endurance.recovery_lock = actor.stamina_lock_left / actor.HIT_LOCK_SECONDS
	# A gain can cross the cap and reset synchronously. Sample the settled value and timers together.
	pleasure.display_pleasure(actor.pleasure)
	if actor.escape.bead_steps or bead_view.pulling:
		bead_view.show_pull(actor.escape)
	if Playfield.folded and not sheet.backdrop.visible and sheet.finish_bar.visible:
		if auto_fold.button_pressed: _peek(true)
		else: fold.button_pressed = false
	# Temporary dexterity changes can move the limit even with no new jumps.
	_sync_fall()
	var dexterity: int = actor.dexterity_at(sheet.selected)
	var binding: Binding = actor.body.effective_binding_at(sheet.selected)
	var bonus: Vector2i = actor.environment_at(sheet.selected) if binding else Vector2i.ZERO
	var contact := Vector3i(bonus.x, bonus.y, int(binding != null and binding.wet_left > 0.0))
	if contact != _shown_contact or sheet.selected != _shown_slot:
		_shown_contact = contact
		_sync_contact(binding, bonus)
	dexterity += bonus.y
	if binding: dexterity = binding.action_dexterity(dexterity)
	if dexterity != _shown_dexterity:
		_sync_equipment_label()
		_shown_dexterity = dexterity
	if not sheet.backdrop.visible and not practice.shade.visible:
		var fixture = actor.escape.installation if not hud.factory else hud.factory.nearby_crevice()
		var installed = fixture.item if fixture else null
		var state := [actor.locked, actor.busy_for_spell(), actor.recovery_stage(), dexterity, actor.current_strength, contact, actor.escape.target, actor.casting, sheet.selected]
		if installed:
			state.append_array([actor.position, actor.marker.rotation, actor.posture])
		if observed_item != installed or state != last_tool_state:
			observed_item = installed
			last_tool_state = state
			_refresh_actions()
