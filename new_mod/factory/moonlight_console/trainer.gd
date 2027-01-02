extends Node

# F8 修改器。按钮发出命令，只有持续效果进入定时更新。
const Field := preload("res://factory/moonlight_console/console_util.gd")
const K9Plus := preload("res://mods/k9/plus.gd")
const PERIOD := 0.2
const PARTNERS := {
	"pause": ["disable"], "disable": ["pause"],
	"low": ["full"], "full": ["low"],
	"alert_max": ["alert_min"], "alert_min": ["alert_max"],
	"steady": ["immobile"], "release": ["immobile"], "immobile": ["steady", "release"]
}
const SWITCHES := [
	"stamina", "mana", "reserve", "stats", "speed", "invisible", "cooldown",
	"steady", "release", "immobile", "auto", "low", "full", "doors", "sage",
	"pause", "disable", "turrets", "iron", "alert_max", "alert_min", "mark", "drive"
]
var host
var player
var field: Field
var active := {}
var buttons := {}
var pending := ""
var summary: Label
var wear: Label
var notice := ""
var notice_until := 0
var elapsed := 0.0
var originals := {}

func mount(panel, page: VBoxContainer) -> void:
	host = panel
	player = panel.actor
	field = Field.new(player)
	player.spell_cast.connect(_after_spell)
	var bar := HBoxContainer.new()
	page.add_child(bar)
	summary = _label(bar, "")
	summary.clip_text = true
	_button(bar, "reset", "全部关闭")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	page.add_child(scroll)
	var vsb: VScrollBar = scroll.get_v_scroll_bar()
	vsb.custom_minimum_size.x = 16
	var list_margin := MarginContainer.new()
	list_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_margin.add_theme_constant_override("margin_right", 10)
	scroll.add_child(list_margin)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	list_margin.add_child(list)
	_line(list, "体力", {"stamina":"无限体力", "exhaust":"立即力竭"})
	_line(list, "平衡", {"steady":"不会摔倒", "fall":"立刻摔倒"})
	_line(list, "快感 · 关闭时执行", {"zero":"快感清零", "peak":"快感拉满"})
	_line(list, "角色", {"stats":"属性拉满", "speed":"移动加速×2.5", "invisible":"隐身"})
	_line(list, "魔力", {"mana":"无限魔力", "reserve":"储存回满", "cooldown":"法术无冷却"})
	var sage_title := _line(list, "大贤者（下次施法必成功，冷却翻倍）", {"charge":"单次", "sage":"持续"})
	sage_title.clip_text = true
	sage_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_line(list, "行动", {"release":"解除押送", "immobile":"锁住行动"})
	_line(list, "拘束", {"auto":"拘束自动脱落", "strip":"强制取下拘束"})
	wear = _line(list, "拘束耐久", {"low":"极低（一秒脱缚）", "full":"拉满"})
	_line(list, "加固", {"reinforce":"加固全身拘束", "lock":"拘束全部上锁", "unlock":"解开全部锁"})
	_line(list, "敌人控制", {"patrol_normal":"常规", "pause":"巡逻暂停", "disable":"敌人失能"})
	_line(list, "机械", {"iron":"铁男过热停机", "turrets":"停用全部炮塔"})
	_line(list, "警戒", {"alert_normal":"常规", "alert_max":"拉满锁定", "alert_min":"清零锁定"})
	_line(list, "警报", {"alarm":"全图警报", "clear_alert":"警戒清零"})
	_line(list, "守卫", {"guard":"引来最近守卫", "custody":"强制被收押"})
	_line(list, "门禁", {"doors":"解锁所有门柜", "cards":"补门禁卡"})
	_line(list, "传送", {"exit":"传送出口", "box":"传送到最近箱柜"})
	_line(list, "状态", {"mark":"淫纹状态", "drive":"震动过载"})
	_line(list, "抽奖币", {"coins":"+100", "empty":"清空"})
	buttons.low.tooltip_text += " · 再点恢复原值"
	buttons.full.tooltip_text += " · 再点恢复原值"
	buttons.unlock.tooltip_text = "仅解锁，保留穿戴和耐久"
	buttons.strip.tooltip_text = "强制取下全部拘束（保留腿环）"
	buttons.reinforce.tooltip_text = "按初始耐久加固 20%，同时上锁"
	buttons.charge.tooltip_text = "下次施法不限部位、必定成功、冷却翻倍，已有一层时不叠加"
	buttons.sage.tooltip_text = "消耗后自动补一层，关闭时保留已有的一层"
	_refresh()

