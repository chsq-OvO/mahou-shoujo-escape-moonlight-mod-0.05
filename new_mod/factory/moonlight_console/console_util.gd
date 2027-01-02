extends RefCounted

# 0.05fix 关卡操作。每局独立持有已接管的节点，不搜索场景树。
const PATROL_SCRIPT := "res://factory/patrol.gd"

var actor
var paused_units := {}
var frozen_mounts := {}
var handled := {}
var overheated

func _init(player) -> void:
	actor = player

func encounter():
	return actor.get_node_or_null("../PatrolEncounter")

func _alive(unit) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.health > 0

func _freeze(node, saved: Dictionary) -> void:
	if not saved.has(node):
		saved[node] = node.is_physics_processing()
	node.set_physics_process(false)

func resume(saved: Dictionary) -> void:
	for node in saved:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			# A wreck stays a wreck. The encounter itself has no health.
			if node == encounter() or node.health > 0:
				node.set_physics_process(saved[node])
	saved.clear()

func patrols(disable: bool) -> void:
	var scene = encounter()
	if not scene: return
	# 暂停巡查/押送驱动；子节点的物理处理独立，铁男和炮塔仍可运行。
	if not disable: _freeze(scene, paused_units)
	for guard in scene.units:
		if not _alive(guard) or guard.get_script().resource_path != PATROL_SCRIPT: continue
		if not disable:
			_freeze(guard, paused_units)
		elif not handled.has(guard.get_instance_id()):
			handled[guard.get_instance_id()] = true
			# take_hit 在血量归零时自行调用 disabled_enemy，且可能同步增派巡逻。
			guard.take_hit(guard.health, false)

func freeze_turrets() -> void:
	var scene = encounter()
	if not scene: return
	for group in [scene.turrets, scene.iron_mounts]:
		for gun in group:
			if _alive(gun): _freeze(gun, frozen_mounts)

func stop_iron() -> void:
	var scene = encounter()
	if not scene or not _alive(scene.iron_unit): return
	var boss = scene.iron_unit
	var entering: bool = boss != overheated or boss.down_left <= 0
	if entering:
		overheated = boss
		if scene._carrier == boss: scene.interrupt_custody(boss)
		boss.special.cancel(boss)
		boss.release()
		boss.recoil = Vector2.ZERO
	boss.shield_left = 0.0
	boss.deploy_pending = false
	boss.heat = 0.0
	boss.overheat = 5.0
	boss.down_duration = 5.0
	boss.down_left = 5.0
	if entering:
		boss._sync_beam()
		boss.status_changed.emit()

func resume_iron() -> void:
	if _alive(overheated):
		overheated.overheat = 0.0
		overheated.down_left = 0.0
		overheated._tilt = 0.0
		overheated.status_changed.emit()
	overheated = null

func alert_to(target: int) -> void:
	var scene = encounter()
	if scene and scene.alert.value != target:
		scene.change_alert(target - scene.alert.value, true)

func alarm() -> void:
	var scene = encounter()
	if not scene: return
	scene.trigger_alarm(actor.global_position, 100, "mod")
	for guard in scene.units:
		if is_instance_valid(guard) and not guard.is_queued_for_deletion():
			guard.show_contact(true)

func release_escort() -> void:
	var scene = encounter()
	if scene and scene._carrier: scene.interrupt_custody(scene._carrier)
	actor.being_escorted = false
	actor.restraint_moving = false
	actor.restraint_controls = false

func nearest_guard():
	var scene = encounter()
	var nearest = null
	var best := INF
	if scene:
		for guard in scene.units:
			if not _alive(guard) or guard.get_script().resource_path != PATROL_SCRIPT: continue
			var distance: float = actor.global_position.distance_squared_to(guard.global_position)
			if distance < best:
				nearest = guard
				best = distance
	return nearest

func lure_guard() -> void:
	var guard = nearest_guard()
	if guard:
		guard.show_contact(true)
		guard.begin_chase(true)
		guard.investigate(actor.global_position)

func exhaust() -> void:
	actor.stamina = 0.0
	actor.exhausted = true

func force_custody() -> void:
	var scene = encounter()
	if not scene: return
	exhaust()
	scene.trigger_alarm(actor.global_position, 100, "mod")
	scene.damage_player(999)
	var guard = nearest_guard()
	if guard:
		actor.global_position = guard.global_position + Vector2.RIGHT * 12.0
		guard.show_contact(true)

func issue_cards() -> bool:
	var scene = encounter()
	# 官方函数直接索引两名预备精英，低警戒或住宅中可能尚未生成。
	if not scene or scene._reserve.size() < 2: return false
	scene._issue_vault_cards()
	return true

func unlock_doors() -> void:
	var stage = actor.get_parent()
	for group in ["openables", "containers"]:
		var fixtures = stage.get(group)
		if fixtures == null: continue
		for fixture in fixtures:
			if not is_instance_valid(fixture): continue
			# SearchFixture 的锁在其 door 上，通常也收录于 openables。
			var door = fixture.get("door") if group == "containers" else fixture
			if not door: door = fixture
			if "has_lock" in door: door.has_lock = false
			if "starts_locked" in door: door.starts_locked = false

func teleport(to_exit: bool) -> void:
	var stage = actor.get_parent()
	var point := Vector2.INF
	if to_exit:
		var gate = stage.get("exit_gate")
		if gate: point = gate.to_global(Vector2(0, 18))
	elif stage.get("containers") != null:
		var best := INF
		for box in stage.containers:
			if not is_instance_valid(box) or not box.door: continue
			var distance: float = actor.global_position.distance_squared_to(box.global_position)
			if distance < best:
				best = distance
				point = box.to_global(Vector2(0, box.footprint.end.y + 12))
	if point.is_finite():
		actor.velocity = Vector2.ZERO
		actor.global_position = point
		actor.reset_physics_interpolation()
