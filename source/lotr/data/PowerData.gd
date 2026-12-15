class_name PowerData
## v4 team powers, the BFME spellbook (plan C7). Data only: M9 builds the spellbook on it.
## Each faction has 10 powers in 3 tiers. The team earns power points from feats and spends them
## together; a power must have one power of the tier below unlocked first. Cooldowns are long.

const TIER_COST = [1, 2, 4]  # power points to unlock a tier-1 / tier-2 / tier-3 power
const POINTS = {"hero_kill": 1, "lair_clear": 1, "tower_claim": 1, "troll": 2, "boss": 2}
const POINTS_CAP = 30

const POWERS = {
	"gondor": {
		"rally": {"name": "Rally", "tier": 1, "kind": "ally_buff", "radius": 14.0, "duration": 10.0,
			"mods": {"damage_mult": 1.2}, "cooldown": 120.0, "desc": "Allied hordes in the area fight 20% harder."},
		"heal": {"name": "Healing", "tier": 1, "kind": "heal_zone", "radius": 10.0, "heal": 300,
			"cooldown": 120.0, "desc": "Heal every ally in the area."},
		"arrow_volley": {"name": "Arrow Volley", "tier": 1, "kind": "bombard", "radius": 8.0,
			"damage": 180, "waves": 3, "cooldown": 150.0, "desc": "Three volleys of arrows on an area."},
		"citadel_watch": {"name": "Citadel Watch", "tier": 1, "kind": "reveal", "radius": 18.0,
			"duration": 20.0, "cooldown": 90.0, "desc": "Reveal an area of the map."},
		"elven_allies": {"name": "Elven Allies", "tier": 2, "kind": "summon", "horde": "elven_allies",
			"count": 10, "duration": 40.0, "cooldown": 240.0, "desc": "A horde of elven archers joins you."},
		"rangers_mark": {"name": "Rangers' Mark", "tier": 2, "kind": "enemy_debuff", "radius": 10.0,
			"duration": 10.0, "mods": {"armor_add": -0.2}, "cooldown": 200.0,
			"desc": "Enemies in the area lose 20% armour."},
		"beacons": {"name": "Light the Beacons", "tier": 2, "kind": "team_buff", "duration": 30.0,
			"mods": {"speed_mult": 1.15}, "cooldown": 240.0, "desc": "Every ally moves 15% faster."},
		"eagles": {"name": "Eagles of Manwë", "tier": 2, "kind": "bombard", "radius": 10.0, "damage": 320,
			"stun": 1.0, "cooldown": 260.0, "desc": "Eagles strike an area, stunning enemies."},
		"king_returns": {"name": "The King Returns", "tier": 3, "kind": "team_buff", "duration": 30.0,
			"mods": {"damage_mult": 1.25, "armor_add": 0.15}, "cooldown": 420.0,
			"desc": "Every ally fights 25% harder and takes less damage."},
		"army_of_the_dead": {"name": "Army of the Dead", "tier": 3, "kind": "summon", "ultimate": true,
			"horde": "army_of_the_dead", "count": 24, "duration": 45.0, "cooldown": 600.0,
			"desc": "The oath-breakers sweep the field."},
	},
	"rohan": {
		"rally": {"name": "Rally of the Mark", "tier": 1, "kind": "ally_buff", "radius": 14.0,
			"duration": 10.0, "mods": {"speed_mult": 1.2}, "cooldown": 120.0,
			"desc": "Allied hordes in the area move 20% faster."},
		"heal": {"name": "Healing", "tier": 1, "kind": "heal_zone", "radius": 10.0, "heal": 300,
			"cooldown": 120.0, "desc": "Heal every ally in the area."},
		"spy_out": {"name": "Spy Out the Land", "tier": 1, "kind": "reveal", "radius": 18.0,
			"duration": 20.0, "cooldown": 90.0, "desc": "Reveal an area of the map."},
		"horse_lords": {"name": "Horse Lords", "tier": 1, "kind": "class_buff", "classes": ["rider"],
			"duration": 30.0, "mods": {"hp_mult": 1.15}, "cooldown": 150.0, "desc": "Your cavalry gain 15% health."},
		"ents": {"name": "Ents of Fangorn", "tier": 2, "kind": "summon", "horde": "ents", "count": 2,
			"duration": 40.0, "cooldown": 260.0, "desc": "Two Ents march with you."},
		"elven_wood": {"name": "Elven Wood", "tier": 2, "kind": "field", "radius": 10.0, "duration": 20.0,
			"ally_mods": {"armor_add": 0.2}, "enemy_mods": {"speed_mult": 0.8}, "cooldown": 220.0,
			"desc": "A wood that shields allies and slows enemies."},
		"arrow_wind": {"name": "Arrow Wind", "tier": 2, "kind": "bombard", "radius": 10.0, "damage": 300,
			"waves": 3, "cooldown": 240.0, "desc": "Arrows darken the sky over an area."},
		"beacons": {"name": "Answer the Beacons", "tier": 2, "kind": "team_buff", "duration": 30.0,
			"mods": {"damage_mult": 1.12}, "cooldown": 240.0, "desc": "Every ally fights 12% harder."},
		"eorlingas": {"name": "Forth Eorlingas", "tier": 3, "kind": "summon", "horde": "rohirrim_charge",
			"count": 20, "duration": 25.0, "cooldown": 420.0, "desc": "A great charge of the Rohirrim."},
		"dawn_riders": {"name": "Dawn of the Riders", "tier": 3, "kind": "team_buff", "ultimate": true,
			"duration": 30.0, "mods": {"damage_mult": 1.3, "speed_mult": 1.2}, "cleanse": true,
			"cooldown": 600.0, "desc": "Every ally is cleansed, faster and stronger."},
	},
	"mordor": {
		"eye": {"name": "Eye of Sauron", "tier": 1, "kind": "ally_buff", "radius": 14.0, "duration": 10.0,
			"mods": {"damage_mult": 1.2}, "cooldown": 120.0, "desc": "Allied hordes in the area fight 20% harder."},
		"heal": {"name": "Tainted Land", "tier": 1, "kind": "heal_zone", "radius": 10.0, "heal": 300,
			"cooldown": 120.0, "desc": "Heal every ally in the area."},
		"crebain": {"name": "Crebain", "tier": 1, "kind": "reveal", "radius": 18.0, "duration": 20.0,
			"cooldown": 90.0, "desc": "Reveal an area of the map."},
		"orc_horde": {"name": "Orc Horde", "tier": 1, "kind": "summon", "horde": "orc_horde", "count": 10,
			"duration": 40.0, "cooldown": 150.0, "desc": "A free horde of orcs."},
		"darkness": {"name": "Darkness", "tier": 2, "kind": "field", "radius": 14.0, "duration": 30.0,
			"ally_mods": {"damage_mult": 1.15}, "enemy_mods": {"damage_mult": 0.85}, "cooldown": 240.0,
			"desc": "Allies fight harder and enemies weaker in the shadow."},
		"fell_beast": {"name": "Fell Beast Strike", "tier": 2, "kind": "bombard", "radius": 6.0,
			"damage": 360, "fear": 2.0, "cooldown": 240.0, "desc": "A Fell Beast swoops on an area."},
		"mumakil": {"name": "Mûmakil", "tier": 2, "kind": "summon", "horde": "mumak", "count": 1,
			"duration": 45.0, "cooldown": 280.0, "desc": "A Mûmak joins the fight."},
		"terror": {"name": "Terror", "tier": 2, "kind": "enemy_debuff", "radius": 12.0, "duration": 4.0,
			"troop_flee": 4.0, "cooldown": 220.0, "desc": "Enemy troops in the area flee."},
		"nazgul": {"name": "Wings of the Nazgûl", "tier": 3, "kind": "bombard", "radius": 14.0, "damage": 500,
			"fear": 2.5, "cooldown": 420.0, "desc": "The Nine sweep an area."},
		"balrog": {"name": "Balrog", "tier": 3, "kind": "summon", "ultimate": true, "horde": "balrog",
			"count": 1, "duration": 45.0, "cooldown": 600.0, "desc": "The Balrog rises."},
	},
	"isengard": {
		"industry": {"name": "Industry", "tier": 1, "kind": "economy", "supplies_mult": 1.25,
			"duration": 60.0, "cooldown": 150.0, "desc": "25% more Supplies for a minute."},
		"heal": {"name": "Healing Pits", "tier": 1, "kind": "heal_zone", "radius": 10.0, "heal": 300,
			"cooldown": 120.0, "desc": "Heal every ally in the area."},
		"crebain": {"name": "Crebain of Dunland", "tier": 1, "kind": "reveal", "radius": 18.0,
			"duration": 20.0, "cooldown": 90.0, "desc": "Reveal an area of the map."},
		"fortitude": {"name": "Fortitude", "tier": 1, "kind": "ally_buff", "radius": 14.0, "duration": 10.0,
			"mods": {"armor_add": 0.2}, "cooldown": 120.0, "desc": "Allied hordes in the area take less damage."},
		"wild_men": {"name": "Wild Men of Dunland", "tier": 2, "kind": "summon", "horde": "wild_men",
			"count": 12, "duration": 40.0, "cooldown": 240.0, "desc": "Dunlendings join your army."},
		"warg_sentry": {"name": "Warg Sentry", "tier": 2, "kind": "summon", "horde": "warg_pack",
			"count": 6, "duration": 40.0, "cooldown": 220.0, "desc": "A pack of wargs guards an area."},
		"fire_pits": {"name": "Fires of Isengard", "tier": 2, "kind": "bombard", "radius": 8.0, "damage": 340,
			"burn": 40, "cooldown": 240.0, "desc": "The ground erupts in fire."},
		"uruk_tide": {"name": "Uruk Tide", "tier": 2, "kind": "team_buff", "duration": 30.0,
			"mods": {"damage_mult": 1.12}, "cooldown": 240.0, "desc": "Every ally fights 12% harder."},
		"flood": {"name": "Devastation", "tier": 3, "kind": "bombard", "radius": 14.0, "damage": 500,
			"siege": true, "cooldown": 420.0, "desc": "A blast that levels buildings."},
		"orthanc_fire": {"name": "Fire of Orthanc", "tier": 3, "kind": "wave", "ultimate": true,
			"width": 6.0, "damage": 600, "non_hero_mult": 1.0, "cooldown": 600.0,
			"desc": "A wall of fire crosses the map."},
	},
}