func _label(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font", host.UiFont)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", host.COL_GOLD)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _line(list: VBoxContainer, title: String, choices: Dictionary) -> Label:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", host.make_box(Color("#191831"), Color("#353056"), 10, 12, 6))
	list.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	card.add_child(line)
	var label := _label(line, title)
	for id in choices:
		_button(line, id, choices[id])
	return label

func _button(line: HBoxContainer, id: String, caption: String) -> void:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size = Vector2(88, 40)
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(invoke.bind(id))
	buttons[id] = button
	line.add_child(button)
	button.tooltip_text = "持续开关" if id in SWITCHES else "单次"
	if id in ["zero", "peak"]: button.tooltip_text = "关闭时执行最后一次选择"
	if id in ["patrol_normal", "alert_normal"]: button.tooltip_text = "停止强制控制"
	if id == "cards": button.tooltip_text = "给两名预备精英补门禁卡"

func _refresh() -> void:
	wear.text = "拘束耐久" if active.has("low") or active.has("full") else "拘束耐久 · 原值"
	for id in buttons:
		var selected: bool = active.has(id) or id == pending
		match id:
			"patrol_normal": selected = not active.has("pause") and not active.has("disable")
			"alert_normal": selected = not active.has("alert_min") and not active.has("alert_max")
		var style := "pill" if id in SWITCHES else "soft"
		host.style_button(buttons[id], "pill_active" if selected else style)
	_update_summary()

func _message(text: String) -> void:
	notice = text
	notice_until = Time.get_ticks_msec() + 2400

func _update_summary() -> void:
	if not pending.is_empty():
		summary.text = "关闭控制台时执行 • " + buttons[pending].text
	elif Time.get_ticks_msec() < notice_until:
		summary.text = notice
	else:
		summary.text = "持续 %d 项   ·   体力 %d   魔力 %d   快感 %d   抽奖币 %d" % [
			active.size(), player.stamina, player.mana, player.pleasure.value, player.build.progress.archive.coins]

func panel_visibility_changed() -> void:
	if not host.ui.visible and not pending.is_empty():
		var command := pending
		pending = ""
		player.pleasure.value = player.pleasure.maximum if command == "peak" else 0.0
		player.pleasure.changed.emit()
	_refresh()

func invoke(id: String) -> void:
	if id in SWITCHES:
		if active.has(id):
			_stop(id)
		else:
			for other in PARTNERS.get(id, []): _stop(other)
			active[id] = _snapshot(id)
			_hold(id)
	else:
		_once(id)
	_refresh()

func _once(id: String) -> void:
	match id:
		"reset":
			pending = ""
			for effect in active.keys(): _stop(effect)
		"peak", "zero":
			if host.ui.visible and host._tab == "trainer":
				pending = "" if pending == id else id
				if pending.is_empty():
					notice_until = 0
		"fall":
			_stop("steady")
			player._lose_balance()
		"exhaust":
			_stop("stamina")
			field.exhaust()
		"charge": _charge()
		"strip": strip_real()
		"reinforce":
			# 在真实基线上加固，避免将临时极低值保存为新基线。
			_restore_wear()
			player.body.reinforce_all()
			if active.has("low") or active.has("full"): _apply_wear()
		"lock", "unlock":
			for item in player.body._worn.values():
				# Binding.has_lock 的 setter 负责普通锁、特殊锁和全身衣双锁。
				item.has_lock = id == "lock"
			player.body.settle_equipment()
		"patrol_normal":
			_stop("pause")
			_stop("disable")
		"alert_normal":
			_stop("alert_min")
			_stop("alert_max")
		"clear_alert":
			if active.has("alert_min"): return
			_stop("alert_max")
			field.alert_to(0)
		"alarm": field.alarm()
		"exit", "box": field.teleport(id == "exit")
		"cards":
			if not field.issue_cards(): _message("尚未出现两名预备精英")
		"guard": field.lure_guard()
		"custody": field.force_custody()
		"coins", "empty":
			var progress = player.build.progress
			if not progress.workshop_coins(0 if id == "empty" else progress.archive.coins + 100):
				_message("抽奖币更新失败")
				push_warning("控制台：抽奖币更新失败")

func _snapshot(id: String):
	match id:
		"stats": return player.build.points
		"speed": return player.speed
		"invisible": return [player.invisible_left, player.invisible_cooldown]
		"mark": return player.pleasure.mark_left
		"drive": return player.overdrive_left
	return true

