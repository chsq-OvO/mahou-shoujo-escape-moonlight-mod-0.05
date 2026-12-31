extends RefCounted
# Native 0.03-fix4 helper for the ported Moonlight trainer.
# The workshop does NOT use this file's option/slot logic: it keeps our own
# curated catalog (factory/cosmetic_restraints.gd). Only trainer support lives here.

const Binding := preload("res://player/restraint.gd")

var api
var actor: Node = null
var pure_mode := false

func _init(a, target = null) -> void:
	api = a
	actor = target

func set_pure_mode(value: bool) -> void:
	pure_mode = value
	if actor != null and is_instance_valid(actor):
		var b = actor.get("body")
		if b != null and is_instance_valid(b):
			var twin = actor.get("cosmetic_body")
			b.set("cosmetic_block_source", twin if pure_mode else null)

func log(msg) -> void:
	if api != null and api.active:
		api.log(str(msg))

func plog(msg) -> void:
	log(msg)

func notify(msg) -> void:
	if api != null and api.active:
		api.notify(str(msg))

func player():
	if actor != null and is_instance_valid(actor):
		return actor
	var tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var scene = tree.current_scene
	if scene != null:
		var p = scene.get("player")
		if p != null and is_instance_valid(p):
			return p
		var p2 = scene.find_child("Player", true, false)
		if p2 != null:
			return p2
	for node in tree.root.find_children("*", "", true, false):
		var sc = node.get_script()
		if sc != null and str(sc.resource_path) == "res://player/player.gd":
			return node
	return null

func real_body():
	var p = player()
	if p == null:
		return null
	var b = p.get("body")
	return b if b != null and is_instance_valid(b) else null

func body():
	# Real body is the default; pure_mode lets generic callers target the twin.
	if pure_mode:
		var p = player()
		if p != null:
			var twin = p.get("cosmetic_body")
			if twin != null and is_instance_valid(twin):
				return twin
	return real_body()

func stage():
	var tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var sc = tree.current_scene
	if sc == null:
		return null
	var script = sc.get_script()
	var sp := str(script.resource_path) if script != null else ""
	if sp.ends_with("title_screen.gd"):
		return null
	return sc

func real_worn() -> Dictionary:
	var b = real_body()
	if b == null:
		return {}
	var w = b.get("_worn")
	return w if w is Dictionary else {}

func real_worn_count() -> int:
	return real_worn().size()

func all_off_real() -> int:
	# Used by trainer rows 10/11 ("拘束自动脱落" / "强制取下拘束").
	var b = real_body()
	if b == null:
		return 0
	var before: int = real_worn_count()
	# Keep the original garter installed throughout, including during refresh.
	# Erasing a ring or sleeve may move another piece into a previously seen slot.
	for pass_i in range(before):
		var removed := false
		for slot in b._worn.keys():
			var item = b.binding_at(slot)
			if item == null or item.kind == Binding.Kind.GARTER:
				continue
			if b.erase_equipment(slot, &"removed"):
				removed = true
		if not removed:
			break
	if real_worn_count() != before:
		b.settle_equipment()
	return maxi(0, before - real_worn_count())
