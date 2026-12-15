class_name SummonTraits
## M6: the extras of summoned hordes (HeroKits.SUMMONS): sturdier or faster soldiers, the Army of
## the Dead fearing the troops it hits, the Rangers of Ithilien hidden while they stand still.


static func apply(unit, horde_key: String):
	var s = HeroKits.SUMMONS.get(horde_key, {})
	if s.is_empty() or unit == null or not is_instance_valid(unit):
		return
	var mods = StatModBuff.new("summon_" + horde_key, 0.0)
	mods.hidden = true
	if s.has("hp_mult"):
		mods.best_mult("max_hp", s.hp_mult)
	if s.has("speed_mult"):
		mods.best_mult("move_speed", s.speed_mult)
	unit.bm.add(mods, unit)
	if s.has("fear_on_hit"):
		unit.bm.add(FearOnHit.new(s.fear_on_hit), unit)
	if s.get("stealth_still", false):
		unit.bm.add(StillStealth.new(), unit)
	unit.rebuild_stats()
	unit.hp = unit.hp_max


class FearOnHit extends Buff:
	const EVERY = 3.0  # a troop is feared at most once per this many seconds
	var _feared = {}

	func _init(seconds = 1.5):
		key = "fear_on_hit"
		duration = 0.0
		value = seconds
		title = "Dread"
		tooltip = "Troops it hits flee."
		_apply_info()

	func on_hit(ctx):
		var t = ctx.target
		if t == null or not is_instance_valid(t) or not t.is_alive() or t.unit_kind != "troop":
			return
		var id = t.get_instance_id()
		if GameData.now() < _feared.get(id, 0.0):
			return
		_feared[id] = GameData.now() + EVERY
		t.bm.add(FearBuff.new(value), host)


class StillStealth extends Buff:
	const STILL_TIME = 1.0
	var _last = Vector3.ZERO
	var _still_since = 0.0
	var hiding = false

	func _init():
		key = "hidden_still"
		duration = 0.0
		tick_rate = 0.25
		title = "Hidden"
		tooltip = "Hidden while standing still."
		_apply_info()

	func on_activate():
		_last = host.global_position
		_still_since = GameData.now()

	func on_tick(_dt):
		var p = host.global_position
		if p.distance_to(_last) > 0.15:
			_still_since = GameData.now()
		_last = p
		_set_hiding(GameData.now() - _still_since >= STILL_TIME)

	func on_damage_dealt(_ctx):
		_still_since = GameData.now()
		_set_hiding(false)

	func _set_hiding(on: bool):
		if on != hiding:
			hiding = on
			host.bm.rebuild_status()

	func on_update_status(status):
		if hiding:
			status.stealthed = true