func _stop(id: String) -> void:
	if not active.has(id): return
	var before = active[id]
	active.erase(id)
	match id:
		"speed": player.speed = before
		"stats": set_points(before)
		"invisible":
			player.invisible_left = before[0]
			player.invisible_cooldown = before[1]
			player.visibility_spell_changed.emit(before[0] > 0.0)
		"immobile":
			if not active.has("steady") and not active.has("release"):
				player.restraint_controls = false
				player.restraint_moving = false
		"mark":
			player.pleasure.mark_left = before
			player.pleasure.changed.emit()
		"drive":
			player.overdrive_left = before
			for motor in player._active_motors.values(): motor.set_overdrive(before > 0.0)
		"full", "low": _restore_wear()
		"pause": field.resume(field.paused_units)
		"turrets": field.resume(field.frozen_mounts)
		"iron": field.resume_iron()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < PERIOD: return
	elapsed = fmod(elapsed, PERIOD)
	evaluate()
	if host.ui.visible: _update_summary()

func evaluate() -> void:
	for id in active.keys():
		if id not in ["alert_min", "alert_max"]: _hold(id)
	# 巡逻失能可能改变警戒，锁定最后结算。
	if active.has("alert_min"): field.alert_to(0)
	if active.has("alert_max"): field.alert_to(100)

func _hold(id: String) -> void:
	match id:
		"stamina": player.stamina = player.stamina_limit
		"mana": player.mana = player.mana_limit
		"reserve":
			if player.mana_stored != player.mana_storage_capacity:
				player.mana_stored = player.mana_storage_capacity
				player.mana_storage_changed.emit()
		"stats": set_points(Vector3i(20, 20, 20))
		"speed": player.speed = active.speed * 2.5
		"invisible":
			var entering: bool = player.invisible_left <= 0
			player.invisible_left = 10000.0
			player.invisible_cooldown = 0.0
			if entering: player.visibility_spell_changed.emit(true)
		"cooldown":
			if player.invisible_cooldown > 0 or not player.spell_cooldowns.is_empty() or not player.sage_cooldowns.is_empty():
				player.invisible_cooldown = 0.0
				player.spell_cooldowns.clear()
				player.sage_cooldowns.clear()
				player.cooldown_revision += 1
		"sage": _charge()
		"steady": player.balance.clear()
		"immobile": player.restraint_controls = true
		"release": field.release_escort()
		"auto": strip_real()
		"low", "full": _apply_wear()
		"alert_max": field.alert_to(100)
		"alert_min": field.alert_to(0)
		"pause", "disable": field.patrols(id == "disable")
		"iron": field.stop_iron()
		"turrets": field.freeze_turrets()
		"doors": field.unlock_doors()
		"mark":
			if player.pleasure.mark_left < 599.0: player.pleasure.apply_mark()
		"drive":
			if player.overdrive_left < 59.5: player.start_overdrive()

func _after_spell(_spell: Resource, _result: int, _method: int) -> void:
	if active.has("sage"): _charge()

func _charge() -> void:
	if not player.sage_ready:
		player.sage_ready = true
		player.cooldown_revision += 1

func set_points(value: Vector3i) -> void:
	if player.build.points == value: return
	var had_pack: bool = player.magic_proficiency >= 5
	player.build.points = value
	player._sync_stamina_limit()
	if had_pack != (player.magic_proficiency >= 5): player.inventory.changed.emit()

func strip_real() -> int:
	var body = player.body
	var count: int = body._worn.size()
	if count > int(body.wears_garter()) or body.upper_rope:
		host._clear_body(body, host.CLEAR_PRESERVE)
	return count - body._worn.size()

func _apply_wear() -> void:
	var changed := false
	var fitted := {}
	for item in player.body._worn.values():
		if fitted.has(item): continue
		fitted[item] = true
		if not originals.has(item): originals[item] = [item.durability, item.slip_durability]
		var minimum: float = K9Plus.FLOOR if K9Plus.is_plus(item) else 0.01
		var target: float = minimum if active.has("low") else item.max_durability
		if item.durability != target:
			item.durability = target
			changed = true
		if item.trait_of("slip_track"):
			var slip: float = minimum if active.has("low") else item.slip_max_durability
			if item.slip_durability != slip:
				item.slip_durability = slip
				changed = true
	for item in originals.keys():
		if not fitted.has(item): originals.erase(item)
	if changed: player.body.settle_equipment(false)

func _restore_wear() -> void:
	if originals.is_empty(): return
	for item in player.body._worn.values():
		if originals.has(item):
			item.durability = minf(item.max_durability, originals[item][0])
			item.slip_durability = minf(item.slip_max_durability, originals[item][1])
	originals.clear()
	player.body.settle_equipment(false)
