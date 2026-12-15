class_name ObjectiveBuffs
## M8: rewards from objectives (data/ObjectiveData.gd). Lair buffs go to the hero who lands the
## last hit on a lair (Venom, Frost: on-hit effects); troll and boss rewards go to the whole team
## (stat mods: damage_mult, speed_mult, armor_add).

const BOSS_BUFF_DURATION = 180.0  # boss team buffs list no duration in the data


static func lair_buff(hero, lair: Dictionary):
	var b = lair.get("buff", {})
	if b.is_empty() or hero == null or not is_instance_valid(hero) or hero.get("unit_kind") != "hero":
		return
	hero.bm.add(LairBuff.new(b), hero)


static func team_buff(match_node, killer_player, tb: Dictionary, source = null):
	"""tb: {name, duration?, mods}. Every living hero and troop of the killer's team gets it."""
	var key = "obj_" + str(tb.get("name", "buff")).to_lower().replace(" ", "_").replace("'", "")
	var dur = float(tb.get("duration", BOSS_BUFF_DURATION))
	for u in match_node.get_tree().get_nodes_in_group("units"):
		if u.is_alive() and u.unit_kind in ["hero", "troop"] and Teams.is_ally(u.player, killer_player):
			u.bm.add(make_mod_buff(key, tb.get("name", ""), tb.get("mods", {}), dur), source)


static func make_mod_buff(key: String, title: String, mods: Dictionary, seconds: float):
	var b = StatModBuff.new(key, seconds)
	b.title = title
	for k in mods:
		var v = mods[k]
		match k:
			"damage_mult":
				b.best_mult("attack_damage", v)
			"speed_mult":
				b.best_mult("move_speed", v)
			"attack_speed_mult":
				b.best_mult("attack_speed", v)
			"armor_add":
				b.best_flat("armour", Stats.points_from_fraction(v))
	return b


static func describe(mods: Dictionary) -> String:
	var parts = []
	for k in mods:
		var v = mods[k]
		match k:
			"damage_mult":
				parts.append("+%d%% damage" % int(round((v - 1.0) * 100)))
			"speed_mult":
				parts.append("+%d%% speed" % int(round((v - 1.0) * 100)))
			"attack_speed_mult":
				parts.append("+%d%% attack speed" % int(round((v - 1.0) * 100)))
			"armor_add":
				parts.append("+%d%% armour" % int(round(v * 100)))
	return ", ".join(parts)


class LairBuff extends Buff:
	var d = {}

	func _init(data = {}):
		d = data
		key = "lair_" + str(d.get("name", "buff")).to_lower()
		duration = float(d.get("duration", 45.0))
		title = d.get("name", "Lair buff")
		var oh = d.get("on_hit", {})
		tooltip = "Basic attacks deal +%d magic damage%s." % [int(oh.get("damage", 0)), " and slow" if oh.has("slow") else ""]
		add_type = Buff.AddType.REPLACE_EXISTING
		_apply_info()

	func on_hit(ctx):
		var t = ctx.target
		if t == null or not is_instance_valid(t) or not t.is_alive():
			return
		var oh = d.get("on_hit", {})
		if oh.get("damage", 0) > 0:
			Combat.deal_damage(host, t, float(oh.damage), Combat.MAGIC, Combat.SPELL, ["no_counter", "proc"])
		if oh.has("slow") and t.is_alive():
			t.bm.add(SlowBuff.new(1.0 - float(oh.slow), float(oh.get("slow_time", 1.0))), host)


# --- tower order (plan E2/E3, OMB): a road's outer tower falls before its inner tower, and the Town
# Center takes damage only once one road's inner tower is down. -----------------------------------
static func guard_city(outer: Array, inner: Array, town_center):
	"""outer[i] and inner[i] stand on road i. Called once when a city is founded (host)."""
	for i in range(min(outer.size(), inner.size())):
		inner[i].set_meta("tower_tier", "inner")
		outer[i].set_meta("tower_tier", "outer")
		inner[i].bm.add(TowerOrderBuff.new([outer[i]], "Its road's outer tower must fall first."), inner[i])
	if town_center != null and not inner.is_empty():
		town_center.bm.add(TowerOrderBuff.new(inner, "An inner tower must fall first."), town_center)


class TowerOrderBuff extends Buff:
	var guards = []

	func _init(guard_list = [], why = ""):
		guards = guard_list
		key = "tower_order"
		duration = 0.0
		title = "Protected"
		tooltip = why
		_apply_info()

	func protected() -> bool:
		for g in guards:
			if g != null and is_instance_valid(g) and g.is_alive():
				continue
			return false  # one guard down opens it
		return not guards.is_empty()

	func on_before_damage_taken(ctx):
		if protected():
			ctx.cancelled = true
