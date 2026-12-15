class_name Leadership
## BFME leadership (v4 plan C5): each living hero gives friendly troops around it the aura from
## HeroKits.KITS[hero].leadership. Host only; LotrMatch calls tick() every TICK seconds and each aura
## lasts a little longer than that, so it fades soon after the troop leaves the radius.

const TICK = 0.5
const LINGER = 1.0  # aura buff duration; refreshed every TICK while in range


static func tick(match_node):
	var heroes = []
	for unit in match_node.get_tree().get_nodes_in_group("units"):
		if unit.unit_kind == "hero" and unit.is_alive() and not HeroKits.leadership(unit.hero_key).is_empty():
			heroes.append(unit)
	if heroes.is_empty():
		return
	for unit in match_node.get_tree().get_nodes_in_group("units"):
		if unit.unit_kind != "troop" or not unit.is_alive():
			continue
		var faction = unit.spawn_params.get("faction", unit.player.faction if unit.player != null else "")
		for hero in heroes:
			if not Teams.is_ally(unit.player, hero.player):
				continue
			var l = HeroKits.leadership(hero.hero_key)
			if not l.get("global", false) \
					and unit.global_position.distance_to(hero.global_position) > HeroKits.LEADERSHIP_RADIUS:
				continue
			if not HeroKits.leads(hero.hero_key, faction, unit.unit_class):
				continue
			unit.bm.add(aura_buff(hero.hero_key, l["mods"]), hero)


static func aura_buff(hero_key: String, mods: Dictionary):
	"""One StatModBuff per leading hero (key lead_<hero>): best_* mods, so two heroes leading the
	same stat do not stack; the strongest applies."""
	var b = StatModBuff.new("lead_" + hero_key, LINGER)
	for m in mods:
		match m:
			"damage_mult":
				b.best_mult("attack_damage", mods[m])
			"attack_speed_mult":
				b.best_mult("attack_speed", mods[m])
			"speed_mult":
				b.best_mult("move_speed", mods[m])
			"range_mult":
				b.best_mult("attack_range", mods[m])
			"armor_add":
				b.best_flat("armour", Stats.points_from_fraction(mods[m]))
	return b
