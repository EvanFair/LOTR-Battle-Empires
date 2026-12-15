class_name HeroKits
## v4 hero kits (plan Part D, leadership from C5). Data only: M6 turns these into Spell scripts.
## Numbers start from omoba-bevy (shared/assets/catalog/skills.json) and are scaled to our pools:
## damage x2.4, health x3, distances x0.6. "omb" names the OMB template each kit copies.
## Ability "kind" names the Spell behaviour M6 builds; "recasts", "charges", "toggle", "windup" and
## "channel" are the keys Spell.gd already reads.

const LEVELS = {"max": 13, "ranks": [1, 3, 5, 7, 9], "ultimate": [6, 11]}

# leadership auras: friendly hordes within radius get the mods (Stats keys); "classes" filters by
# troop class, "factions" by faction; "global" ignores the radius
const LEADERSHIP_RADIUS = 12.0

const KITS = {
	# --- Gondor --------------------------------------------------------------------------------
	"aragorn": {
		"omb": "edgeweaver", "role": "fighter",
		"passive": {"name": "Heir of Isildur", "kind": "new_side_hit", "window": 4.0,
			"true_damage": 30, "heal": 25,
			"desc": "Hitting a hero from a new side within 4s deals bonus true damage and heals."},
		"leadership": {"mods": {"damage_mult": 1.25}},
		"abilities": {
			"Q": {"name": "Andúril Strike", "kind": "lunge", "cooldown": 7.0, "mana": 40,
				"range": 3.0, "damage": 60, "hero_refund": 0.5,
				"desc": "Lunge; hitting a hero refunds half the cooldown."},
			"W": {"name": "Parry", "kind": "parry", "cooldown": 15.0, "mana": 45,
				"window": 0.75, "damage": 70, "stun_if_cc": 1.0,
				"desc": "Parry for 0.75s; parrying crowd control turns the counter into a stun."},
			"E": {"name": "Ranger's Dash", "kind": "double_strike", "cooldown": 11.0, "mana": 40,
				"damage": 48, "slow": 0.7, "slow_time": 1.5, "distance": 5.0,
				"desc": "Dash and strike twice; the first strike slows."},
			"R": {"name": "Army of the Dead", "kind": "summon", "cooldown": 90.0, "mana": 120,
				"horde": "army_of_the_dead", "count": 8, "duration": 15.0, "fear": 1.5,
				"self_haste": 1.3, "range": 8.0,
				"desc": "A ghost horde that fears the troops it hits; Aragorn is hasted while it lasts."},
		},
	},
	"boromir": {
		"omb": "frostguard", "role": "tank",
		"passive": {"name": "Shield of Gondor", "kind": "nth_hit_stun", "hits": 4, "stun": 1.25,
			"immune": 7.0, "block_every": 8.0,
			"desc": "Every 4th allied hit on a target stuns it; blocks the first hit every 8s."},
		"leadership": {"mods": {"armor_add": 0.25}, "classes": ["infantry"], "factions": ["gondor"]},
		"abilities": {
			"Q": {"name": "Shield Bash", "kind": "strike", "cooldown": 8.0, "mana": 40,
				"range": 2.2, "damage": 62, "stun": 1.0, "desc": "Bash one enemy, stunning it."},
			"W": {"name": "Horn of Gondor", "kind": "horn", "cooldown": 22.0, "mana": 60,
				"radius": 12.0, "troop_flee": 2.0, "ally_armor_add": 0.25, "duration": 6.0,
				"desc": "Enemy troops nearby flee; allied hordes gain 25% armour."},
			"E": {"name": "Shield Leap", "kind": "ally_leap", "cooldown": 12.0, "mana": 50,
				"range": 6.0, "shield": 90, "armor_add": 0.25, "duration": 3.0, "targets": ["hero", "squad"],
				"desc": "Leap to an allied hero or squad, shielding it."},
			"R": {"name": "Last Stand", "kind": "undying", "cooldown": 80.0, "mana": 100,
				"duration": 3.0, "unstoppable": true,
				"desc": "Unstoppable, and cannot die for 3s."},
		},
	},
	"faramir": {
		"omb": "wildspark", "role": "marksman",
		"passive": {"name": "Ranger's Eye", "kind": "takedown_rush", "duration": 6.0,
			"speed_mult": 1.4, "attack_speed_mult": 1.5, "true_sight": 6.0,
			"desc": "After a takedown, move 40% and attack 50% faster for 6s. Sees stealth within 6m."},
		"leadership": {"mods": {"range_mult": 1.1}, "classes": ["archer"]},
		"abilities": {
			"Q": {"name": "Bow / Sword", "kind": "weapon_toggle", "cooldown": 0.5, "mana": 0,
				"toggle": true, "bow_range": 8.5, "sword_armor_add": 0.15, "sword_cleave": 0.5,
				"desc": "Bow: long range. Sword: more armour and cleave."},
			"W": {"name": "Mark Target", "kind": "mark_shot", "cooldown": 9.0, "mana": 45,
				"range": 13.0, "width": 0.6, "damage": 72, "archer_bonus": 0.2,
				"slow": 0.7, "duration": 4.0, "reveal": true,
				"desc": "The marked enemy takes 20% more from archers, is slowed and revealed."},
			"E": {"name": "Ranger Snares", "kind": "trap_line", "cooldown": 14.0, "mana": 50,
				"range": 8.0, "count": 3, "spacing": 1.5, "damage": 48, "root": 1.5, "arm": 0.6,
				"desc": "Three traps that root heroes."},
			"R": {"name": "Rangers of Ithilien", "kind": "summon", "cooldown": 85.0, "mana": 120,
				"horde": "ithilien_rangers", "count": 5, "duration": 25.0, "stealth_still": true,
				"range": 8.0, "desc": "Summon a ranger horde, hidden while it stands still."},
		},
	},
	# --- Rohan ---------------------------------------------------------------------------------
	"theoden": {
		"omb": "orbitwright", "role": "support",
		"passive": {"name": "Lord of the Mark", "kind": "stacking_hits", "per_stack": 6, "max_stacks": 4,
			"reset": 3.0, "desc": "Consecutive basic attacks deal stacking bonus damage."},
		"leadership": {"mods": {"speed_mult": 1.2}, "classes": ["rider"]},
		"abilities": {
			"Q": {"name": "Herugrim", "kind": "cleave", "cooldown": 6.0, "mana": 35,
				"radius": 3.0, "arc": 120.0, "damage": 66, "damage_type": "magic",
				"desc": "A sweeping magic cleave."},
			"W": {"name": "Arise, Riders", "kind": "heal_zone", "cooldown": 14.0, "mana": 60,
				"range": 9.0, "radius": 4.0, "heal": 90, "shield": 60, "duration": 3.0,
				"desc": "Heal and shield allies in an area."},
			"E": {"name": "Glory", "kind": "field", "cooldown": 16.0, "mana": 60,
				"range": 9.0, "radius": 4.5, "duration": 4.0, "ally_haste": 1.3, "enemy_slow": 0.6,
				"desc": "A field where allies are hasted and enemies slowed by 40%."},
			"R": {"name": "Ride of the Rohirrim", "kind": "team_charge", "cooldown": 100.0, "mana": 130,
				"haste": 1.35, "duration": 6.0, "cleanse": true, "horde": "rohirrim_charge", "count": 10,
				"desc": "Team haste and cleanse, and a cavalry charge sweeps the field."},
		},
	},
	"eomer": {
		"omb": "stormfist", "role": "fighter",
		"passive": {"name": "Marshal", "kind": "spell_flow", "attacks": 2, "attack_speed_mult": 1.4,
			"cavalry_follow": true,
			"desc": "After any ability, the next 2 attacks are 40% faster. His cavalry follow his charges."},
		"leadership": {"mods": {"damage_mult": 1.15}, "classes": ["rider"]},
		"abilities": {
			"Q": {"name": "Spear Throw", "kind": "mark_dash", "cooldown": 9.0, "mana": 50,
				"range": 11.0, "width": 0.5, "damage": 66, "recasts": [{"mana": 25, "damage": 40,
					"missing_hp": 0.1}],
				"desc": "Throw and mark; recast to dash to the target for bonus damage."},
			"W": {"name": "Riders of the Mark", "kind": "summon", "cooldown": 60.0, "mana": 90,
				"horde": "riders_of_the_mark", "count": 6, "duration": 20.0, "range": 8.0,
				"desc": "Summon a horde of Riders."},
			"E": {"name": "Charge", "kind": "charge", "cooldown": 12.0, "mana": 50,
				"distance": 7.0, "damage": 60, "knockback": 2.0, "trail_damage": 20, "trail_time": 3.0,
				"desc": "Charge, knocking enemies back and leaving a trampled trail."},
			"R": {"name": "Death!", "kind": "chain_knockup", "cooldown": 45.0, "mana": 100,
				"range": 3.0, "damage": 144, "knockup": 1.0, "chain_radius": 4.0, "chain_max": 4,
				"desc": "A war cry that knocks up enemies in a chain."},
		},
	},
	"eowyn": {
		"omb": "veilstalker", "role": "assassin",
		"passive": {"name": "Dernhelm", "kind": "shroud", "delay": 4.0, "blocked_radius": 5.0,
			"behind_mult": 1.1,
			"desc": "Stealthed after 4s out of combat unless enemies are within 5m; attacks from behind deal 10% more."},
		"abilities": {
			"Q": {"name": "Shieldmaiden", "kind": "combo_strike", "cooldown": 8.0, "mana": 35,
				"range": 3.0, "damage": 40, "recasts": [{"damage": 45}, {"damage": 60, "slow": 0.6}],
				"mark_stacks": 3, "desc": "Three strikes; each adds a mark."},
			"W": {"name": "Shield Wall", "kind": "parry", "cooldown": 13.0, "mana": 40,
				"window": 1.0, "shield": 80, "desc": "Raise her shield, blocking the next hit."},
			"E": {"name": "Lunge", "kind": "lunge", "cooldown": 9.0, "mana": 40,
				"range": 5.0, "damage": 70, "stealth_mult": 1.5, "desc": "Lunge; 50% more from stealth."},
			"R": {"name": "I Am No Man", "kind": "execute", "cooldown": 60.0, "mana": 100,
				"range": 3.0, "damage": 156, "low_hp": 0.3, "low_hp_mult": 2.0,
				"vs": {"witch_king": {"mult": 3.0, "true_damage": true}}, "untargetable": 0.65,
				"desc": "Execute: double damage below 30% health, triple true damage to the Witch-king."},
		},
	},
	# --- Mordor --------------------------------------------------------------------------------
	"gothmog": {
		"omb": "chainkeeper", "role": "tank",
		"passive": {"name": "Lieutenant of Morgul", "kind": "souls", "radius": 15.0,
			"armor_per": 0.005, "damage_per": 0.2, "max_stacks": 60,
			"desc": "Gains a soul for every unit dying within 15m: +armour and +damage each."},
		"leadership": {"mods": {"damage_mult": 1.2}, "factions": ["mordor"], "classes": ["infantry", "archer"]},
		"abilities": {
			"Q": {"name": "Hook", "kind": "hook", "cooldown": 13.0, "mana": 50,
				"range": 11.0, "width": 0.5, "damage": 66, "pull": true, "recasts": [{"dash_to": true}],
				"desc": "Hook an enemy and pull it; recast to close the distance."},
			"W": {"name": "Warg Pack", "kind": "summon", "cooldown": 55.0, "mana": 80,
				"horde": "warg_pack", "count": 5, "duration": 20.0, "range": 8.0,
				"desc": "Summon a warg pack."},
			"E": {"name": "The Age of Men Is Over", "kind": "terror", "cooldown": 18.0, "mana": 60,
				"radius": 8.0, "troop_flee": 2.5, "hero_slow": 0.65, "duration": 2.5,
				"desc": "Troops nearby flee; heroes are slowed."},
			"R": {"name": "Siege Fury", "kind": "cage", "cooldown": 90.0, "mana": 120,
				"radius": 6.0, "duration": 5.0, "damage": 132, "troop_siege": 1.5,
				"desc": "A cage of iron; his troops inside gain siege damage."},
		},
	},
	"witch_king": {
		"omb": "dawnweaver", "role": "mage",
		"passive": {"name": "Morgul Wound", "kind": "mark_detonate", "damage": 40,
			"grievous": 0.5, "grievous_time": 3.0, "cheat_death_every": 90.0, "cheat_death_not": ["eowyn"],
			"desc": "Hits mark; the next hit detonates for magic damage and grievous wounds. Survives a lethal blow once per 90s, except against Éowyn."},
		"abilities": {
			"Q": {"name": "Morgul Blade", "kind": "skillshot", "cooldown": 8.0, "mana": 45,
				"range": 11.0, "width": 0.35, "speed": 13.0, "damage": 58, "max_hits": 2, "root": 1.25,
				"desc": "A skillshot that roots the first two it hits."},
			"W": {"name": "Black Breath", "kind": "cone", "cooldown": 12.0, "mana": 55,
				"range": 6.0, "arc": 60.0, "damage": 60, "weaken": 0.8, "duration": 3.0,
				"desc": "A cone that weakens the damage of those it hits."},
			"E": {"name": "Fell Beast", "kind": "leap_zone", "cooldown": 14.0, "mana": 60,
				"distance": 8.0, "radius": 3.0, "slow": 0.3, "duration": 3.0,
				"desc": "Leap, leaving a zone that slows by 70%."},
			"R": {"name": "Dread Shriek", "kind": "telegraph_nova", "cooldown": 70.0, "mana": 120,
				"windup": 0.8, "radius": 7.0, "damage": 192, "fear": 1.5, "detonates_marks": true,
				"desc": "After 0.8s: fear and damage around him, detonating every mark."},
		},
	},
	"shelob": {
		"omb": "veilstalker", "role": "assassin",
		"passive": {"name": "Venom", "kind": "poison", "dps": 8, "duration": 3.0, "stealth_regen": 0.02,
			"fears": ["phial_galadriel"],
			"desc": "Basic attacks poison; she regenerates while hidden. The Phial makes her flee."},
		"abilities": {
			"Q": {"name": "Sting", "kind": "spike_volley", "cooldown": 7.0, "mana": 40,
				"range": 8.0, "count": 3, "damage": 48, "spread": 20.0,
				"desc": "Three spikes."},
			"W": {"name": "Web", "kind": "curse", "cooldown": 13.0, "mana": 50,
				"range": 9.0, "radius": 1.0, "duration": 4.0, "early_slow": 0.6, "charm_after": 2.0,
				"charm_pull": 3.0, "desc": "A curse: if it lasts 2s it pulls; before that it slows."},
			"E": {"name": "Lurk", "kind": "stealth_dash", "cooldown": 12.0, "mana": 45,
				"distance": 6.0, "stealth": 2.0, "damage": 84,
				"desc": "Vanish and close the gap."},
			"R": {"name": "Feast", "kind": "execute_retreat", "cooldown": 60.0, "mana": 100,
				"range": 3.0, "damage": 156, "low_hp": 0.3, "retreat": 5.0, "kill_heal": 0.25,
				"desc": "Execute below 30% health, then retreat; heals on a kill."},
		},
	},
	# --- Isengard ------------------------------------------------------------------------------
	"ugluk": {
		"omb": "cinderforge", "role": "tank",
		"passive": {"name": "Fighting Uruk", "kind": "tempered", "armor_add": 0.2, "mr_add": 20,
			"low_hp": 0.5, "low_hp_attack_speed": 1.3,
			"desc": "+20 armour and magic resist; attacks faster below 50% health."},
		"leadership": {"mods": {"armor_add": 0.2}, "factions": ["isengard"]},
		"abilities": {
			"Q": {"name": "Cleave", "kind": "fault_line", "cooldown": 9.0, "mana": 45,
				"range": 9.0, "width": 1.0, "damage": 62, "slow": 0.7, "duration": 5.0, "pillar": true,
				"desc": "A fault line that slows, with a pillar at its end."},
			"W": {"name": "Bloodlust", "kind": "cone_brittle", "cooldown": 12.0, "mana": 55,
				"range": 4.0, "arc": 70.0, "damage": 91, "brittle": 1.15, "unstoppable": 2.0,
				"desc": "Unstoppable briefly; a cone that leaves targets brittle."},
			"E": {"name": "Charge", "kind": "collision_charge", "cooldown": 14.0, "mana": 55,
				"distance": 6.0, "damage": 77, "wall_stun": 1.25,
				"desc": "Charge; stuns if the target hits a wall or building."},
			"R": {"name": "Uruk Charge", "kind": "knockup_line", "cooldown": 60.0, "mana": 110,
				"distance": 10.0, "damage": 156, "knockup": 1.0, "recasts": [{"damage": 90}],
				"desc": "A charge that knocks up; can be recast once."},
		},
	},
	"saruman": {
		"omb": "riftshot", "role": "mage",
		"passive": {"name": "Voice of Saruman", "kind": "resonance", "attack_speed_per": 0.08,
			"max_stacks": 4, "cdr": 1.0,
			"desc": "Spell hits grant attack speed and cut his other cooldowns by 1s."},
		"leadership": {"mods": {"damage_mult": 1.1}, "factions": ["isengard"], "global": true},
		"abilities": {
			"Q": {"name": "Fireball", "kind": "arc_missile", "cooldown": 6.0, "mana": 45,
				"range": 11.0, "radius": 2.0, "damage": 67, "telegraph": 0.6,
				"desc": "An arcing fireball with a warning circle."},
			"W": {"name": "Lightning", "kind": "seal", "cooldown": 11.0, "mana": 50,
				"range": 12.0, "damage": 82, "duration": 4.0, "mana_refund": 25,
				"desc": "A seal only he can detonate; detonating refunds mana."},
			"E": {"name": "Staff Blast", "kind": "knockback_blast", "cooldown": 13.0, "mana": 55,
				"radius": 3.5, "damage": 67, "knockback": 3.0,
				"desc": "Blast enemies away."},
			"R": {"name": "Fire of Orthanc", "kind": "wave", "cooldown": 90.0, "mana": 140,
				"windup": 0.7, "channel": 1.5, "width": 2.4, "damage": 192, "non_hero_mult": 0.5,
				"range": 999.0, "desc": "A channelled wave across the map; half damage to non-heroes."},
		},
	},
	"lurtz": {
		"omb": "riftshot", "role": "marksman",
		"passive": {"name": "Hunter", "kind": "hunter", "vs_impaired": 1.15,
			"attack_speed_per": 0.06, "max_stacks": 5,
			"desc": "More damage against slowed or rooted targets; attack speed stacks."},
		"leadership": {"mods": {"attack_speed_mult": 1.15}, "classes": ["archer"]},
		"abilities": {
			"Q": {"name": "Heavy Arrow", "kind": "skillshot", "cooldown": 7.0, "mana": 40,
				"range": 13.0, "width": 0.4, "speed": 18.0, "damage": 67, "root": 1.0,
				"desc": "An arrow that roots on hit."},
			"W": {"name": "Volley", "kind": "ground_aoe", "cooldown": 10.0, "mana": 50,
				"range": 11.0, "radius": 3.0, "damage": 72, "desc": "Rain arrows on an area."},
			"E": {"name": "Hunter's Stride", "kind": "blink_shot", "cooldown": 15.0, "mana": 55,
				"distance": 4.0, "damage": 67, "desc": "Blink and loose a shot."},
			"R": {"name": "Uruk Ambush", "kind": "summon", "cooldown": 85.0, "mana": 120,
				"horde": "uruk_ambush", "count": 8, "duration": 25.0, "range": 8.0,
				"desc": "Summon an Uruk ambush."},
		},
	},
}

