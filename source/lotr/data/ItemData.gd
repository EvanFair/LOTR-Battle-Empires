class_name ItemData
## v4 items (plan E1). Data only: M7 builds the shop on it. Structure and costs from omoba-bevy
## items.json (tiers, components, bonuses); LOTR names; flat health and mana x3 for our pools.
## Stat keys match combat/Stats.gd mods: *_mult multiply, *_add and flat keys add.

const SLOTS = 6
const SELL_REFUND = 0.5
const MOVE_SPEED_CAP = 1.3  # items never raise move speed above +30%
const COMPONENT_CREDIT = 1.0  # owned components are fully credited when buying the upgrade
const SHOP_WHERE = ["city", "forge"]  # buy only at the Town Center (or a claimed forge outpost)

const ITEMS = {
	# --- consumables (tier 0, kept from v3) ---------------------------------------------------
	"lembas": {"name": "Lembas Bread", "tier": 0, "cost": 50, "consumable": true, "use": {"heal": 260},
		"omb": "vitality_gem", "desc": "Use: restore 260 health. One bite is enough to fill a grown man's stomach."},
	"athelas": {"name": "Athelas", "tier": 0, "cost": 80, "consumable": true, "use": {"heal": 150, "mana": 120},
		"omb": "vitality_gem", "desc": "Use: restore 150 health and 120 mana."},
	# --- tier 1 ------------------------------------------------------------------------------
	"elven_blade": {"name": "Elven Blade", "tier": 1, "cost": 80, "omb": "ember_blade",
		"stats": {"damage_mult": 1.12}, "desc": "+12% damage."},
	"swift_grip": {"name": "Swift Grip", "tier": 1, "cost": 80, "omb": "swift_grip",
		"stats": {"attack_speed_mult": 1.12}, "desc": "+12% attack speed."},
	"rohan_boots": {"name": "Rohan Boots", "tier": 1, "cost": 80, "omb": "trail_boots",
		"stats": {"speed_mult": 1.08}, "desc": "+8% movement speed."},
	"vitality_gem": {"name": "Vitality Gem", "tier": 1, "cost": 80, "omb": "vitality_gem",
		"stats": {"hp": 90}, "desc": "+90 health."},
	"focus_charm": {"name": "Focus Charm", "tier": 1, "cost": 100, "omb": "focus_charm",
		"stats": {"mana": 60, "ability_haste_mult": 1.1}, "desc": "+60 mana, abilities recharge 10% faster."},
	"guardian_crest": {"name": "Guardian Crest", "tier": 1, "cost": 120, "omb": "guardian_crest",
		"stats": {"hp": 45, "damage_mult": 1.06}, "desc": "+45 health, +6% damage."},
	"crit_shard": {"name": "Crit Shard", "tier": 1, "cost": 150, "omb": "crit_shard",
		"stats": {"crit_chance": 0.1}, "desc": "+10% critical chance."},
	"siphon_stone": {"name": "Siphon Stone", "tier": 1, "cost": 150, "omb": "siphon_stone",
		"stats": {"lifesteal": 0.06}, "desc": "+6% lifesteal on basic attacks."},
	# --- tier 2 ------------------------------------------------------------------------------
	"windrunner_boots": {"name": "Windrunner Boots", "tier": 2, "cost": 600, "omb": "windrunner_boots",
		"from": ["rohan_boots", "swift_grip"],
		"stats": {"speed_mult": 1.16, "attack_speed_mult": 1.22}, "desc": "+16% movement, +22% attack speed."},
	"dunedain_edge": {"name": "Dúnedain Edge", "tier": 2, "cost": 700, "omb": "duelist_edge",
		"from": ["elven_blade", "crit_shard"],
		"stats": {"damage_mult": 1.24, "crit_chance": 0.2}, "desc": "+24% damage, +20% critical chance."},
	"morgul_fang": {"name": "Morgul Fang", "tier": 2, "cost": 700, "omb": "vampiric_fang",
		"from": ["elven_blade", "siphon_stone"],
		"stats": {"damage_mult": 1.22, "lifesteal": 0.14}, "on_hit": {"grievous": 0.4, "duration": 3.0},
		"desc": "+22% damage, +14% lifesteal; hits cut the target's healing by 40%."},
	"istari_focus": {"name": "Istari Focus", "tier": 2, "cost": 650, "omb": "arcane_focus",
		"from": ["focus_charm", "vitality_gem"],
		"stats": {"hp": 180, "mana": 180, "ability_haste_mult": 1.25},
		"desc": "+180 health, +180 mana, abilities recharge 25% faster."},
	"dwarven_bulwark": {"name": "Dwarven Bulwark", "tier": 2, "cost": 650, "omb": "bulwark",
		"from": ["guardian_crest", "vitality_gem"],
		"stats": {"hp": 360, "damage_mult": 1.1}, "desc": "+360 health, +10% damage."},
	# --- tier 3 ------------------------------------------------------------------------------
	"anduril_shards": {"name": "Andúril Shards", "tier": 3, "cost": 1400, "omb": "tempest_blade",
		"from": ["dunedain_edge", "swift_grip"],
		"stats": {"damage_mult": 1.4, "attack_speed_mult": 1.35, "crit_chance": 0.3},
		"desc": "+40% damage, +35% attack speed, +30% critical chance."},
	"mithril_coat": {"name": "Mithril Coat", "tier": 3, "cost": 1500, "omb": "bloodreaver",
		"from": ["dwarven_bulwark", "guardian_crest"],
		"stats": {"hp": 400, "armor_add": 0.2, "tenacity": 0.3},
		"desc": "+400 health, +20% armour, crowd control on you lasts 30% less."},
	"phial_galadriel": {"name": "Phial of Galadriel", "tier": 3, "cost": 1400, "omb": "aether_crown",
		"from": ["istari_focus", "elven_blade"],
		"stats": {"hp": 300, "mana": 300, "damage_mult": 1.3, "ability_haste_mult": 1.35},
		"active": {"kind": "reveal", "radius": 12.0, "duration": 6.0, "cooldown": 60.0, "fears": ["shelob"]},
		"desc": "+300 health and mana, +30% damage, faster abilities. Use: reveal the area; Shelob flees."},
	"palantir_shard": {"name": "Palantír Shard", "tier": 3, "cost": 1400, "omb": "aether_crown",
		"from": ["istari_focus", "focus_charm"],
		"stats": {"mana": 360, "ability_haste_mult": 1.4, "ap": 40},
		"active": {"kind": "far_sight", "radius": 8.0, "duration": 5.0, "cooldown": 75.0},
		"desc": "+360 mana, abilities recharge 40% faster, +40 ability power. Use: see a distant spot."},
	"ring_barahir": {"name": "Ring of Barahir", "tier": 3, "cost": 1500, "omb": "bloodreaver",
		"from": ["morgul_fang", "guardian_crest"],
		"stats": {"hp": 270, "damage_mult": 1.38, "lifesteal": 0.22},
		"desc": "+270 health, +38% damage, +22% lifesteal."},
}