# summoned hordes not already in HeroKits.SUMMONS
const SUMMONS = {
	"elven_allies": {"name": "Elven Allies", "class": "archer", "hp_mult": 1.2},
	"ents": {"name": "Ents", "class": "heavy", "hp_mult": 6.0, "siege": true},
	"orc_horde": {"name": "Orc Horde", "class": "infantry"},
	"mumak": {"name": "Mûmak", "class": "heavy", "hp_mult": 12.0, "trample": true},
	"balrog": {"name": "Balrog", "class": "heavy", "hp_mult": 20.0, "fear_aura": 6.0},
	"wild_men": {"name": "Wild Men of Dunland", "class": "infantry"},
}


static func powers(faction: String) -> Dictionary:
	return POWERS.get(faction, {})


static func cost(faction: String, key: String) -> int:
	return TIER_COST[POWERS[faction][key]["tier"] - 1]


static func can_unlock(faction: String, key: String, unlocked: Array, points: int) -> bool:
	"""Tier 1 is open; a higher tier needs one unlocked power of the tier below."""
	var p = POWERS.get(faction, {}).get(key, {})
	if p.is_empty() or key in unlocked or points < cost(faction, key):
		return false
	if p["tier"] == 1:
		return true
	for other in unlocked:
		if POWERS[faction].get(other, {}).get("tier", 0) == p["tier"] - 1:
			return true
	return false
