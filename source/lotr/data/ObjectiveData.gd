class_name ObjectiveData
## v4 objectives and match-flow numbers (plan E2, E3). Data only: M8 wires them into LotrMatch.
## Structure from omoba-bevy's jungle and bosses; buff numbers from its fire / ice / Wendigo buffs.

# --- lairs (E2) ----------------------------------------------------------------------------
const LAIR_AGGRO = 7.5
const LAIR_LEASH = 13.0
const LAIR_KILLER_HEAL = 0.2  # of max health, to the hero who lands the last hit

const LAIRS = {
	"spiders": {"name": "Spider nest", "creatures": ["spider", "spider", "spider"], "respawn": 90.0,
		"buff": {"name": "Venom", "duration": 45.0, "on_hit": {"damage": 4}}},
	"wargs": {"name": "Warg den", "creatures": ["warg", "warg"], "respawn": 90.0,
		"buff": {"name": "Frost", "duration": 45.0, "on_hit": {"damage": 2, "slow": 0.9, "slow_time": 1.0}}},
	"troll": {"name": "Troll pit", "creatures": ["cave_troll"], "first_spawn": 60.0, "respawn": 180.0,
		"hp": 900, "team_buff": {"name": "Troll-slayer", "duration": 90.0, "mods": {"damage_mult": 1.15}}},
}

# --- the boss chain, the dragon equivalent (E2): one at a time from minute 4 -------------------
const BOSS_START = 240.0
const BOSS_RESPAWN = 75.0
const BOSS_CHAIN = [
	{"key": "fell_beast", "name": "Fell Beast", "hp": 1100,
		"team_buff": {"name": "Wings of Shadow", "mods": {"speed_mult": 1.08}}},
	{"key": "mumak", "name": "Mûmak", "hp": 1300,
		"team_buff": {"name": "Mûmak's Hide", "mods": {"armor_add": 0.2}}},
	{"key": "balrog", "name": "Balrog of Moria", "hp": 1500,
		"team_buff": {"name": "Flame of Udûn", "mods": {"damage_mult": 1.12}}, "siege_horde": true},
]

# --- forgotten towers (E2): fall in order along each road -------------------------------------
const TOWER_ORDER = ["outer", "inner", "gate"]
const TOWER_SUPPLIES = 3  # per claimed tower, every 2 s (GameData.TOWER_SUPPLIES today)
const TOWER_OUTPOST = ["forward_barracks", "well", "supply_camp"]

# --- match flow (E3) ------------------------------------------------------------------------
const RESPAWN_BASE = 5.0
const RESPAWN_FROM_MINUTE = 2.0
const RESPAWN_PER_MINUTE = 1.5
const RESPAWN_CAP = 35.0
const RECALL_TIME = 7.0
const HERO_KILL_GOLD = 300
const HERO_KILL_PER_DEATH_STREAK = 60
const HERO_KILL_MIN = 150
const ASSIST_POOL = 100  # split among the assisters
const SHUTDOWN_BONUS = 150  # for ending a streak of 3 or more (Score.SHUTDOWN_STREAK)
const PASSIVE_INCOME = 2.0  # Supplies per second per team


static func respawn_time(minutes: float) -> float:
	"""Hero respawn: 5s, then +1.5s per minute after minute 2, capped at 35s."""
	var extra = max(0.0, minutes - RESPAWN_FROM_MINUTE) * RESPAWN_PER_MINUTE
	return min(RESPAWN_CAP, RESPAWN_BASE + extra)


static func kill_gold(victim_death_streak: int) -> int:
	"""Gold for a hero kill: 300 minus 60 per death in the victim's streak, at least 150."""
	return max(HERO_KILL_MIN, HERO_KILL_GOLD - HERO_KILL_PER_DEATH_STREAK * victim_death_streak)


static func assist_share(assisters: int) -> int:
	return 0 if assisters <= 0 else int(ASSIST_POOL / assisters)


static func boss_at(index: int) -> Dictionary:
	"""The chain repeats its last boss once all three have fallen."""
	return BOSS_CHAIN[min(index, BOSS_CHAIN.size() - 1)]