const ORDER = [
	"lembas", "athelas",
	"elven_blade", "swift_grip", "rohan_boots", "vitality_gem", "focus_charm", "guardian_crest",
	"crit_shard", "siphon_stone",
	"windrunner_boots", "dunedain_edge", "morgul_fang", "istari_focus", "dwarven_bulwark",
	"anduril_shards", "mithril_coat", "phial_galadriel", "palantir_shard", "ring_barahir",
]

# recommended builds per hero role (OMB recommended_items), first item first
const RECOMMENDED = {
	"fighter": ["elven_blade", "dunedain_edge", "windrunner_boots", "anduril_shards", "mithril_coat"],
	"tank": ["vitality_gem", "dwarven_bulwark", "rohan_boots", "mithril_coat", "ring_barahir"],
	"marksman": ["swift_grip", "dunedain_edge", "windrunner_boots", "anduril_shards", "ring_barahir"],
	"support": ["focus_charm", "istari_focus", "rohan_boots", "phial_galadriel", "mithril_coat"],
	"mage": ["focus_charm", "istari_focus", "rohan_boots", "palantir_shard", "phial_galadriel"],
	"assassin": ["elven_blade", "morgul_fang", "rohan_boots", "ring_barahir", "anduril_shards"],
}


static func total_cost(key: String) -> int:
	"""What the item costs with nothing owned: its own price (components are part of it, OMB style)."""
	return ITEMS[key]["cost"]


static func price_for(key: String, owned: Array) -> int:
	"""Price after crediting components the buyer already owns (each owned copy credited once)."""
	var left = owned.duplicate()
	var cost = float(ITEMS[key]["cost"])
	for part in _parts(key):
		if part in left:
			left.erase(part)
			cost -= ITEMS[part]["cost"] * COMPONENT_CREDIT
	return int(max(0.0, cost))


static func _parts(key: String) -> Array:
	"""Direct components only (OMB credits whole components, not their parts)."""
	var out = []
	for part in ITEMS[key].get("from", []):
		out.append(part)
	return out


static func recommended(hero_key: String) -> Array:
	var role = HeroKits.KITS.get(hero_key, {}).get("role", "fighter")
	return RECOMMENDED.get(role, RECOMMENDED["fighter"])


static func category(key: String) -> String:
	"""Shop tab (plan B8): Attack, Magic, Defence, Movement or Consumables."""
	var d = ITEMS[key]
	if d.get("consumable", false):
		return "Consumables"
	var st = d.get("stats", {})
	if st.has("speed_mult"):
		return "Movement"
	if st.has("ap") or st.has("ability_haste_mult") or st.has("mana"):
		return "Magic"
	if st.has("damage_mult") or st.has("attack_speed_mult") or st.has("crit_chance") or st.has("lifesteal"):
		return "Attack" if not (st.has("hp") and st.get("hp", 0) >= 300) else "Defence"
	return "Defence"


static func builds_into(key: String) -> Array:
	"""Items that use this one as a component."""
	var out = []
	for k in ORDER:
		if key in ITEMS[k].get("from", []):
			out.append(k)
	return out


static func after_buying(key: String, owned: Array) -> Array:
	"""The owned item keys once key is bought (owned components are consumed)."""
	var left = owned.duplicate()
	for part in _parts(key):
		if part in left:
			left.erase(part)
	left.append(key)
	return left
