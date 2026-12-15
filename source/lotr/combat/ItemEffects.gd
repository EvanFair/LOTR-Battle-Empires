class_name ItemEffects
## M7: what v4 items do beyond stats (data/ItemData.gd). Hero.recompute_stats calls sync() so a
## hidden buff carries every owned item's on_hit; Hero.use_item calls use_active() for actives.
##   on_hit grievous  -> basic hits cut the target's healing (Morgul Fang)
##   active reveal    -> enemies near the hero lose stealth; listed heroes (Shelob) are feared
##   active far_sight -> a short-lived vision ward at a chosen point (Palantir Shard)


static func sync(hero):
	var hits = []
	for it in hero.items:
		var oh = GameData.ITEMS[it.key].get("on_hit", {})
		if not oh.is_empty():
			hits.append(oh)
	var b = hero.bm.get_buff("item_on_hit")
	if hits.is_empty():
		if b != null:
			hero.bm.remove_by_key("item_on_hit")
		return
	if b == null:
		b = OnHitBuff.new()
		hero.bm.add(b, hero)
		b = hero.bm.get_buff("item_on_hit")
	if b != null:
		b.hits = hits


static func use_active(hero, a: Dictionary, pos = null) -> String:
	"""Run an item active. Returns "" or an error (nothing is spent on an error)."""
	var match_node = hero.get_tree().get_first_node_in_group("lotr_match")
	match a.get("kind", ""):
		"reveal":
			var r = float(a.get("radius", 10.0))
			for u in hero.get_tree().get_nodes_in_group("units"):
				if not u.is_alive() or not "bm" in u or not hero.is_enemy_of(u):
					continue
				if u.global_position.distance_to(hero.global_position) > r:
					continue
				u.bm.add(RevealBuff.new(float(a.get("duration", 6.0))), hero)
				if u.unit_kind == "hero" and u.get("hero_key") in a.get("fears", []):
					u.bm.add(FearBuff.new(2.0), hero)
			if match_node != null:
				match_node.fx("nova", hero.global_position, hero.global_position + Vector3(r, 0, 0))
			return ""
		"far_sight":
			var p = hero.global_position if pos == null else pos
			var ward = VisionWard.new()
			ward.player = hero.player
			ward.sight_range = float(a.get("radius", 8.0))
			ward.until = GameData.now() + float(a.get("duration", 5.0))
			var parent = match_node if match_node != null else hero.get_parent()
			parent.add_child(ward)
			ward.global_position = Vector3(p.x, 0.0, p.z)
			ward.join_groups()
			if match_node != null:
				match_node.fx("nova", ward.global_position, ward.global_position + Vector3(ward.sight_range, 0, 0))
			return ""
		"aura":
			# v3-style party buff (kept for data that still uses it)
			for u in hero.get_tree().get_nodes_in_group("units"):
				if not u.is_alive() or u.unit_kind not in ["hero", "troop"] or not Teams.is_ally(u.player, hero.player):
					continue
				if u.global_position.distance_to(hero.global_position) > a.radius:
					continue
				if a.has("heal"):
					Combat.heal(hero, u, float(a.heal))
				if a.has("stat"):
					u.bm.add(StatModBuff.from_data(a.stat, a.mult, a.duration), hero)
			return ""
	return "Unknown item ability"


static func vision_wards(tree) -> Array:
	return tree.get_nodes_in_group("vision_wards")


class OnHitBuff extends Buff:
	var hits = []

	func _init():
		key = "item_on_hit"
		duration = 0.0
		hidden = true
		_apply_info()

	func on_hit(ctx):
		if ctx.target == null or not is_instance_valid(ctx.target) or not ctx.target.is_alive():
			return
		for oh in hits:
			if oh.has("grievous"):
				ctx.target.bm.add(GrievousWoundsBuff.new(oh.grievous, oh.get("duration", 3.0)), host)


class RevealBuff extends Buff:
	func _init(seconds = 6.0):
		key = "item_reveal"
		negative = true
		duration = seconds
		title = "Revealed"
		tooltip = "Seen through stealth."
		_apply_info()

	func on_update_status(status):
		super(status)
		status.revealed = true


class VisionWard extends Node3D:
	## Vision only (no body): fog and unit visibility treat it like a unit that sees.
	var player = null
	var sight_range = 8.0
	var until = 0.0

	func join_groups():
		var m = get_tree().get_first_node_in_group("lotr_match")
		var local = m.get("local_player") if m != null else null
		if local == null or Teams.is_ally(player, local):
			add_to_group("revealed_units")
			add_to_group("vision_wards")

	func is_revealing():
		return GameData.now() < until

	func _physics_process(_delta):
		if GameData.now() >= until:
			queue_free()