# summoned hordes (C5): real hordes that obey the selection panel
const SUMMONS = {
	"army_of_the_dead": {"name": "Army of the Dead", "class": "infantry", "hp_mult": 1.2, "fear_on_hit": 1.5},
	"ithilien_rangers": {"name": "Rangers of Ithilien", "class": "special", "stealth_still": true},
	"rohirrim_charge": {"name": "Ride of the Rohirrim", "class": "rider", "charge_only": true},
	"riders_of_the_mark": {"name": "Riders of the Mark", "class": "rider"},
	"warg_pack": {"name": "Warg Pack", "class": "rider", "speed_mult": 1.2},
	"uruk_ambush": {"name": "Uruk Ambush", "class": "infantry", "hp_mult": 1.1},
}

# combo hordes (C5, BFME ComboHorde): two allied hordes of these classes merge
const COMBOS = [
	{"faction": "gondor", "parts": ["infantry", "archer"], "name": "Tower Guard"},
	{"faction": "rohan", "parts": ["infantry", "archer"], "name": "Rohan Levy"},
	{"faction": "mordor", "parts": ["infantry", "archer"], "name": "Mordor Rabble"},
	{"faction": "isengard", "parts": ["infantry", "archer"], "name": "Uruk Phalanx"},
]
const COMBO_BONUS = {"hp_mult": 1.15, "damage_mult": 1.1}

# hordes near their dead hero fight worse ("army loses heart"); GameData.ARMY_LOST_HEART is the number


static func kit(hero_key: String) -> Dictionary:
	return KITS.get(hero_key, {})


static func leadership(hero_key: String) -> Dictionary:
	return KITS.get(hero_key, {}).get("leadership", {})


static func leads(hero_key: String, faction: String, troop_class: String) -> bool:
	"""Whether this hero's leadership aura applies to a horde of this faction and class."""
	var l = leadership(hero_key)
	if l.is_empty():
		return false
	if l.has("factions") and not faction in l["factions"]:
		return false
	if l.has("classes") and not troop_class in l["classes"]:
		return false
	return true


static func combo_for(faction: String, class_a: String, class_b: String) -> Dictionary:
	"""The combo horde two hordes of these classes make (C5), or {}."""
	for c in COMBOS:
		if c.faction == faction and ((c.parts[0] == class_a and c.parts[1] == class_b) or (c.parts[0] == class_b and c.parts[1] == class_a)):
			return c
	return {}
