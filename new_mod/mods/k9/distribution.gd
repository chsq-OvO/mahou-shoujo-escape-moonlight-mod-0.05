extends RefCounted

const Gear = preload("res://mods/k9/equipment.gd")
const B = Gear.B
const C = Gear.C
const Terms = Gear.Terms
const K = Gear.K
const A = preload("res://mods/k9/actions.gd")
const ARMS := [&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm"]
const FRONT := &"armbinder"
const HIND := &"thigh_root"
const ENTRY := &"k9.set"

# The title preview passes the draft, before RunState installs it. Scope the
# draft modifiers to this synchronous call and keep the live counters intact.
# Plan both accessories in order. An existing tail does not consume another
# slot, and an occupied egg slot must never be confused with the next free one.
static func _accessory_slots(body, slots: Array) -> void:
	if not body.is_worn(&"eyes"): slots.append(&"eyes")
	if body.blocked_by_chastity(&"anus_inner"): return
	var needs_tail := true
	for point in body.egg_slots():
		if body.binding_at(point).kind == B.Kind.K9_TAIL: needs_tail = false
	var count := int(needs_tail)
	if body.egg_slots(&"vagina_inner").is_empty() and not body.is_worn(&"vagina_inner"):
		count += 1
	for point in B.EGG_SLOTS:
		if count == 0: break
		if not body.is_worn(point):
			slots.append(point)
			count -= 1

static func _gag_slots(body, slots: Array) -> void:
	slots.append(&"mouth")
	for point in [B.PLUG_CORE, B.MUZZLE]:
		if body.is_worn(point): slots.append(point)

static func _opening_blocked(rules, body, rng: RandomNumberGenerator) -> bool:
	if body.block_new_bindings: return true
	if not is_instance_valid(body.cosmetic_block_source): return false
	var slots := [FRONT, HIND]
	_gag_slots(body, slots)
	_accessory_slots(body, slots)
	if rules.order.has("heels"): slots.append_array([&"footwear", &"sole", &"toes"])
	if body.appearance_blocked(slots): return true
	# Extra starting pieces are random. Use the same clean model as the title
	# preview and a private RNG so a refusal never advances the live stream.
	if rules.order.get("extra", 0) > 0:
		var model = body.get_script().new()
		model.primary_family = body.primary_family
		var roll := RandomNumberGenerator.new()
		roll.seed = rng.seed
		roll.state = rng.state
		_issue_opening(rules, model, roll)
		var blocked: bool = body.appearance_blocked(model._worn.keys())
		model.free()
		return blocked
	return false

static func opening(rules, body, rng: RandomNumberGenerator) -> void:
	if not _opening_blocked(rules, body, rng):
		_issue_opening(rules, body, rng)

static func _issue_opening(rules, body, rng: RandomNumberGenerator) -> void:
	var selection: Dictionary = rules.order
	var mode: int = selection[K.KEY]
	var previous := Terms.active
	var counters := Terms.counters
	var former := Terms.old_run()
	var danger := Terms.danger
	if selection != previous:
		Terms.install(selection)
	Gear.add_paw(body,C.FRONT,rules.value)
	Gear.add_paw(body,C.HIND,rules.value)
	var gag := B.new(B.Kind.HARNESS_GAG)
	gag.dildo_gag = mode == 3 and rng.randi_range(0,1) == 1
	body.commit_binding(&"mouth",gag)
	_accessories(body,rules.tier,rng,true)
	rules.finish_order(body,rng,false,true)
	# The base game gives each device its own random stream. Seed those too,
	# after the outfit rolls so their internal choices never affect the gag.
	for slot in body.egg_slots():
		var motor = body.binding_at(slot).motor
		motor.rng.seed = rng.randi()
		motor.configure(rules.tier)
	if selection != previous:
		Terms.install(previous,counters,former)
		Terms.danger = danger

static func _accessories(body, tier: int, rng: RandomNumberGenerator, start: bool) -> void:
	if not body.is_worn(&"eyes"):
		var mask := B.new(B.Kind.BLINDFOLD)
		mask.has_lock = rng.randi_range(0,1) == 1 if start else tier == 3
		body.commit_binding(&"eyes",mask)
	Gear.add_tail(body,tier)
	if body.egg_slots(&"vagina_inner").is_empty() and not body.is_worn(&"vagina_inner"):
		body.equip_egg(&"vagina_inner",tier)

static func has_paw(body) -> bool:
	return A.front(body) or A.hind(body)

static func eligible(body, alert: int) -> bool:
	if not Terms.rank(K.KEY) or alert < 50 or alert >= 100: return false
	if body.miracle_rank >= 2 or has_paw(body) or body.is_worn(B.SUIT_FRONT): return false
	return (not ARMS.any(body.is_worn) or not A.LEGS.any(body.is_worn)
		or (ARMS.all(body.is_worn) and A.LEGS.all(body.is_worn)))

static func _front_slots(full: bool) -> Array:
	var slots := [FRONT] + B.Upper.SHOULDERS + B.Upper.INNER_SHOULDERS.values() + B.SLEEVE_BANDS.keys() + A.HAND
	if full: slots.append_array(ARMS)
	return slots

static func _clear_front(body, full: bool) -> void:
	# A prayer sleeve can carry a liner. Remove the whole conflicting stack.
	body.erase_upper_rope(true)
	for slot in _front_slots(full):
		body.erase_equipment(slot)

static func _replace_paw(body, slot: StringName, plus: bool) -> bool:
	var existing = body.binding_at(slot)
	return not existing or existing.k9_spec.is_empty() or (plus and existing.k9_spec != C.PLUS)

static func _replace_gag(body) -> bool:
	var current = body.binding_at(&"mouth")
	return not (current and current.dildo_gag and current.trait_of("ball"))

# Check the entire batch before the first removal, signal, or random draw.
# A custody upgrade may remove a suit before entering fit().
static func _fit_blocked(body, custody: bool, plus: bool) -> bool:
	if body.block_new_bindings: return true
	if not is_instance_valid(body.cosmetic_block_source): return false
	var slots := []
	if custody and body.is_worn(B.SUIT_FRONT): slots.append(B.SUIT_FRONT)
	var first := not A.present(body)
	var front := not A.front(body)
	if (front or plus) and _replace_paw(body, FRONT, plus):
		slots.append_array(_front_slots(not has_paw(body)))
		for point in body._worn:
			var piece = body.binding_at(point)
			if piece.upper_rope or piece.is_chest_rope: slots.append(point)
		var hook = body.binding_at(B.BEADS)
		if hook and hook.kind == B.Kind.ANAL_HOOK:
			for wrist in [&"wrist", B.Upper.WRIST_SLOT]:
				if body.hook_anchor(wrist, body.binding_at(wrist)):
					slots.append(B.BEADS)
					break
	if (first or custody or not front) and _replace_paw(body, HIND, plus):
		slots.append_array(A.LEGS)
		if body.is_worn(B.WAND): slots.append(B.WAND)
	if first and _replace_gag(body): _gag_slots(body, slots)
	_accessory_slots(body, slots)
	return body.appearance_blocked(slots)

static func _fit_paw(body, front: bool, alert: int, full: bool, plus: bool) -> StringName:
	var slot := FRONT if front else HIND
	var existing = body.binding_at(slot)
	var locked := alert >= 70 and not plus
	if existing and not existing.k9_spec.is_empty():
		if not plus or existing.k9_spec == C.PLUS: return &""
		locked = existing.has_lock
	if front:
		_clear_front(body,full)
	else:
		for point in A.LEGS: body.erase_equipment(point)
	body.settle_equipment()
	return slot if Gear.add_paw(body,C.FRONT if front else C.HIND,alert,plus,locked) else &""

# A single remaining paw keeps the set eligible for repair even below 50.
# A tail alone never bypasses the draw. On a hit it starts with the front.
static func fit(body, rules, rng: RandomNumberGenerator, custody := false, plus := false) -> StringName:
	if not Terms.rank(K.KEY) or body.miracle_rank >= 2 or body.is_worn(B.SUIT_FRONT): return &""
	if rules.value < 50 and not has_paw(body): return &""
	if rules.value >= 100 and not (custody and plus and Terms.rank(K.KEY) == 3): return &""
	if not custody and not has_paw(body) and not eligible(body,rules.value): return &""
	var first := not A.present(body)
	if _fit_blocked(body, custody, plus): return &""
	var full := first or custody
	var front := not A.front(body)
	var added := &""
	if front or plus: added = _fit_paw(body,true,rules.value,not has_paw(body),plus)
	if full or not front:
		var other := _fit_paw(body,false,rules.value,full,plus)
		if added == &"": added = other
	if first:
		var current = body.binding_at(&"mouth")
		if not (current and current.dildo_gag and current.trait_of("ball")):
			body.erase_equipment(&"mouth")
			var gag := B.new(B.Kind.BALL_GAG if rng.randi_range(0,1) == 0 else B.Kind.BIT_GAG)
			gag.has_lock = rules.tier == 3
			body.commit_binding(&"mouth",gag)
	_accessories(body,rules.tier,rng,false)
	return added

static func _remove_k9(body) -> void:
	for slot in [FRONT,HIND] + B.EGG_SLOTS:
		var item = body.binding_at(slot)
		if item and item.trait_of("k9"): body.erase_equipment(slot)
	body.settle_equipment()

# Plan the suit transition before any paw, tail, ankle or suit is removed.
static func _suit_blocked(body, iron: bool, retire: bool) -> bool:
	var slots := []
	if retire:
		for point in [FRONT,HIND] + B.EGG_SLOTS:
			var piece = body.binding_at(point)
			if piece and piece.trait_of("k9"): slots.append(point)
		if body.is_worn(HIND) and HIND in slots and body.is_worn(B.WAND):
			slots.append(B.WAND)
	if not body.is_worn(B.SUIT_FRONT) or (iron and not body.sealed_suit):
		slots.append(B.SUIT_FRONT)
		if body.wearing_stocks: slots.append(&"ankle")
		if body.upper_rope and body.upper_back_method not in [-1, B.Upper.Back.STRAIGHT] and not body.wearing_prayer_bag():
			for point in body._worn:
				if body.binding_at(point).upper_rope: slots.append(point)
	return body.appearance_blocked(slots)

# Called after the custody alert increase, before constructing the fitting queue.
static func prepare_custody(body, rules, rng: RandomNumberGenerator, iron: bool) -> bool:
	var mode := Terms.rank(K.KEY)
	if body.miracle_rank >= 2: return true
	if mode and rules.value == 100 and not (iron and mode == 3):
		if _suit_blocked(body, iron, true): return false
		if A.present(body): _remove_k9(body)
		if not iron and not body.is_worn(B.SUIT_FRONT):
			if body.wearing_stocks: body.remove_binding(&"ankle")
			if not body.can_wear_suit() and body.upper_rope:
				body.straighten_upper_rope()
	elif mode == 3 and rules.value >= 50:
		if _fit_blocked(body, true, iron): return false
		if body.is_worn(B.SUIT_FRONT): body.remove_binding(B.SUIT_FRONT)
		fit(body,rules,rng,true,iron)
		return true
	elif mode and A.front(body) != A.hind(body):
		if _fit_blocked(body, false, false): return false
		fit(body,rules,rng)
	elif mode and iron and not A.present(body) and _suit_blocked(body, true, false):
		return false
	if iron: body.fit_iron_suit()
	return true

static func custody_slots(body, rules, rng: RandomNumberGenerator, iron: bool) -> Array:
	if not prepare_custody(body,rules,rng,iron): return []
	var slots: Array = rules.uniform_slots(body,rng,true)
	if A.present(body):
		slots = slots.filter(func(point): return not A.blocks(body,point))
	return slots
