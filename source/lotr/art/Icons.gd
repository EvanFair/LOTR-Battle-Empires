class_name Icons
## Ability and item icons. Skill art: Open Moba contributors (CC-BY-4.0); item art:
## game-icons.net (CC BY 3.0) via Open MOBA. See README Credits.

const ATLAS = {
	"skills": "res://assets/omoba/skills/skills-atlas.png",
	"roster": "res://assets/omoba/skills/roster-skills.png",
}
const CELL = 256

# [atlas, row, column] by ability kind; abilities may override with an "icon" entry
const BY_KIND = {
	"execute_strike": ["skills", 0, 2], "strike": ["skills", 0, 0], "pin_shot": ["skills", 2, 2],
	"nova": ["skills", 0, 3], "ground_aoe": ["skills", 2, 0], "skillshot": ["skills", 2, 2],
	"dash": ["roster", 2, 3], "leap": ["roster", 2, 1], "buff_self": ["skills", 0, 1],
	"rally_aura": ["skills", 3, 0], "heal_allies": ["skills", 3, 1], "team_haste": ["skills", 3, 3],
	"summon": ["skills", 4, 3],
}
const BY_ABILITY = {
	"Army of the Dead": ["roster", 7, 1], "Fell Beast": ["roster", 3, 2], "Web": ["skills", 4, 1],
	"Black Breath": ["roster", 3, 0], "Dread Shriek": ["roster", 5, 3], "Fireball": ["skills", 1, 3],
	"Fire of Orthanc": ["roster", 0, 3], "Voice of Saruman": ["skills", 1, 0],
	"Staff Blast": ["skills", 1, 2], "Morgul Blade": ["roster", 1, 0], "Sting": ["skills", 4, 2],
	"Lurk": ["roster", 3, 3], "Feast": ["skills", 4, 0], "Warg Pack": ["skills", 4, 0],
	"Bloodlust": ["skills", 0, 1], "Last Stand": ["skills", 3, 2], "Shield Wall": ["skills", 0, 0],
	"Ithilien Stealth": ["roster", 6, 2], "Rangers of Ithilien": ["skills", 2, 3],
	"Riders of the Mark": ["roster", 2, 3], "Uruk Ambush": ["skills", 0, 3],
}
# M7 items: painted art first (assets/art/items, named after the v3 items), then OMB icons
const ITEM_ART = {
	"rohan_boots": "horse_rohan", "windrunner_boots": "horse_rohan",
	"dunedain_edge": "westernesse", "anduril_shards": "westernesse",
	"guardian_crest": "dwarf_mail", "dwarven_bulwark": "dwarf_mail", "mithril_coat": "mithril",
	"phial_galadriel": "phial", "istari_focus": "phial",
}
const ITEMS = {
	"lembas": "vitality-gem", "athelas": "vitality-gem", "rohan_boots": "trail-boots",
	"windrunner_boots": "trail-boots", "elven_blade": "ember-blade", "dunedain_edge": "ember-blade",
	"anduril_shards": "ember-blade", "morgul_fang": "ember-blade", "swift_grip": "swift-grip",
	"crit_shard": "swift-grip", "siphon_stone": "vitality-gem", "vitality_gem": "vitality-gem",
	"focus_charm": "focus-charm", "istari_focus": "focus-charm", "palantir_shard": "focus-charm",
	"guardian_crest": "guardian-crest", "dwarven_bulwark": "guardian-crest",
	"mithril_coat": "guardian-crest", "ring_barahir": "focus-charm", "phial_galadriel": "focus-charm",
}

static var _cache = {}


const ART = "res://assets/art/%s/%s.png"
static var _ability_art = {}


static func art(group: String, key: String) -> Texture2D:
	"""Nano Banana art from assets/art (tools/art/import_media.py), or null."""
	var path = ART % [group, key]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


static func ability(a: Dictionary) -> Texture2D:
	if _ability_art.is_empty():
		for hero_key in GameData.HEROES:
			for ab in GameData.HEROES[hero_key].abilities:
				_ability_art[ab.name] = "%s_%s" % [hero_key, ab.key]
		for hero_key in HeroKits.KITS:  # M6 kit names share the slot's art
			for k in HeroKits.KITS[hero_key].abilities:
				var kit_name = HeroKits.KITS[hero_key].abilities[k].name
				if not _ability_art.has(kit_name):
					_ability_art[kit_name] = "%s_%s" % [hero_key, k]
	if _ability_art.has(a.name):
		var tex = art("abilities", _ability_art[a.name])
		if tex != null:
			return tex
	var spec = BY_ABILITY.get(a.name, BY_KIND.get(a.kind, ["skills", 0, 2]))
	var key = "%s/%d/%d" % spec
	if not _cache.has(key):
		var atlas = AtlasTexture.new()
		atlas.atlas = load(ATLAS[spec[0]])
		atlas.region = Rect2(spec[2] * CELL, spec[1] * CELL, CELL, CELL)
		_cache[key] = atlas
	return _cache[key]


static func item(key: String) -> Texture2D:
	var tex = art("items", ITEM_ART.get(key, key))
	if tex != null:
		return tex
	var path = "res://assets/omoba/icons/item/%s-32@2x.png" % ITEMS.get(key, "vitality-gem")
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]
