"""Prepare extra upstream UI probes for the eight-pocket rules in a test copy."""
from pathlib import Path


def prepare(folder: Path):
    def source(name):
        return (folder / ("verify_" + name + ".gd")).read_text(encoding="utf-8")

    def save(name, code):
        (folder / ("verify_" + name + "_005.gd")).write_text(code, encoding="utf-8", newline="\n")

    # Departure uses the official quota. A run always serializes eight pockets.
    archive = source("archive")
    for old, new in [
        ("bag.pockets.size() == 3 and not bag.pockets[2]", "bag.pockets.size() == 8 and bag.pockets.slice(2).count(null) == 6"),
        ("bag.pockets.count(null)==1", "bag.pockets.count(null)==6"),
        ("before.items.pockets.size() == count", "before.items.pockets.size() == 8"),
        ("before.items.pockets = [] if rank == 0 else [0]", "before.items.pockets = [] if rank == 0 else ([0,0,0,0,0] if rank == 5 else [0,0,0,0,0,0])"),
        ("bag.pockets.size() == count, \"resize old save", "bag.pockets.size() == 8 and bag.pockets.count(null) == 8, \"resize old save"),
        ("bag.pockets.size() == count and bag.pockets.all(", "bag.pockets.size() == 8 and bag.pockets.count(null) == 8-count and bag.pockets.slice(0,count).all("),
        ("not bag.pockets.has(null)", "bag.pockets.size() == 8 and bag.pockets.count(null) == 8-count and not bag.pockets.slice(0,count).has(null)"),
        ("old.items.pockets.pop_back()", 'old.items.pockets.resize(7)\n\tcheck(not Slots._can_restore(old),"reject seven pockets")\n\told.items.pockets.resize(stock.size())'),
        ("bag.pockets.size() == count and not bag.pockets[-1]", "bag.pockets.size() == 8 and bag.pockets.count(null) == 8-stock.size()"),
    ]:
        if archive.count(old) != 1:
            raise ValueError(f"Upstream archive assertion changed: {old}")
        archive = archive.replace(old, new)
    save("archive", archive)

    # pocket_echo needs an accessible backpack. Keep all upstream noise checks.
    departure = source("departure_terms")
    setup = '\tTerms.install({"pocket_echo":2})\n\tactor.mana = 40'
    if departure.count(setup) != 1:
        raise ValueError("Upstream pocket_echo setup changed")
    save("departure_terms", departure.replace(setup, "\tactor.magic_proficiency = 5\n" + setup))

    circle = source("exit_circle")
    old = "returned.pockets.count(null)==4"
    if circle.count(old) != 1:
        raise ValueError("Upstream exit-circle inventory assertion changed")
    save("exit_circle", circle.replace(old, "returned.pockets.size()==8 and returned.pockets.count(null)==8"))

    # There are only nine distinct tool types for ten test cells.
    layout = source("field_layout").replace("stage.Loot.tool(index)", "stage.Loot.tool(index % stage.Loot.Catalog.ids(\"tool\").size())")
    layout = layout.replace("var storage := range(bag.Slot.size()", "if actor.magic_proficiency < 5: actor.magic_proficiency = 5\n\tvar storage := range(bag.Slot.size()")
    layout = layout.replace('"loaded tray and bag clear " + control.name', '"loaded tray and bag clear " + control.name + str([control.get_global_rect(),tray,bar.get_global_rect(),control==panel.gear_surface,control==panel.portrait])')
    layout = layout.replace('"loaded inventory slot %d" % slot','"loaded inventory slot %d" % slot + str([bar.get_global_rect(),bounds,bag.drag_item(slot)!=null,button.is_visible_in_tree()])')
    layout = layout.replace('"wave controls clear item actions"', '"wave controls clear item actions" + str([switches,panel.bag.item_row.get_global_rect(),panel.moves.boost.get_global_rect()])')
    layout = layout.replace('"compact success chance"', '"compact success chance"+str([magic.readouts[actor.PERCEPTION].title.visible,magic.readouts[actor.PERCEPTION].clock.visible,magic.readouts[actor.PERCEPTION].has_state])')
    save("field_layout", layout)
    save("interface_scale", source("interface_scale").replace("verify_field_layout.gd", "verify_field_layout_005.gd"))

    drag = source("inventory_drag")
    drag = drag.replace("var rail: Rect2 = bar.manipulate", "var rail: Rect2 = bar.storage_grid")
    drag = drag.replace('bar.inventory.pockets.size() + (2 if both else 0)', '(8 if bar.player.magic_proficiency >= 5 else 0) + (2 if both else 0)')
    drag = drag.replace("cells[i].position.x == leg.position.x and cells[i].end.y <= leg.position.y", "cells[i+6].position.x == leg.position.x and cells[i+6].position.y >= leg.end.y")
    drag = drag.replace("pockets aligned above thigh slots", "thigh slots aligned above right pockets")
    # Touch above the lower row now targets a pocket directly. Also exercise
    # the raised drag preview with the finger just below that row.
    drag = drag.replace('Vector2(leg.x - 4, store.y + 33)', 'Vector2(store.x - 4, store.y + 27)')
    drag = drag.replace('bar.buttons[Inventory.THIGH_START].get_global_rect().has_point(release)', 'cell.get_global_rect().end.y < release.y and bar.buttons[pocket].get_global_rect().has_point(release+Drag.PREVIEW_OFFSET)')
    drag = drag.replace('touch preview above thigh slot', 'raised touch preview on pocket')
    drag = drag.replace('pocket+3', 'pocket+7').replace('bag.pockets[3]', 'bag.pockets[7]').replace('fourth pocket','eighth pocket')
    drag = drag.replace('var count := 2 if rank < 5 else (3 if rank < 10 else 4)', '''var count := 8
		if rank < 5:
			check(not actor.can_move_pocket(Right,pocket) and not bar.pocket_row.visible and not bar.upper_pocket_row.visible, "closed rows at %d" % rank)
			var kept = bag.item_at(Right)
			actor.mana = 10
			check(not actor.move_pocket(Right,pocket+7) and bag.item_at(Right)==kept and actor.mana==10,"closed pocket preserves item and mana")
			continue''')
    save("inventory_drag", drag)
