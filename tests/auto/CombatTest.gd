extends Node
## Combat foundations test (v4 plan A1-A5): stats layers, mitigation, buff add types, hooks, crowd-control
## rules, shields, lifesteal, assists. Runs inside a loaded 3v3 match (bots paused) so real units are used;
## everything is synchronous and game time is advanced by hand.
## Run: godot --headless --fixed-fps 60 --path . res://tests/auto/CombatTest.tscn

const LoaderScript = preload("res://source/lotr/menu/MatchLoader.gd")

var _match = null
var _me = null
var _results = []
var _done = false
var _spawned = []


# --- test buffs ---------------------------------------------------------------------------------
class CountBuff:
	extends Buff
	static var activated = 0
	static var deactivated = 0
	static var expired_flags = []

	func _init(k = "t", seconds = 5.0, kind = Buff.AddType.REPLACE_EXISTING, stack_limit = 1):
		key = k
		duration = seconds
		add_type = kind
		max_stack = stack_limit
		negative = false

	static func reset():
		activated = 0
		deactivated = 0
		expired_flags = []

	func on_activate():
		activated += 1

	func on_deactivate(was_expired):
		deactivated += 1
		expired_flags.append(was_expired)


class HookBuff:
	extends Buff
	var dealt_add = 0.0
	var taken_add = 0.0
	var log = []

	func _init(seconds = 30.0):
		key = "hook"
		duration = seconds
		tick_rate = 1.0

	func on_damage_dealt(ctx):
		ctx.amount += dealt_add
		log.append("dealt")

	func on_before_damage_taken(ctx):
		ctx.amount += taken_add
		log.append("taken")

	func on_hit(_ctx):
		log.append("hit")

	func on_kill(_victim, _ctx):
		log.append("kill")

	func on_death(_ctx):
		log.append("death")

	func on_cast(k):
		log.append("cast_" + k)

	func on_tick(_dt):
		log.append("tick")


func _ready():
	Network.leave()
	Network.reset_slots()
	for i in range(1, Network.SLOT_COUNT):
		Network.slots[i].kind = "bot"
	var loader = LoaderScript.new()
	loader.settings = {"slots": Network.slots.duplicate(true), "seed": 4242}
	get_tree().root.add_child.call_deferred(loader)


var _passives_at_start = true
var _missing_passives = []


func check(name, condition, detail = ""):
	_results.append([name, condition])
	print("%s  %s %s" % ["PASS" if condition else "FAIL", name, detail])


func near(a, b, eps = 0.05) -> bool:
	return absf(a - b) <= eps


func _physics_process(_delta):
	if _done:
		return
	if _match == null:
		_match = get_tree().get_first_node_in_group("lotr_match")
		return
	if not _match.started:
		return
	_done = true
	_me = _match.local_player
	for p in _match.players_by_slot.values():
		var bot = _match.get_node_or_null("Bot%d" % p.slot_index)
		if bot != null:
			bot.set_physics_process(false)
	_run()
	var failed = _results.filter(func(r): return not r[1])
	print("COMBAT RESULT: %s (%d/%d passed)" % ["PASS" if failed.is_empty() else "FAIL", _results.size() - failed.size(), _results.size()])
	get_tree().quit(0 if failed.is_empty() else 1)


# --- helpers ------------------------------------------------------------------------------------
func hero():
	return _me.hero


func enemy_hero():
	for h in get_tree().get_nodes_in_group("heroes"):
		if Teams.is_enemy(h.player, _me) and h.is_alive():
			return h
	return null


func ally_heroes():
	return get_tree().get_nodes_in_group("heroes").filter(func(h): return Teams.is_ally(h.player, _me) and h != hero())


func dummy_troop(enemy = true, offset = 0.0):
	var owner_player = enemy_hero().player if enemy else _me
	var u = _match.spawn_unit({"kind": "troop", "faction": owner_player.faction, "class": "infantry"}, hero().global_position + Vector3(3.0 + offset, 0, 0), owner_player)
	u.auto_acquire = false
	big(u)
	_spawned.append(u)
	return u


func big(u):
	u.stats.set_base("max_hp", 1000000.0)
	u.rebuild_stats()


func advance(seconds, units = []):
	GameData._game_time += seconds
	for u in units:
		if is_instance_valid(u):
			u.bm.process(seconds)


func fresh(u):
	u.bm.clear_all(true)
	return u


func hp_lost(u, fn) -> int:
	var before = u.hp
	fn.call()
	return before - u.hp


func spell(attacker, target, amount, type = Combat.TRUE, tags = ["no_counter"]):
	return Combat.deal_damage(attacker, target, amount, type, Combat.SPELL, tags)


# --- the test -----------------------------------------------------------------------------------
func _run():
	for ph in get_tree().get_nodes_in_group("heroes"):
		if not ph.puppet and not ph.bm.has_key(Passives.KEY):
			_passives_at_start = false
			_missing_passives.append(ph.hero_key)
	_test_stats()
	_test_mitigation()
	_test_add_types()
	_test_hooks()
	_test_cc()
	_test_diminishing_returns()
	_test_shields()
	_test_lifesteal_and_credit()
	_test_units_and_shims()
	_test_migration_and_replication()
	_test_missiles()
	_test_spells()
	_test_data_tables()
	_test_leadership()
	_test_passives()
	_test_kits()
	_test_summons_and_combos()
	_test_items()
	_test_objectives()
	_test_score()


func _test_stats():
	var s = Stats.new()
	s.set_base("max_hp", 100.0, 10.0)
	s.set_flat("max_hp", 20.0)
	s.set_percent("max_hp", 0.5)
	s.level = 3
	s.begin()
	s.finish()
	check("stats: (base + per_level*(lvl-1) + flat) * (1 + percent)", near(s.max_hp, (100 + 20 + 20) * 1.5), "(%.1f)" % s.max_hp)
	s.begin()
	s.add_flat(Stats.S.MAX_HP, 10.0)
	s.add_percent(Stats.S.MAX_HP, 0.5)
	s.add_mult(Stats.S.MAX_HP, 1.1)
	s.finish()
	check("stats: temp flat, temp percent and multiplicative layers", near(s.max_hp, 150.0 * 2.0 * 1.1), "(%.1f)" % s.max_hp)
	s.begin()
	s.finish()
	check("stats: begin() clears the temp layer", near(s.max_hp, 210.0))
	s.set_base("move_speed", 10.0)
	s.begin()
	s.add_slow(0.95)
	s.finish()
	check("stats: slow never goes below 30% of base speed", near(s.move_speed, 3.0), "(%.2f)" % s.move_speed)
	s.begin()
	s.add_best_mult(Stats.S.MOVE_SPEED, 1.2)
	s.add_best_mult(Stats.S.MOVE_SPEED, 1.5)
	s.add_best_mult(Stats.S.MOVE_SPEED, 0.8)
	s.add_best_mult(Stats.S.MOVE_SPEED, 0.6)
	s.finish()
	check("stats: only the strongest buff and strongest debuff of a stat apply", near(s.move_speed, 10.0 * 1.5 * 0.6), "(%.2f)" % s.move_speed)
	var h = hero()
	var data = GameData.hero_stats_at_level(h.hero_key, 1)
	check("hero stats seeded from GameData (hp, damage at level 1)", h.hp_max == data.hp and near(h.stats.attack_damage, data.damage, 0.5), "(%d vs %d)" % [h.hp_max, data.hp])
	var before_items = h.stats.armour
	var mr_before = h.stats.magic_resist
	var hp_before = h.stats.max_hp
	h.items.append({"key": "mithril_coat", "ready_at": 0.0})
	h.recompute_stats()
	var expect = Stats.points_from_fraction(0.2)
	check("items feed the temp layer: Mithril Coat adds armour and health", near(h.stats.armour - before_items, expect, 0.1) and near(h.stats.max_hp - hp_before, 400.0) and near(h.stats.magic_resist, mr_before), "(+%.1f armour, +%.0f hp)" % [h.stats.armour - before_items, h.stats.max_hp - hp_before])
	check("armour fraction matches armour points", near(h.stats.armour_fraction(), Stats.fraction_from_points(h.stats.armour), 0.001))
	h.items.clear()
	h.level = 4
	h.recompute_stats()
	var d4 = GameData.hero_stats_at_level(h.hero_key, 4)
	check("level growth: hero max hp at level 4", h.hp_max == d4.hp, "(%d vs %d)" % [h.hp_max, d4.hp])
	h.level = 1
	h.recompute_stats()


func _test_mitigation():
	check("mitigation: 100 armour halves damage", near(Stats.mitigation(100.0), 0.5))
	check("mitigation: 0 armour changes nothing", near(Stats.mitigation(0.0), 1.0))
	check("mitigation: negative armour amplifies, 2 - 100/(100-a)", near(Stats.mitigation(-100.0), 1.5) and near(Stats.mitigation(-50.0), 2.0 - 100.0 / 150.0))
	var h = hero()
	var t = dummy_troop()
	t.stats.set_base("armour", 100.0)
	t.stats.set_base("magic_resist", 0.0)
	t.rebuild_stats()
	var phys = hp_lost(t, func(): spell(h, t, 100.0, Combat.PHYSICAL))
	var magic = hp_lost(t, func(): spell(h, t, 100.0, Combat.MAGIC))
	var true_dmg = hp_lost(t, func(): spell(h, t, 100.0, Combat.TRUE))
	check("physical damage uses armour, magic uses magic resist, true ignores both", phys == 50 and magic == 100 and true_dmg == 100, "(%d / %d / %d)" % [phys, magic, true_dmg])
	t.stats.set_base("armour", -100.0)
	t.stats.set_base("magic_resist", 100.0)
	t.rebuild_stats()
	phys = hp_lost(t, func(): spell(h, t, 100.0, Combat.PHYSICAL))
	magic = hp_lost(t, func(): spell(h, t, 100.0, Combat.MAGIC))
	check("-100 armour deals +50%, 100 magic resist halves magic", phys == 150 and magic == 50, "(%d / %d)" % [phys, magic])
	# penetration
	h.stats.set_flat("armour_pen_flat", 40.0)
	h.rebuild_stats()
	t.stats.set_base("armour", 100.0)
	t.rebuild_stats()
	phys = hp_lost(t, func(): spell(h, t, 100.0, Combat.PHYSICAL))
	h.stats.set_flat("armour_pen_flat", 0.0)
	h.rebuild_stats()
	check("flat armour penetration lowers the armour used", phys == int(round(100.0 * 100.0 / 160.0)), "(%d)" % phys)
	# counters only for basic attacks
	var troop_counter = GameData.counter(h.unit_class, t.target_kind)
	t.stats.set_base("armour", 0.0)
	t.rebuild_stats()
	var basic = hp_lost(t, func(): Combat.deal_damage(h, t, 100.0, Combat.PHYSICAL, Combat.BASIC))
	check("basic attacks use the counter table", basic == int(round(100.0 * troop_counter)), "(%d, x%.2f)" % [basic, troop_counter])


func _test_add_types():
	var t = dummy_troop()
	var a = dummy_troop(true, 1.0)
	var b = dummy_troop(true, 2.0)
	var us = [t]
	# REPLACE_EXISTING
	CountBuff.reset()
	t.bm.add(CountBuff.new("rep", 10.0), a)
	advance(1.0, us)
	t.bm.add(CountBuff.new("rep", 5.0), a)
	check("REPLACE_EXISTING: one stack, new timer, old one deactivated", t.bm.count("rep") == 1 and near(t.bm.remaining("rep"), 5.0) and CountBuff.activated == 2 and CountBuff.deactivated == 1)
	advance(5.1, us)
	check("buff expires and on_deactivate(true) fires", t.bm.count("rep") == 0 and CountBuff.expired_flags.back() == true)
	# RENEW_EXISTING
	fresh(t)
	CountBuff.reset()
	t.bm.add(CountBuff.new("ren", 2.0, Buff.AddType.RENEW_EXISTING), a)
	advance(1.5, us)
	t.bm.add(CountBuff.new("ren", 2.0, Buff.AddType.RENEW_EXISTING), a)
	check("RENEW_EXISTING: same buff kept, timer restarted, no second activation", t.bm.count("ren") == 1 and near(t.bm.remaining("ren"), 2.0) and CountBuff.activated == 1 and CountBuff.deactivated == 0)
	# STACKS_AND_RENEWS
	fresh(t)
	t.bm.add(CountBuff.new("sr", 4.0, Buff.AddType.STACKS_AND_RENEWS, 3), a)
	advance(2.0, us)
	t.bm.add(CountBuff.new("sr", 4.0, Buff.AddType.STACKS_AND_RENEWS, 3), a)
	var first_renewed = near(t.bm.remaining("sr"), 4.0)
	advance(1.0, us)
	t.bm.add(CountBuff.new("sr", 4.0, Buff.AddType.STACKS_AND_RENEWS, 3), a)
	t.bm.add(CountBuff.new("sr", 4.0, Buff.AddType.STACKS_AND_RENEWS, 3), a)
	check("STACKS_AND_RENEWS: stacks up to max_stack and every add renews them all", t.bm.count("sr") == 3 and first_renewed and near(t.bm.remaining("sr"), 4.0), "(%d stacks)" % t.bm.count("sr"))
	advance(3.9, us)
	check("STACKS_AND_RENEWS: all stacks end together", t.bm.count("sr") == 3)
	advance(0.3, us)
	check("STACKS_AND_RENEWS: ...and expire together", t.bm.count("sr") == 0)
	# STACKS_AND_OVERLAPS
	fresh(t)
	t.bm.add(CountBuff.new("ov", 3.0, Buff.AddType.STACKS_AND_OVERLAPS, 5), a)
	advance(2.0, us)
	t.bm.add(CountBuff.new("ov", 3.0, Buff.AddType.STACKS_AND_OVERLAPS, 5), a)
	check("STACKS_AND_OVERLAPS: independent copies", t.bm.count("ov") == 2)
	advance(1.2, us)
	check("STACKS_AND_OVERLAPS: the older copy expires first, the newer keeps going", t.bm.count("ov") == 1 and near(t.bm.remaining("ov"), 1.8, 0.1), "(%.2f)" % t.bm.remaining("ov"))
	# STACKS_AND_CONTINUE
	fresh(t)
	CountBuff.reset()
	t.bm.add(CountBuff.new("co", 2.0, Buff.AddType.STACKS_AND_CONTINUE, 3), a)
	t.bm.add(CountBuff.new("co", 2.0, Buff.AddType.STACKS_AND_CONTINUE, 3), a)
	check("STACKS_AND_CONTINUE: the second stack is queued, not active", t.bm.count("co") == 2 and CountBuff.activated == 1)
	advance(1.0, us)
	check("STACKS_AND_CONTINUE: still queued after 1 s", CountBuff.activated == 1)
	advance(1.5, us)
	check("STACKS_AND_CONTINUE: the queued stack starts when the first ends", CountBuff.activated == 2 and t.bm.count("co") == 1 and near(t.bm.remaining("co"), 1.5, 0.1), "(%.2f)" % t.bm.remaining("co"))
	# stacks_exclusive: per source
	fresh(t)
	t.bm.add(CountBuff.new("ex", 5.0), a)
	t.bm.add(CountBuff.new("ex", 5.0), b)
	check("stacks_exclusive: each source keeps its own entry", t.bm.count("ex") == 2 and t.bm.count("ex", a) == 1 and t.bm.count("ex", b) == 1)
	fresh(t)
	var shared1 = CountBuff.new("ex2", 5.0)
	shared1.stacks_exclusive = false
	var shared2 = CountBuff.new("ex2", 5.0)
	shared2.stacks_exclusive = false
	t.bm.add(shared1, a)
	t.bm.add(shared2, b)
	check("stacks_exclusive = false: sources share one slot", t.bm.count("ex2") == 1)
	# cleanse by type
	fresh(t)
	t.bm.add(StunBuff.new(5.0), a)
	t.bm.add(SlowBuff.new(0.3, 5.0), a)
	t.bm.add(HasteBuff.new(0.3, 5.0), a)
	var n = t.bm.cleanse(Buff.SLOW)
	check("cleanse(SLOW) removes only the slow", n == 1 and not t.bm.has_key("slow") and t.bm.has_key("stun") and t.bm.has_key("haste"))
	t.bm.cleanse()
	check("cleanse() removes every debuff but keeps buffs", not t.bm.has_key("stun") and t.bm.has_key("haste") and not t.status.stunned)
	var stubborn = SlowBuff.new(0.3, 5.0)
	stubborn.non_dispellable = true
	t.bm.add(stubborn, a)
	t.bm.cleanse()
	check("non-dispellable debuffs survive a cleanse", t.bm.has_key("slow"))
	t.bm.remove_by_type(Buff.HASTE)
	check("remove_by_type dispels buffs too", not t.bm.has_key("haste"))
	fresh(t)


func _test_hooks():
	var h = hero()
	var t = dummy_troop()
	t.stats.set_base("armour", 100.0)
	t.rebuild_stats()
	var attacker_buff = HookBuff.new()
	attacker_buff.dealt_add = 100.0
	var victim_buff = HookBuff.new()
	victim_buff.taken_add = -10.0
	h.bm.add(attacker_buff, h)
	t.bm.add(victim_buff, h)
	var lost = hp_lost(t, func(): Combat.deal_damage(h, t, 100.0, Combat.PHYSICAL, Combat.BASIC, ["no_counter"]))
	# (100 + 100 dealt hook) * 0.5 armour = 100, then -10 from the taken hook
	check("pipeline order: dealt hooks, mitigation, taken hooks", lost == 90, "(%d, expected 90)" % lost)
	check("on_hit fires for a basic attack and not for a spell", attacker_buff.log.has("hit"))
	attacker_buff.log.clear()
	spell(h, t, 10.0, Combat.TRUE)
	check("...a spell fires on_damage_dealt but not on_hit", attacker_buff.log.has("dealt") and not attacker_buff.log.has("hit"))
	h.bm.fire_cast("Q")
	check("on_cast hook", attacker_buff.log.has("cast_Q"))
	advance(2.1, [h])
	check("on_tick fires every tick_rate", attacker_buff.log.count("tick") == 2, "(%d)" % attacker_buff.log.count("tick"))
	# kill and death hooks
	var weak = dummy_troop()
	weak.stats.set_base("max_hp", 50.0)
	weak.rebuild_stats()
	weak.hp = 50
	var death_buff = HookBuff.new()
	weak.bm.add(death_buff, h)
	spell(h, weak, 500.0, Combat.TRUE)
	check("on_kill fires on the killer and on_death on the victim", attacker_buff.log.has("kill") and death_buff.log.has("death"))
	h.bm.remove_buff(attacker_buff)
	# on_before_damage_taken can cancel
	var t2 = dummy_troop()
	var shield_all = HookBuff.new()
	shield_all.taken_add = -1000000.0
	t2.bm.add(shield_all, h)
	check("a taken hook can cancel a hit", hp_lost(t2, func(): spell(h, t2, 100.0)) == 0)


func _test_cc():
	var h = hero()
	var t = dummy_troop()
	var us = [t]
	t.bm.add(StunBuff.new(2.0), h)
	check("stun sets status flags (can't move, attack or cast)", t.status.stunned and not t.status.can_move and not t.status.can_attack and not t.status.can_cast and t.status.stunned)
	advance(2.1, us)
	check("stun expires and clears the flags", not t.status.stunned and t.status.can_attack and not t.status.stunned)
	# hard CC overwrites
	t.bm.add(StunBuff.new(5.0), h)
	t.bm.add(KnockupBuff.new(1.0), h)
	check("a new hard CC overwrites the old one (even a longer stun)", not t.bm.has_key("stun") and t.bm.has_key("knockup") and t.status.airborne)
	fresh(t)
	# roots take the longer duration
	t.bm.add(RootBuff.new(3.0), h)
	t.bm.add(RootBuff.new(1.0), h)
	check("a shorter root does not shorten the active one", near(t.bm.remaining("root"), 3.0))
	fresh(t)
	t.bm.add(RootBuff.new(1.0), h)
	t.bm.add(RootBuff.new(3.0), h)
	check("a longer root replaces the shorter one", near(t.bm.remaining("root"), 3.0) and t.bm.count("root") == 1)
	check("rooted units can still attack and cast", t.status.rooted and t.status.can_attack and t.status.can_cast and not t.status.can_move)
	fresh(t)
	# slows
	var base = t.stats.base_move_speed
	var other = dummy_troop(false)
	t.bm.add(SlowBuff.new(0.3, 5.0), h)
	t.bm.add(SlowBuff.new(0.5, 5.0), other)
	check("slows: the strongest of several sources applies", near(t.stats.move_speed, base * 0.5, 0.01), "(%.2f of %.2f)" % [t.stats.move_speed, base])
	t.bm.add(SlowBuff.new(0.2, 5.0), other)
	check("slows: one entry per source (a new one replaces the old)", t.bm.count("slow", other) == 1 and near(t.stats.move_speed, base * 0.7, 0.01), "(%.2f)" % t.stats.move_speed)
	t.bm.add(SlowBuff.new(0.95, 5.0), h)
	check("slows: floor of 30% of base speed", near(t.stats.move_speed, base * 0.3, 0.01), "(%.2f)" % t.stats.move_speed)
	fresh(t)
	check("slow ends: speed back to normal", near(t.stats.move_speed, base, 0.01))
	# tenacity
	t.bm.add(StatModBuff.new("test_tenacity", 60.0).flat("tenacity", 0.5), t)
	t.bm.add(StunBuff.new(2.0), h)
	var stun_left = t.bm.remaining("stun")
	t.bm.cleanse()
	t.bm.add(KnockupBuff.new(2.0), h)
	var knock_left = t.bm.remaining("knockup")
	t.bm.cleanse()
	t.bm.add(RootBuff.new(2.0), h)
	var root_left = t.bm.remaining("root")
	t.bm.cleanse()
	t.bm.add(SlowBuff.new(0.4, 2.0), h)
	var slow_left = t.bm.remaining("slow")
	check("tenacity 50% halves stun, root and slow but not knock-ups", near(stun_left, 1.0) and near(root_left, 1.0) and near(slow_left, 1.0) and near(knock_left, 2.0), "(%.1f %.1f %.1f / knockup %.1f)" % [stun_left, root_left, slow_left, knock_left])
	fresh(t)
	# unstoppable
	t.bm.add(StunBuff.new(3.0), h)
	t.bm.add(UnstoppableBuff.new(5.0), t)
	check("unstoppable cleanses existing crowd control", not t.status.stunned and t.status.unstoppable)
	var blocked_stun = t.bm.add(StunBuff.new(2.0), h)
	var blocked_slow = t.bm.add(SlowBuff.new(0.5, 2.0), h)
	check("unstoppable blocks stuns and slows", blocked_stun == null and blocked_slow == null and not t.status.stunned)
	var lost = hp_lost(t, func(): spell(h, t, 100.0))
	check("unstoppable still takes damage", lost == 100)
	fresh(t)
	# disarm / silence flags
	t.bm.add(DisarmBuff.new(2.0), h)
	t.bm.add(SilenceBuff.new(2.0), h)
	check("disarm stops basic attacks, silence stops casts", not t.status.can_attack and not t.status.can_cast and t.status.can_move)
	fresh(t)
	# buildings are never crowd-controlled
	var tc = _me.town_centers()[0]
	check("buildings ignore crowd control", tc.bm.add(StunBuff.new(2.0), h) == null)
	# dots and grievous wounds
	var d = dummy_troop()
	d.bm.add(DotBuff.new(10.0, 3.0, 1.0, Combat.TRUE), h)
	var before = d.hp
	advance(3.1, [d])
	check("DOT ticks through the damage pipeline", before - d.hp == 30, "(%d)" % (before - d.hp))
	d.hp = d.hp_max - 1000
	d.bm.add(GrievousWoundsBuff.new(0.4, 5.0), h)
	var healed = Combat.heal(h, d, 100.0)
	check("grievous wounds cut healing by 40%", healed == 60, "(%d)" % healed)
	# marks
	d.bm.clear_all(true)
	d.bm.add(MarkBuff.new(0.5, 5.0, true), h)
	var marked = hp_lost(d, func(): spell(h, d, 100.0))
	var after_mark = hp_lost(d, func(): spell(h, d, 100.0))
	check("a mark amplifies its owner's damage once when consumed", marked == 150 and after_mark == 100, "(%d then %d)" % [marked, after_mark])
	# stealth breaks on damage
	h.bm.add(StealthBuff.new(5.0), h)
	var was_stealth = h.status.stealthed
	spell(h, d, 1.0)
	check("stealth is a status flag and breaks when the unit deals damage", was_stealth and not h.status.stealthed)


func _test_diminishing_returns():
	var h = hero()
	var eh = enemy_hero()
	big(eh)
	fresh(eh)
	var results = []
	for i in range(4):
		var b = eh.bm.add(StunBuff.new(2.0), h)
		results.append(b.duration if b != null else -1.0)
		eh.bm.cleanse()
		advance(0.5, [eh])
	check("hero DR: 100%, 50%, 25%, then immune", near(results[0], 2.0) and near(results[1], 1.0) and near(results[2], 0.5) and results[3] < 0.0, "(%s)" % str(results))
	advance(3.2, [eh])
	var later = eh.bm.add(StunBuff.new(2.0), h)
	check("hero DR: the immunity ends after 3 s", later != null and near(later.duration, 2.0), "(%s)" % (str(later.duration) if later != null else "blocked"))
	eh.bm.cleanse()
	advance(7.0, [eh])
	var reset = eh.bm.add(StunBuff.new(2.0), h)
	check("hero DR: counter resets after 6 s", reset != null and near(reset.duration, 2.0))
	eh.bm.cleanse()
	fresh(eh)
	# a different CC type has its own counter
	eh.bm.add(StunBuff.new(2.0), h)
	eh.bm.cleanse()
	var root = eh.bm.add(RootBuff.new(2.0), h)
	check("hero DR: each CC type counts separately", root != null and near(root.duration, 2.0))
	fresh(eh)
	# slows have no DR; troops none at all
	var t = dummy_troop()
	var troop_durations = []
	for i in range(4):
		var b = t.bm.add(StunBuff.new(2.0), h)
		troop_durations.append(b.duration if b != null else -1.0)
		t.bm.cleanse()
	check("troops have no diminishing returns", troop_durations == [2.0, 2.0, 2.0, 2.0], "(%s)" % str(troop_durations))
	var slow_durations = []
	for i in range(4):
		var b = eh.bm.add(SlowBuff.new(0.3, 2.0), h)
		slow_durations.append(b.duration)
	check("slows are not subject to diminishing returns", slow_durations == [2.0, 2.0, 2.0, 2.0])
	fresh(eh)
	# DR then tenacity multiply
	eh.bm.add(StatModBuff.new("test_tenacity", 60.0).flat("tenacity", 0.5), eh)
	var first = eh.bm.add(StunBuff.new(2.0), h)
	eh.bm.cleanse()
	var second = eh.bm.add(StunBuff.new(2.0), h)
	check("tenacity and DR multiply", near(first.duration, 1.0) and near(second.duration, 0.5), "(%.2f, %.2f)" % [first.duration, second.duration])
	fresh(eh)


func _test_shields():
	var h = hero()
	var t = dummy_troop()
	var a = dummy_troop(false, 1.0)
	var b = dummy_troop(false, 2.0)
	Combat.shield(a, t, 100.0, 5.0)
	check("a shield absorbs damage", hp_lost(t, func(): spell(h, t, 60.0)) == 0 and near(t.bm.shield_total(), 40.0))
	Combat.shield(a, t, 100.0, 5.0)
	check("recasting from the same source stacks the amount", near(t.bm.shield_total(), 140.0) and t.bm.count("shield") == 1, "(%.0f)" % t.bm.shield_total())
	Combat.shield(a, t, 100.0, 5.0)
	Combat.shield(a, t, 100.0, 5.0)
	check("same-source shield stacking caps at 2x one cast", near(t.bm.shield_total(), 200.0), "(%.0f)" % t.bm.shield_total())
	fresh(t)
	# earliest expiring first, regardless of cast order
	Combat.shield(b, t, 50.0, 8.0)
	Combat.shield(a, t, 50.0, 3.0)
	check("one shield entry per source", t.bm.count("shield") == 2 and near(t.bm.shield_total(), 100.0))
	var lost = hp_lost(t, func(): spell(h, t, 70.0))
	var remaining_source_b = t.bm.get_buff("shield", b)
	check("the shield expiring first drains first", lost == 0 and t.bm.get_buff("shield", a) == null and remaining_source_b != null and near(remaining_source_b.value, 30.0), "(lost %d)" % lost)
	lost = hp_lost(t, func(): spell(h, t, 50.0))
	check("damage beyond the shields hurts", lost == 20 and t.bm.shield_total() == 0.0)
	# shields come after mitigation
	t.stats.set_base("armour", 100.0)
	t.rebuild_stats()
	Combat.shield(a, t, 60.0, 5.0)
	lost = hp_lost(t, func(): spell(h, t, 200.0, Combat.PHYSICAL))
	check("shields absorb after armour (200 -> 100 -> 60 absorbed -> 40 lost)", lost == 40, "(%d)" % lost)
	t.stats.set_base("armour", 0.0)
	t.rebuild_stats()
	# shield expiry
	Combat.shield(a, t, 50.0, 2.0)
	advance(2.1, [t])
	check("shields expire", t.bm.shield_total() == 0.0)
	fresh(t)


func _test_lifesteal_and_credit():
	var h = hero()
	var t = dummy_troop()
	h.hp = h.hp_max - 300
	h.bm.add(StatModBuff.new("test_lifesteal", 60.0).flat("lifesteal", 0.9), h)
	check("lifesteal stat is capped to 1.0 in Stats, 35% in Combat", h.stats.lifesteal > 0.35)
	var before = h.hp
	Combat.deal_damage(h, t, 100.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	check("lifesteal heals at most 35% of basic attack damage", h.hp - before == 35, "(+%d)" % (h.hp - before))
	before = h.hp
	spell(h, t, 100.0)
	Combat.deal_damage(h, t, 100.0, Combat.TRUE, Combat.DOT, [])
	Combat.deal_damage(h, t, 100.0, Combat.TRUE, Combat.BASIC, ["no_counter", "no_lifesteal"])
	check("no lifesteal from spells, DOTs or no_lifesteal hits", h.hp == before, "(+%d)" % (h.hp - before))
	h.bm.cleanse()
	h.bm.clear_all(true)
	# assists
	var allies = ally_heroes()
	var eh = enemy_hero()
	if allies.size() >= 2 and eh != null:
		var a1 = allies[0]
		var a2 = allies[1]
		big(eh)
		eh.credit.clear()
		spell(a1, eh, 10.0)
		eh.bm.add(SlowBuff.new(0.3, 2.0), a2)
		var list = Combat.assists_for(eh, h)
		check("assists: heroes who damaged or CC'd the victim are credited", list.has(a1) and list.has(a2) and not list.has(h), "(%d)" % list.size())
		advance(9.0)
		check("assists: still credited 9 s later", Combat.assists_for(eh, h).has(a1))
		advance(1.5)
		check("assists: the window closes after 10 s", Combat.assists_for(eh, h).size() == 0)
		h.support.clear()
		Combat.heal(a1, h, 5.0)
		Combat.shield(a2, h, 50.0, 3.0)
		var sup = Combat.assists_for(eh, h)
		check("assists: allies who healed or shielded the killer count", sup.has(a1) and sup.has(a2))
		var weak = eh
		weak.hp = 1
		var killer_slot_hero = a1
		spell(killer_slot_hero, weak, 50.0)
		check("the kill records killer and assists", weak.last_credit.has("killer") and weak.last_credit.killer == killer_slot_hero)
	else:
		check("assists: needs allied heroes", false)


func _test_units_and_shims():
	var t = dummy_troop()
	t.bm.add(StatModBuff.from_data("speed", 0.5, 4.0))
	t.rebuild_stats()
	check("from_data('speed', 0.5) is a slow", t.bm.has_key("slow") and near(t.stats.move_speed, t.stats.base_move_speed * 0.5, 0.01))
	t.bm.add(StatModBuff.from_data("damage", 1.25, 4.0))
	t.rebuild_stats()
	check("from_data('damage') multiplies attack damage", near(t.stats.mult_part[Stats.S.ATTACK_DAMAGE], 1.25))
	t.bm.add(StatModBuff.from_data("damage", 1.4, 4.0), hero())
	t.rebuild_stats()
	check("two damage buffs: the strongest applies", near(t.stats.mult_part[Stats.S.ATTACK_DAMAGE], 1.4))
	t.bm.add(StatModBuff.from_data("armor", 0.3, 4.0))
	t.rebuild_stats()
	check("armour buff raises armour", t.stats.armour_fraction() > 0.29 and near(t.stats.armour, t.stats.armour_before_buffs + Stats.points_from_fraction(0.3), 0.01), "(%.2f)" % t.stats.armour_fraction())
	var list = t.buff_list()
	check("buff_list() entries carry key, icon, stacks, remaining, duration, negative", list.size() >= 3 and list[0].has_all(["key", "icon", "stacks", "remaining", "duration", "negative"]))
	t.stun(1.0)
	check("stun() sets stunned with time left", t.status.stunned and t.bm.longest_remaining(Buff.STUN) > 0.0)
	var net = t.bm.to_net()
	check("to_net() is a compact [key, stacks, remaining, duration] list", net.size() >= 4 and net[0].size() == 4)
	var mask = t.status.to_mask()
	var s2 = Status.new()
	s2.from_mask(mask)
	check("status flags round-trip through the replication mask", s2.stunned and not s2.silenced and not s2.can_move)
	fresh(t)
	# real attacks: a troop's swing goes through the pipeline
	var enemy = dummy_troop()
	t.global_position = enemy.global_position + Vector3(1.0, 0, 0)
	var dealt = Combat.deal_damage(t, enemy, 40.0)
	check("a troop's basic attack deals counter-adjusted damage", dealt > 0)
	# hero cast with magic damage type
	var h = hero()
	var old_key = h.hero_key
	h.hero_key = "saruman"
	h.ranks["Q"] = 1
	h.cooldowns.clear()
	h.mana = h.mana_max
	var target = dummy_troop()
	target.stats.set_base("magic_resist", 100.0)
	target.stats.set_base("armour", 0.0)
	target.rebuild_stats()
	var fireball_hp = hp_lost(target, func(): HeroAbilities.hit(h, target, GameData.ability_at_rank(GameData.HEROES.saruman.abilities[0], 1)))
	check("magic abilities (Saruman Q) are mitigated by magic resist", fireball_hp == int(round(85 * 0.5)), "(%d)" % fireball_hp)
	h.hero_key = "boromir"
	HeroAbilities.hit(h, target, {"kind": "strike", "damage": 0.0, "stun": 1.0})
	check("ability hit() stuns through the BuffManager", target.status.stunned)
	h.hero_key = old_key


func _test_migration_and_replication():
	"""M1 finish: data-driven buffs, Wedge through the hit hook, buffs/status/stats replicated for every unit."""
	check("from_data: speed < 1 is a slow, > 1 a haste", StatModBuff.from_data("speed", 0.7, 3.0) is SlowBuff and StatModBuff.from_data("speed", 1.3, 3.0) is HasteBuff)
	check("from_data: damage / attack_speed / armor are stat mods", StatModBuff.from_data("damage", 1.2, 3.0).key == "mod_damage_up" and StatModBuff.from_data("attack_speed", 0.8, 3.0).key == "mod_attack_speed_down" and StatModBuff.from_data("armor", 0.2, 3.0).key == "armor_up")
	var t = dummy_troop()
	t.bm.add(StatModBuff.from_data("damage", 1.5, 4.0), hero())
	t.rebuild_stats()
	check("basic attacks read stats.attack_damage (buffs included)", near(t.stats.attack_damage, t.attack_damage * t.stats.mult_part[Stats.S.ATTACK_DAMAGE], 0.01) and t.stats.mult_part[Stats.S.ATTACK_DAMAGE] > 1.49)
	# slow state: every non-hero unit with a status or buff is listed, clean ones are not
	var rep = _match.replicator
	var clean = dummy_troop(true, 2.0)
	fresh(clean)
	t.stun(2.0)
	if rep != null and rep.has_method("_unit_status"):
		var ids = {}
		for e in rep._unit_status():
			ids[e[0]] = e
		check("slow state lists a stunned troop (flags + buffs)", ids.has(t.net_id) and (ids[t.net_id][1] & t.status.to_mask()) != 0 and ids[t.net_id][2].size() >= 1)
		check("slow state leaves clean units out", not ids.has(clean.net_id))
	else:
		check("Replicator found for the slow-state check", false)
	# a client puppet applying what the host sent
	var mask = t.status.to_mask()
	var net = t.bm.to_net()
	var p = dummy_troop(true, 4.0)
	fresh(p)
	p.puppet = true
	p.apply_net_status(mask, net)
	var keys = p.buff_list().map(func(e): return e.key)
	check("puppet: replicated stun sets status", p.status.stunned and not p.status.can_move and not p.status.can_attack)
	check("puppet: buff_list() shows the replicated buffs", keys.has("stun") and keys.has("mod_damage_up"))
	p.apply_net_status(0, [])
	check("puppet: an empty update clears status and buffs", not p.status.stunned and p.status.can_move and p.buff_list().is_empty())
	p.puppet = false
	p.bm.rebuild_status()
	# hero stats for client HUDs
	var h = hero()
	h.rebuild_stats()
	var s2 = Stats.new()
	s2.set_net(h.stats.to_net())
	check("hero stats round-trip through the slow state", near(s2.attack_damage, h.stats.attack_damage, 0.01) and near(s2.armour, h.stats.armour, 0.01) and near(s2.move_speed, h.stats.move_speed, 0.01) and near(s2.attack_speed, h.stats.attack_speed, 0.01))
	fresh(t)


func _troop_at(offset: Vector3):
	var u = dummy_troop(true, 0.0)
	u.global_position = hero().global_position + offset
	fresh(u)
	return u


func _fly(m, seconds = 1.5):
	"""Step a missile by hand (the test runs inside one physics frame, so rebuild the grid each step)."""
	var steps = int(seconds * 60.0)
	for i in range(steps):
		if not is_instance_valid(m) or m.is_queued_for_deletion():
			return
		SpatialGrid._built_frame = -1
		m._physics_process(1.0 / 60.0)


func _test_missiles():
	"""M2 / A7: skillshots fly and can be dodged; ground areas are telegraphed and land later."""
	var h = hero()
	var dir = Vector3(0, 0, -1)
	var a = _troop_at(dir * 6.0)
	var hits = []
	var m = Missile.line(h, h.global_position, dir, 12.0, 1.0, false, func(t): hits.append(t))
	check("a skillshot hits nothing the moment it is cast", hits.is_empty())
	_fly(m)
	check("a skillshot hits the first unit on its line", hits.has(a) and hits.size() == 1, "(%d hits)" % hits.size())
	check("a non-piercing skillshot stops at its first hit", not is_instance_valid(m) or m.is_queued_for_deletion())
	# dodge: the target steps aside before the missile arrives
	var b = _troop_at(dir * 8.0)
	hits.clear()
	m = Missile.line(h, h.global_position, dir, 12.0, 1.0, false, func(t): hits.append(t))
	_fly(m, 0.1)
	b.global_position += Vector3(4.0, 0, 0)
	a.global_position += Vector3(-4.0, 0, 0)
	_fly(m)
	check("stepping out of the line dodges a skillshot", not hits.has(b) and not hits.has(a))
	# pierce
	var c = _troop_at(dir * 5.0)
	var d = _troop_at(dir * 9.0)
	hits.clear()
	m = Missile.line(h, h.global_position, dir, 12.0, 1.0, true, func(t): hits.append(t))
	_fly(m)
	check("a piercing skillshot hits every unit on its line, once each", hits.has(c) and hits.has(d) and hits.count(c) == 1)
	# telegraph
	var landed = []
	var t = Missile.telegraph(h, c.global_position, 2.0, 0.5, func(at): landed.append(at))
	t._physics_process(1.0 / 60.0)
	check("a telegraphed area does not land at once", landed.is_empty())
	advance(0.6)
	t._physics_process(1.0 / 60.0)
	check("a telegraphed area lands after its delay", landed.size() == 1)
	# through the ability code: no instant damage
	var hp0 = c.hp
	var err = HeroAbilities._skillshot(_match, h, {"kind": "skillshot", "range": 10.0, "width": 1.0, "damage": 50.0}, c.global_position)
	check("a skillshot ability does no damage until its missile arrives", err == "" and c.hp == hp0)
	err = HeroAbilities._ground_aoe(_match, h, {"kind": "ground_aoe", "range": 10.0, "radius": 2.0, "damage": 50.0}, c.global_position)
	check("a ground-area ability does no damage until its telegraph ends", err == "" and c.hp == hp0)
	for u in [a, b, c, d]:
		u.global_position = hero().global_position + Vector3(40, 0, 40)
	# A8: deterministic crit meter
	var cr = _troop_at(Vector3(30, 0, 30))
	cr.stats.set_base("crit_chance", 0.5)
	cr.rebuild_stats()
	cr._crit_meter = 0.0
	var rolls = [cr._crit_mult(), cr._crit_mult(), cr._crit_mult(), cr._crit_mult()]
	check("crit meter: 50% crit chance crits every second attack, for x1.75", rolls == [1.0, 1.75, 1.0, 1.75], str(rolls))


func _test_spell(h, d) -> Spell:
	var sp = load(Spell.KIND_SCRIPTS.nova).new()
	sp.hero = h
	sp.key = "T"
	sp.custom_data = d
	sp.charges = sp.max_charges()
	h.spells["T"] = sp
	h.cooldowns["T"] = 0.0
	return sp


func _test_spells():
	"""M2 / A6: the Spell state machine, windups, channels, recasts, charges, toggles."""
	var h = fresh(hero())
	var base = {"key": "T", "name": "Test", "kind": "nova", "radius": 0.1, "cooldown": 10.0, "mana": 10.0}
	h.mana = 1000.0
	var sp = _test_spell(h, base.duplicate())
	var err = sp.cast(_match, null, null)
	check("spell: an instant spell casts, spends mana and starts its cooldown", err == "" and near(h.mana, 990.0) and h.cooldown_left("T") > 9.0, "%s %.1f %.1f" % [err, h.mana, h.cooldown_left("T")])
	check("spell: it can't be cast again on cooldown", sp.cast(_match, null, null).begins_with("Test is on cooldown"))
	# windup, cancelled by moving
	var d = base.duplicate()
	d["windup"] = 0.3
	sp = _test_spell(h, d)
	h.mana = 1000.0
	err = sp.cast(_match, null, null)
	check("spell: a windup spell enters CASTING and spends nothing yet", err == "" and sp.state == Spell.State.CASTING and near(h.mana, 1000.0))
	h.order_move(h.global_position + Vector3(1, 0, 0))
	h.order_stop()
	check("spell: a move order cancels the windup, nothing spent", sp.state == Spell.State.READY and near(h.mana, 1000.0) and h.cooldown_left("T") == 0.0)
	sp.cast(_match, null, null)
	advance(0.35)
	sp.tick()
	check("spell: the windup finishes into the effect, then the cooldown", sp.state == Spell.State.READY and near(h.mana, 990.0) and h.cooldown_left("T") > 9.0)
	# stun during the windup
	sp = _test_spell(h, d)
	sp.cast(_match, null, null)
	h.bm.add(StunBuff.new(), h, 1.0)
	sp.tick()
	check("spell: a stun during the windup cancels it", sp.state == Spell.State.READY and h.cooldown_left("T") == 0.0)
	fresh(h)
	# channel
	d = base.duplicate()
	d["channel"] = 1.0
	sp = _test_spell(h, d)
	sp.cast(_match, null, null)
	check("spell: a channel spell enters CHANNELING after its effect", sp.state == Spell.State.CHANNELING)
	h.order_move(h.global_position + Vector3(1, 0, 0))
	h.order_stop()
	check("spell: moving interrupts a channel", sp.state == Spell.State.READY)
	# recast
	d = base.duplicate()
	d["recasts"] = [{"mana": 0.0, "name": "Test Again"}]
	sp = _test_spell(h, d)
	h.mana = 1000.0
	sp.cast(_match, null, null)
	check("spell: a recast spell opens a recast window with no cooldown yet", sp.in_recast() and h.cooldown_left("T") == 0.0 and sp.data().name == "Test Again")
	err = sp.cast(_match, null, null)
	check("spell: the recast uses its own data, then the cooldown starts", err == "" and near(h.mana, 990.0) and not sp.in_recast() and h.cooldown_left("T") > 9.0)
	sp = _test_spell(h, d)
	sp.cast(_match, null, null)
	advance(Spell.RECAST_WINDOW + 0.1)
	sp.tick()
	check("spell: an unused recast window closes after 3 s and starts the cooldown", not sp.in_recast() and h.cooldown_left("T") > 9.0)
	# charges
	d = base.duplicate()
	d["charges"] = 3
	sp = _test_spell(h, d)
	var ok = 0
	for i in range(3):
		if sp.cast(_match, null, null) == "":
			ok += 1
	check("spell: 3 charges cast 3 times in a row", ok == 3 and sp.charges == 0)
	check("spell: out of charges it is on cooldown", sp.cast(_match, null, null) != "")
	advance(10.1 * h.stats.cooldown_scale())
	sp.tick()
	check("spell: a charge comes back after the cooldown", sp.charges == 1 and sp.cast(_match, null, null) == "")
	# toggle
	d = base.duplicate()
	d["toggle"] = true
	d["cooldown"] = 1.0
	sp = _test_spell(h, d)
	h.mana = 1000.0
	sp.cast(_match, null, null)
	check("spell: a toggle turns on and spends mana", sp.toggled and near(h.mana, 990.0))
	advance(1.1)
	h.mana = 0.0
	err = sp.cast(_match, null, null)
	check("spell: a toggle turns off for free", err == "" and not sp.toggled, err)
	# network copy
	sp.toggled = true
	var copy = _test_spell(h, d)
	copy.set_net(sp.to_net())
	check("spell: charges, recast and toggle state replicate", copy.toggled)
	h.spells.erase("T")
	h.cooldowns.erase("T")
	h.mana = h.mana_max


func _test_score():
	"""M4: kills, deaths, assists, last hits and the kill banners (runs last: it kills heroes)."""
	var h = fresh(hero())
	var me = h.player
	var events = []
	var listener = func(ev): events.append(ev)
	_match.announced.connect(listener)
	var lh0 = me.score.lh
	var t = _troop_at(Vector3(2, 0, 0))
	spell(h, t, 1.0e9)
	check("score: a hero's killing blow on a troop is a last hit", me.score.lh == lh0 + 1, "%d -> %d" % [lh0, me.score.lh])
	var e1 = enemy_hero()
	var k0 = me.score.k
	var d0 = e1.player.score.d
	_match.remove_meta("first_blood")
	spell(h, fresh(e1), 1.0e9)
	check("score: a hero kill counts a kill and a death", me.score.k == k0 + 1 and e1.player.score.d == d0 + 1)
	check("score: the first hero kill of the match is First Blood", events.size() >= 1 and events[-1].kind == "first_blood" and events[-1].killer == me.slot_index)
	var e2 = enemy_hero()
	if e2 != null:
		spell(h, fresh(e2), 1.0e9)
		check("score: a second kill within 10 s is a Double kill", events[-1].kind == "multi" and events[-1].text == "Double kill", str(events[-1]))
	else:
		check("score: a second enemy hero to kill", false)
	# shut down: an enemy on a 3-kill streak (bring the first one back for it)
	e1.set_dead(false)
	e1.hp = e1.hp_max
	e1.player.score.streak = 3
	advance(Score.MULTI_KILL_WINDOW + 1.0)
	spell(h, fresh(e1), 1.0e9)
	check("score: killing a hero on a 3-kill streak is a Shut down", events[-1].kind == "shut_down" and e1.player.score.streak == 0, str(events[-1]))
	check("score: the scoreboard sums a team's kills", Score.team_kills(_match, me.team) >= me.score.k)
	events.clear()
	Score.event(_match, "Tower claimed", -1, me.slot_index)
	check("score: an event banner reaches the HUD", events.size() == 1 and events[0].kind == "event" and events[0].text == "Tower claimed")
	var mi = _match.hud.match_info if _match.hud != null else null
	if mi != null:
		mi.show_announcement({"kind": "event", "text": "Lair cleared", "team": 99, "killer": -1, "killer_hero": false, "victim": -1})
		check("score: a team-only banner is hidden from the other team", mi._banner_text.text != "Lair cleared")
	check("score: kills reach the HUD's kill feed", mi == null or mi._feed.get_child_count() >= 1)
	_match.announced.disconnect(listener)
	# M4 ping wheel: the chosen kind reaches your team
	_match._cmd_ping({"player": me.slot_index, "pos": h.global_position, "kind": "omw"})
	_match._cmd_ping({"player": me.slot_index, "pos": h.global_position, "kind": "missing"})
	if _match.hud != null:
		var texts = []
		for c in _match.hud._toasts.get_children():
			texts.append(c.get_child(0).text)
		check("ping wheel: On my way and Missing pings show for your team", texts.any(func(t): return t.ends_with("On my way")) and texts.any(func(t): return t.ends_with("Enemy missing!")), str(texts))


# --- v4 data tables (source/lotr/data) -------------------------------------------------------------
func _test_data_tables():
	# every hero has a full kit: passive and Q/W/E/R with a kind, cooldown, mana and description
	var bad = []
	for hero_key in GameData.HEROES:
		var k = HeroKits.kit(hero_key)
		if k.is_empty() or not k.has("passive") or not k.has("omb"):
			bad.append(hero_key)
			continue
		for key in ["Q", "W", "E", "R"]:
			var a = k["abilities"].get(key, {})
			for field in ["name", "kind", "cooldown", "mana", "desc"]:
				if not a.has(field):
					bad.append("%s %s %s" % [hero_key, key, field])
	check("every hero has a full v4 kit", bad.is_empty() and HeroKits.KITS.size() == 12, str(bad))
	var summons_ok = true
	for hero_key in HeroKits.KITS:
		for key in HeroKits.KITS[hero_key]["abilities"]:
			var a = HeroKits.KITS[hero_key]["abilities"][key]
			if a.has("horde") and not HeroKits.SUMMONS.has(a["horde"]):
				summons_ok = false
	check("every summoned horde in a kit is defined", summons_ok)
	check("leadership: Boromir leads Gondor infantry, not Gondor riders or Rohan infantry",
		HeroKits.leads("boromir", "gondor", "infantry") and not HeroKits.leads("boromir", "gondor", "rider")
		and not HeroKits.leads("boromir", "rohan", "infantry"))
	check("leadership: Aragorn leads anyone; Éowyn leads no one",
		HeroKits.leads("aragorn", "rohan", "archer") and not HeroKits.leads("eowyn", "rohan", "rider"))
	check("levels: max 13, ultimate at 6 and 11", HeroKits.LEVELS["max"] == 13 and HeroKits.LEVELS["ultimate"] == [6, 11])

	# items: 6 slots, every listed item exists, components exist and sit a tier lower, costs grow
	var items_ok = ItemData.SLOTS == 6 and ItemData.ORDER.size() == ItemData.ITEMS.size()
	for key in ItemData.ITEMS:
		var it = ItemData.ITEMS[key]
		if not key in ItemData.ORDER:
			items_ok = false
		for part in it.get("from", []):
			if not ItemData.ITEMS.has(part) or ItemData.ITEMS[part]["tier"] >= it["tier"] \
					or ItemData.ITEMS[part]["cost"] >= it["cost"]:
				items_ok = false
		if it["tier"] > 1 and it.get("from", []).is_empty():
			items_ok = false
	check("items: 6 slots, tiered recipes are consistent", items_ok)
	check("items: owned components are credited once",
		ItemData.price_for("dunedain_edge", ["elven_blade", "crit_shard"]) == 470
		and ItemData.price_for("dunedain_edge", []) == 700
		and ItemData.price_for("windrunner_boots", ["rohan_boots", "rohan_boots"]) == 520)
	var rec_ok = true
	for hero_key in HeroKits.KITS:
		for key in ItemData.recommended(hero_key):
			if not ItemData.ITEMS.has(key):
				rec_ok = false
	check("items: every hero has a recommended build of real items", rec_ok)

	# powers: 10 per playable faction in 3 tiers, one ultimate, tier rule enforced
	var powers_ok = true
	for faction in GameData.PLAYABLE_FACTIONS:
		var ps = PowerData.powers(faction)
		var ultimates = 0
		var tiers = {}
		for key in ps:
			tiers[ps[key]["tier"]] = true
			if ps[key].get("ultimate", false):
				ultimates += 1
			var h = ps[key].get("horde", "")
			if h != "" and not PowerData.SUMMONS.has(h) and not HeroKits.SUMMONS.has(h):
				powers_ok = false
		if ps.size() != 10 or tiers.size() != 3 or ultimates != 1:
			powers_ok = false
	check("powers: 10 per faction in 3 tiers with one ultimate", powers_ok)
	check("powers: tier 2 needs a tier-1 power and enough points",
		PowerData.can_unlock("gondor", "rally", [], 1) and not PowerData.can_unlock("gondor", "eagles", [], 9)
		and PowerData.can_unlock("gondor", "eagles", ["rally"], 2) and not PowerData.can_unlock("gondor", "eagles", ["rally"], 1)
		and not PowerData.can_unlock("gondor", "army_of_the_dead", ["rally"], 9))

	# objectives and match flow numbers
	check("respawn: 5s early, +1.5s a minute after 2, capped at 35s",
		near(ObjectiveData.respawn_time(1.0), 5.0) and near(ObjectiveData.respawn_time(6.0), 11.0)
		and near(ObjectiveData.respawn_time(60.0), 35.0))
	check("hero kill gold: 300 minus 60 per death streak, at least 150",
		ObjectiveData.kill_gold(0) == 300 and ObjectiveData.kill_gold(2) == 180 and ObjectiveData.kill_gold(9) == 150)
	var lairs_ok = true
	for key in ObjectiveData.LAIRS:
		for c in ObjectiveData.LAIRS[key]["creatures"]:
			if not GameData.CREATURES.has(c):
				lairs_ok = false
	check("objectives: lair creatures exist; the boss chain ends with the Balrog and repeats it",
		lairs_ok and ObjectiveData.boss_at(2)["key"] == "balrog" and ObjectiveData.boss_at(7)["key"] == "balrog")


# --- M6: leadership auras (combat/Leadership.gd) ---------------------------------------------------
func _test_leadership():
	var h = hero()
	var saved_key = h.hero_key
	h.hero_key = "aragorn"  # Aragorn leads every friendly horde: +25% damage
	var near_troop = fresh(dummy_troop(false, 0.0))
	var far_troop = fresh(dummy_troop(false, 0.0))
	far_troop.global_position = h.global_position + Vector3(HeroKits.LEADERSHIP_RADIUS + 6.0, 0, 0)
	var foe = fresh(dummy_troop(true, 1.0))
	var before = near_troop.stats.attack_damage
	Leadership.tick(_match)
	near_troop.rebuild_stats()
	check("leadership: a friendly horde near Aragorn deals 25% more",
		near_troop.bm.has_key("lead_aragorn") and near(near_troop.stats.attack_damage, before * 1.25, 0.5),
		"(%.1f -> %.1f)" % [before, near_troop.stats.attack_damage])
	check("leadership: no aura out of range or on enemies",
		not far_troop.bm.has_key("lead_aragorn") and not foe.bm.has_key("lead_aragorn"))
	advance(Leadership.LINGER + 0.1, [near_troop])
	near_troop.rebuild_stats()
	check("leadership: the aura fades once it is not refreshed",
		not near_troop.bm.has_key("lead_aragorn") and near(near_troop.stats.attack_damage, before, 0.5))
	h.hero_key = "eowyn"  # leads no one
	Leadership.tick(_match)
	check("leadership: a hero without leadership gives no aura", not near_troop.bm.has_key("lead_eowyn"))
	h.hero_key = saved_key
	for u in [near_troop, far_troop, foe]:
		u.queue_free()


# --- M6: passives (combat/Passives.gd) ------------------------------------------------------------
func _use_passive(h, key):
	h.bm.remove_by_key(Passives.KEY)
	h.hero_key = key
	Passives.attach(h)
	h.rebuild_stats()
	return h.bm.get_buff(Passives.KEY)


func _test_passives():
	check("passives: every hero starts with its passive", _passives_at_start, str(_missing_passives))
	var h = hero()
	var saved_key = h.hero_key
	var t = fresh(dummy_troop(true, 0.0))

	# Théoden: consecutive hits on one target deal more
	fresh(h)
	_use_passive(h, "theoden")
	var a = hp_lost(t, func(): Combat.deal_damage(h, t, 20.0, Combat.TRUE, Combat.BASIC, ["no_counter"]))
	var b = hp_lost(t, func(): Combat.deal_damage(h, t, 20.0, Combat.TRUE, Combat.BASIC, ["no_counter"]))
	check("Théoden: the second hit in a row deals more", b == a + 6, "(%d, %d)" % [a, b])

	# Boromir: his hit marks, the 4th allied hit stuns; then immune
	fresh(t)
	_use_passive(h, "boromir")
	Combat.deal_damage(h, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	var ally = dummy_troop(false, 1.0)
	for i in range(3):
		Combat.deal_damage(ally, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	check("Boromir: the 4th allied hit on his mark stuns", t.bm.has_type(Buff.STUN) and t.bm.has_key("concussion_immune"))
	var p = h.bm.get_buff(Passives.KEY)
	p._next_block = 0.0
	var blocked = hp_lost(h, func(): Combat.deal_damage(t, h, 50.0, Combat.TRUE, Combat.BASIC, ["no_counter"]))
	var second = hp_lost(h, func(): Combat.deal_damage(t, h, 50.0, Combat.TRUE, Combat.BASIC, ["no_counter"]))
	check("Boromir: blocks the first hit, not the next", blocked == 0 and second > 0, "(%d, %d)" % [blocked, second])

	# Uglúk: tempered armour and magic resist
	fresh(h)
	var armour_before = h.stats.armour
	var mr_before = h.stats.magic_resist
	_use_passive(h, "ugluk")
	check("Uglúk: +armour and +20 magic resist", h.stats.armour > armour_before + 20.0 and near(h.stats.magic_resist, mr_before + 20.0, 0.5),
		"(%.0f -> %.0f)" % [armour_before, h.stats.armour])

	# Witch-king: hit marks, next hit detonates with grievous wounds; cheats death once
	fresh(t)
	_use_passive(h, "witch_king")
	Combat.deal_damage(h, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	var marked = t.bm.has_key("morgul_mark")
	Combat.deal_damage(h, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	check("Witch-king: the second hit detonates the mark with grievous wounds",
		marked and not t.bm.has_key("morgul_mark") and t.bm.has_type(Buff.GRIEVOUS))
	h.hp = 50
	Combat.deal_damage(t, h, 5000.0, Combat.TRUE, Combat.SPELL, ["no_counter"])
	check("Witch-king: survives a lethal blow once", h.is_alive() and h.hp == 1, "(hp %d)" % h.hp)
	h.hp = h.stats.max_hp

	# Lurtz: more damage to rooted targets
	fresh(t)
	fresh(h)
	_use_passive(h, "lurtz")
	var free_hit = hp_lost(t, func(): Combat.deal_damage(h, t, 100.0, Combat.TRUE, Combat.SPELL, ["no_counter"]))
	t.bm.add(RootBuff.new(2.0), h)
	var rooted_hit = hp_lost(t, func(): Combat.deal_damage(h, t, 100.0, Combat.TRUE, Combat.SPELL, ["no_counter"]))
	check("Lurtz: 15% more damage to a rooted target", rooted_hit == 115 and free_hit == 100, "(%d, %d)" % [free_hit, rooted_hit])

	# Gothmog: units dying nearby feed souls
	fresh(t)
	var lt = _use_passive(h, "gothmog")
	var dmg_before = h.stats.attack_damage
	for i in range(5):
		Passives.on_unit_died(ally)
	h.rebuild_stats()
	check("Gothmog: deaths nearby add souls and damage", lt.souls == 5 and near(h.stats.attack_damage, dmg_before + 1.0, 0.1),
		"(souls %d)" % lt.souls)

	# Faramir: a hero takedown hastes him
	fresh(h)
	var rp = _use_passive(h, "faramir")
	rp.on_kill(enemy_hero(), null)
	check("Faramir: a hero takedown gives haste", h.bm.has_key("rangers_eye"))

	# Éomer: a cast speeds up the next two attacks
	var mp = _use_passive(h, "eomer")
	h.bm.fire_cast("Q")
	var flow = h.bm.has_key("marshal_flow")
	Combat.deal_damage(h, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	Combat.deal_damage(h, t, 1.0, Combat.TRUE, Combat.BASIC, ["no_counter"])
	check("Éomer: a cast speeds his next two attacks only", flow and not h.bm.has_key("marshal_flow") and mp.charges == 0)

	h.bm.remove_by_key(Passives.KEY)
	h.hero_key = saved_key
	Passives.attach(h)
	fresh(h)
	h.hp = h.stats.max_hp
	t.queue_free()
	ally.queue_free()


# --- M6 part 2: kit abilities --------------------------------------------------------------------
func _kit(h, key: String):
	h.hero_key = key
	fresh(h)
	h.spells.clear()
	h.ranks = {"Q": 1, "W": 1, "E": 1, "R": 1}
	h.cooldowns.clear()
	h.mana = h.mana_max
	h.hp = h.hp_max
	SpatialGrid._built_frame = -1  # units moved inside this frame


func _troop_near(enemy: bool, offset: Vector3):
	var u = dummy_troop(enemy, 0.0)
	u.global_position = hero().global_position + offset
	SpatialGrid._built_frame = -1
	return fresh(u)


func _test_kits():
	var h = hero()
	var saved_key = h.hero_key
	var saved_ranks = h.ranks.duplicate()
	var modes_ok = true
	var scripts_ok = true
	for key in HeroKits.KITS:
		h.hero_key = key
		h.spells.clear()
		for a in h.abilities():
			if not HeroAbilities.aim(a).mode in ["unit", "self", "point", "line"]:
				modes_ok = false
			if h.spell(a.key).get_script() == Spell:
				scripts_ok = false
				print("no spell script: %s %s (%s)" % [key, a.key, a.kind])
	check("kits: every hero's Q/W/E/R come from HeroKits with an aim mode", modes_ok and hero().abilities().size() == 4)
	check("kits: every kit ability has a spell behind it", scripts_ok)

	for u in _spawned:  # earlier tests' dummies stand where these go
		if is_instance_valid(u):
			u.global_position = hero().global_position + Vector3(60, 0, 60)
	var front = _troop_near(true, Vector3(3, 0, 0))
	var front_pos = front.global_position

	# Aragorn: the lunge on a hero refunds half its cooldown; Parry blocks and counters
	_kit(h, "aragorn")
	var eh = enemy_hero()
	var eh_pos = eh.global_position
	eh.global_position = h.global_position + Vector3(0, 0, 2.0)
	fresh(eh)
	var err = HeroAbilities.cast(_match, h, "Q", eh.global_position, eh)
	var cd = h.cooldown_left("Q")
	check("Aragorn Q: a lunge on a hero refunds half the cooldown", err == "" and cd > 0.0 and cd < 7.0 * 0.6, "(%s %.2f)" % [err, cd])
	eh.global_position = eh_pos
	HeroAbilities.cast(_match, h, "W", null, null)
	var taken = hp_lost(h, func(): Combat.deal_damage(front, h, 60.0, Combat.PHYSICAL, Combat.BASIC, ["no_counter"]))
	check("Aragorn W: Parry blocks the hit and counters", taken == 0 and not h.bm.has_key("parry") and front.hp < front.hp_max, "(%d)" % taken)

	# Boromir: Last Stand cannot die
	_kit(h, "boromir")
	HeroAbilities.cast(_match, h, "R", null, null)
	Combat.deal_damage(front, h, 1.0e7, Combat.TRUE, Combat.SPELL, ["no_counter"])
	check("Boromir R: Last Stand leaves him at 1 hp, unstoppable", h.is_alive() and h.hp >= 1.0 and h.status.unstoppable, "(%.0f)" % h.hp)
	fresh(h)
	h.hp = h.hp_max

	# Théoden: the cleave hits in front only; Glory hastes allies and slows enemies
	_kit(h, "theoden")
	var behind = _troop_near(true, Vector3(-3, 0, 0))
	fresh(front)
	front.global_position = front_pos
	var hp_f = front.hp
	var hp_b = behind.hp
	err = HeroAbilities.cast(_match, h, "Q", front_pos, null)
	check("Théoden Q: the cleave hits what is in front, not behind", err == "" and front.hp < hp_f and behind.hp == hp_b, "(%s)" % err)
	var friend = _troop_near(false, Vector3(3, 0, 1))
	err = HeroAbilities.cast(_match, h, "E", front_pos, null)
	var sp = h.spell("E")
	if sp.zones.size() > 0:
		sp.zones[0]._physics_process(0.01)
	check("Théoden E: Glory slows enemies and hastes allies in it", err == "" and front.bm.has_key("glory_slow") and friend.bm.has_key("glory"), "(%s, %d zones)" % [err, sp.zones.size()])

	# Éomer: Death! knocks up a chain of enemies
	_kit(h, "eomer")
	fresh(front)
	var second = _troop_near(true, Vector3(4.5, 0, 0))
	err = HeroAbilities.cast(_match, h, "R", front_pos, front)
	check("Éomer R: the war cry knocks up the target and chains on", err == "" and front.status.airborne and second.status.airborne, "(%s %s %s %s)" % [err, front.status.airborne, second.status.airborne, front.bm.has_type(Buff.KNOCKUP)])

	# Éowyn: the execute deals double below 30% health
	_kit(h, "eowyn")
	fresh(second)
	var full = hp_lost(second, func(): HeroAbilities.cast(_match, h, "R", second.global_position, second))
	fresh(h)
	h.cooldowns.clear()
	h.mana = h.mana_max
	second.hp = second.hp_max * 0.2
	var low = hp_lost(second, func(): HeroAbilities.cast(_match, h, "R", second.global_position, second))
	check("Éowyn R: double damage below 30% health", full > 0 and abs(low - full * 2) <= 2, "(%d, %d)" % [full, low])

	# Gothmog: troops flee from the terror
	_kit(h, "gothmog")
	fresh(front)
	HeroAbilities.cast(_match, h, "E", null, null)
	check("Gothmog E: enemy troops nearby flee", front.status.feared)

	# Saruman: a seal his next spell detonates (refunding mana); the blast knocks back
	_kit(h, "saruman")
	fresh(front)
	front.global_position = front_pos
	err = HeroAbilities.cast(_match, h, "W", front_pos, front)
	var sealed = front.bm.has_key("seal")
	var mana_before = h.mana
	var hp0 = front.hp
	Combat.deal_damage(h, front, 1.0, Combat.MAGIC, Combat.SPELL, ["no_counter"])
	check("Saruman W: the seal holds until his spell detonates it, refunding mana", err == "" and sealed and not front.bm.has_key("seal") and h.mana > mana_before and hp0 - front.hp > 20, "(%s)" % err)
	h.cooldowns.clear()
	SpatialGrid._built_frame = -1
	var dist0 = front.global_position.distance_to(h.global_position)
	HeroAbilities.cast(_match, h, "E", null, null)
	check("Saruman E: the blast knocks enemies away", front.global_position.distance_to(h.global_position) > dist0 + 1.0, "(%.1f -> %.1f)" % [dist0, front.global_position.distance_to(h.global_position)])

	# Uglúk: unstoppable, and the cone leaves targets brittle
	_kit(h, "ugluk")
	fresh(front)
	front.global_position = front_pos
	HeroAbilities.cast(_match, h, "W", front_pos, null)
	check("Uglúk W: unstoppable, and the cone leaves its targets brittle", h.status.unstoppable and front.bm.has_key("brittle"))

	# Shelob: the web slows, then pulls once it has lasted 2s
	_kit(h, "shelob")
	fresh(front)
	HeroAbilities.cast(_match, h, "W", front_pos, null)
	var webbed = front.bm.has_key("web")
	advance(2.2, [front])
	check("Shelob W: the web slows, then charms after 2s", webbed and front.status.charmed, "(%s %s %s)" % [webbed, front.bm.has_key("web"), front.bm.has_type(Buff.CHARM)])

	# Faramir: the sword stance adds armour
	_kit(h, "faramir")
	var arm0 = h.stats.armour
	HeroAbilities.cast(_match, h, "Q", null, null)
	check("Faramir Q: switching to the sword adds armour", h.spell("Q").toggled and h.stats.armour > arm0 + 5.0, "(%.0f -> %.0f)" % [arm0, h.stats.armour])

	# Witch-king: the shriek lands after its windup and fears
	_kit(h, "witch_king")
	fresh(front)
	HeroAbilities.cast(_match, h, "R", null, null)
	var feared_early = front.status.feared
	advance(0.9)
	SpatialGrid._built_frame = -1
	h.spell("R").tick()
	check("Witch-king R: the shriek waits for its windup, then fears", not feared_early and front.status.feared)

	for u in [front, behind, second, friend]:
		u.global_position = hero().global_position + Vector3(40, 0, 40)
	h.hero_key = saved_key
	h.spells.clear()
	h.ranks = saved_ranks
	fresh(h)
	Passives.attach(h)
	h.cooldowns.clear()
	h.hp = h.hp_max


func _test_summons_and_combos():
	"""M6 part 3: summoned hordes carry their HeroKits.SUMMONS extras; two hordes merge into a combo."""
	var h = hero()
	SpatialGrid._built_frame = -1
	var a = {"count": 2, "duration": 30.0, "range": 8.0, "unit_class": "infantry", "summon_name": "Army of the Dead", "horde": "army_of_the_dead"}
	var before = get_tree().get_nodes_in_group("squadrons").size()
	HeroAbilities._summon(_match, h, a, h.global_position + Vector3(3, 0, 0))
	var squads = get_tree().get_nodes_in_group("squadrons")
	var ghosts = squads[squads.size() - 1].members
	var g = ghosts[0]
	check("summons: the Army of the Dead is a horde with its extras", squads.size() == before + 1 and g.bm.has_key("fear_on_hit") and g.bm.has_key("summon_army_of_the_dead"))
	var victim = _troop_near(true, Vector3(6, 0, 0))
	Combat.deal_damage(g, victim, 5.0, Combat.PHYSICAL, Combat.BASIC)
	check("summons: the ghosts' hits make troops flee", victim.status.feared)
	var r = {"count": 1, "duration": 30.0, "range": 8.0, "unit_class": "special", "summon_name": "Rangers of Ithilien", "horde": "ithilien_rangers"}
	HeroAbilities._summon(_match, h, r, h.global_position)
	squads = get_tree().get_nodes_in_group("squadrons")
	var ranger = squads[squads.size() - 1].members[0]
	var hidden_at_once = ranger.status.stealthed
	advance(1.3, [ranger])
	check("summons: rangers hide once they stand still", not hidden_at_once and ranger.status.stealthed)
	for sq in squads.slice(before):
		for m in sq.members:
			if is_instance_valid(m):
				m.summon_expires_at = GameData.now()

	# combo horde: infantry + archers of one faction
	var f = _me.faction
	var combo = HeroKits.combo_for(f, "infantry", "archer")
	var inf = []
	var arc = []
	for i in range(2):
		inf.append(_match.spawn_unit({"kind": "troop", "faction": f, "class": "infantry"}, h.global_position + Vector3(-4, 0, i), _me))
		arc.append(_match.spawn_unit({"kind": "troop", "faction": f, "class": "archer"}, h.global_position + Vector3(-5, 0, i), _me))
	var s_arc = _match.make_squadron(_me, "archer", arc, h.global_position)
	var s_inf = _match.make_squadron(_me, "infantry", inf, h.global_position)
	var hp0 = inf[0].hp_max
	var err = _match._cmd_squad_combo({"player": _me.slot_index, "squads": [s_arc.squad_id, s_inf.squad_id]})
	check("combo: infantry and archers merge into the faction's combo horde", err == "" and not combo.is_empty() and s_inf.combo == combo.get("name", "?") and s_inf.alive_members().size() == 4 and s_arc.is_queued_for_deletion(), "(%s %s)" % [err, s_inf.display_name])
	check("combo: the merged soldiers get the combo bonus", arc[0].bm.has_key("combo_horde") and inf[0].hp_max > hp0, "(%.0f -> %.0f)" % [hp0, inf[0].hp_max])
	var again = s_inf.combo_check(s_inf)
	check("combo: a combo horde cannot merge again", again != "")
	for u in inf + arc:
		u.global_position = h.global_position + Vector3(50, 0, -50)


# --- M7: items -----------------------------------------------------------------------------------
func _test_items():
	var h = fresh(hero())
	var p = h.player
	h.items.clear()
	h.last_buy = {}
	h.recompute_stats()
	p.add_resources({"gold": 6000})
	h.buy_item("elven_blade")
	h.buy_item("crit_shard")
	var g1 = p.treasury().supplies
	var err = h.buy_item("dunedain_edge")
	var paid = g1 - p.treasury().supplies
	check("items: an upgrade uses the owned parts and charges the difference", err == "" and h.item_keys() == ["dunedain_edge"] and paid == ItemData.price_for("dunedain_edge", ["elven_blade", "crit_shard"]), "(%s %s paid %d)" % [err, h.item_keys(), paid])
	err = h.undo_buy()
	var keys = h.item_keys()
	check("items: Undo refunds the upgrade and gives the parts back", err == "" and keys.size() == 2 and "elven_blade" in keys and "crit_shard" in keys and p.treasury().supplies == g1, "(%s %s)" % [err, keys])
	check("items: nothing left to undo after an Undo", h.undo_buy() != "")

	h.items.clear()
	for i in range(GameData.ITEM_SLOTS):
		h.items.append({"key": "vitality_gem", "ready_at": 0.0})
	check("items: six slots, and a seventh item is refused", GameData.ITEM_SLOTS == 6 and h.buy_item("lembas") != "")
	var hp_full = h.stats.max_hp
	h.recompute_stats()
	check("items: flat health stacks", h.stats.max_hp > hp_full + 6 * 90 - 1.0, "(%.0f)" % h.stats.max_hp)

	h.items.clear()
	h.recompute_stats()
	var speed0 = h.stats.move_speed
	for i in range(3):
		h.items.append({"key": "windrunner_boots", "ready_at": 0.0})
	h.recompute_stats()
	check("items: item move speed is capped at +30%", near(h.stats.move_speed, speed0 * ItemData.MOVE_SPEED_CAP, 0.05), "(%.2f -> %.2f)" % [speed0, h.stats.move_speed])

	h.items = [{"key": "morgul_fang", "ready_at": 0.0}]
	h.recompute_stats()
	var victim = _troop_near(true, Vector3(2, 0, 0))
	Combat.deal_damage(h, victim, 5.0, Combat.PHYSICAL, Combat.BASIC)
	check("items: Morgul Fang hits cut the target's healing", h.bm.has_key("item_on_hit") and victim.bm.has_type(Buff.GRIEVOUS))
	h.items.clear()
	h.recompute_stats()
	check("items: the on-hit effect goes when the item is sold", not h.bm.has_key("item_on_hit"))

	var sneak = _troop_near(true, Vector3(4, 0, 0))
	sneak.bm.add(StealthBuff.new(30.0), sneak)
	var hidden = sneak.status.stealthed and not sneak.status.revealed
	h.items = [{"key": "phial_galadriel", "ready_at": 0.0}]
	h.recompute_stats()
	err = h.use_item(0)
	check("items: the Phial reveals hidden enemies nearby", hidden and err == "" and sneak.status.revealed, "(%s)" % err)
	check("items: an active item then recharges", h.use_item(0).contains("recharging"))

	h.items = [{"key": "palantir_shard", "ready_at": 0.0}]
	var spot = h.global_position + Vector3(30, 0, 30)
	err = h.use_item(0, spot)
	var wards = get_tree().get_nodes_in_group("vision_wards")
	var ward_ok = wards.size() == 1 and wards[0].global_position.distance_to(Vector3(spot.x, 0, spot.z)) < 0.5 and wards[0].is_revealing()
	advance(6.0)
	check("items: the Palantir Shard sees a distant spot for a few seconds", err == "" and ward_ok and not wards[0].is_revealing(), "(%s %d)" % [err, wards.size()])

	h.items = [{"key": "lembas", "ready_at": 0.0}]
	h.hp = int(h.hp_max * 0.5)
	var hp_before = h.hp
	err = h.use_item(0)
	check("items: Lembas heals and is used up", err == "" and h.hp > hp_before and h.items.is_empty())
	h.recompute_stats()
	for u in [victim, sneak]:
		u.global_position = h.global_position + Vector3(50, 0, -50)


# --- M8: objectives and match flow -----------------------------------------------------------------
func _test_objectives():
	check("flow: respawn is 5 s, +1.5 s a minute after minute 2, capped at 35 s",
		near(ObjectiveData.respawn_time(1.0), 5.0) and near(ObjectiveData.respawn_time(10.0), 17.0) and near(ObjectiveData.respawn_time(40.0), 35.0))
	check("flow: recall takes 7 s", near(hero().RECALL_TIME, 7.0))
	var h = fresh(hero())
	var foe = enemy_hero()
	var mates = ally_heroes()
	var mate = mates[0] if not mates.is_empty() else null
	var chest = _me.treasury().supplies
	foe.last_credit = {"killer": h, "assists": [mate] if mate != null else [], "victim_dstreak": 2, "victim_streak": 3}
	Combat._reward_hero_kill(h, foe)
	var got = _me.treasury().supplies - chest
	var expect = 300 - 2 * 60 + ObjectiveData.SHUTDOWN_BONUS + (100 if mate != null else 0)
	check("flow: hero kill pays 300 less 60 per victim death, plus shutdown and assist gold", got == expect, "(%d vs %d)" % [got, expect])
	check("flow: a hero kill never pays less than 150", ObjectiveData.kill_gold(10) == 150)

	h = fresh(hero())
	ObjectiveBuffs.lair_buff(h, ObjectiveData.LAIRS.wargs)
	var t = _troop_near(true, Vector3(2, 0, 0))
	var lost = hp_lost(t, func(): Combat.deal_damage(h, t, 10.0, Combat.TRUE, Combat.BASIC, ["no_counter"]))
	check("lairs: Frost hits deal extra damage and slow", h.bm.has_key("lair_frost") and lost > 10 and t.bm.has_type(Buff.SLOW), "(%d)" % lost)
	var dmg0 = h.stats.attack_damage
	ObjectiveBuffs.team_buff(_match, _me, ObjectiveData.LAIRS.troll.team_buff)
	h.rebuild_stats()
	check("lairs: the troll gives the whole team +15% damage", near(h.stats.attack_damage, dmg0 * 1.15, 0.6) and (mate == null or mate.bm.has_key("obj_troll-slayer")), "(%.1f -> %.1f)" % [dmg0, h.stats.attack_damage])

	_match.boss.next_at = GameData.now()
	_match._boss_tick()
	var b = _match.boss.camp.members[0] if _match.boss.camp != null else null
	check("bosses: the Fell Beast wakes in the boss pit first", b != null and b.creature_key == "fell_beast" and b.global_position.distance_to(MapGen.boss_site()) < 1.0)
	if b != null:
		SpatialGrid._built_frame = -1
		Combat.deal_damage(h, b, 1000000.0, Combat.TRUE, Combat.SPELL, ["no_counter"])
		_match._boss_tick()
		check("bosses: slaying it buffs the team and the Mûmak comes 75 s later", not b.is_alive() and _match.boss.index == 1 and near(_match.boss.next_at - GameData.now(), ObjectiveData.BOSS_RESPAWN, 0.5) and h.bm.has_key("obj_wings_of_shadow") and _match.boss.camp == null)
		check("bosses: the chain goes Fell Beast, Mûmak, Balrog, then repeats the Balrog", ObjectiveData.boss_at(1).key == "mumak" and ObjectiveData.boss_at(2).key == "balrog" and ObjectiveData.boss_at(5).key == "balrog")
	_match.boss.next_at = INF
	_test_tower_order(h)
	_test_plots()
	_test_outposts(h)
	t.global_position = h.global_position + Vector3(50, 0, -50)
	fresh(h)


func _test_tower_order(h):
	var foe_p = enemy_hero().player
	var tc = foe_p.town_centers()[0]
	var inner = tc.bm.get_buff("tower_order").guards if tc.bm.has_key("tower_order") else []
	var inner_t = inner[0] if not inner.is_empty() else null
	var outer_t = inner_t.bm.get_buff("tower_order").guards[0] if inner_t != null and inner_t.bm.has_key("tower_order") else null
	check("towers: each city has three roads of outer and inner towers guarding the Town Center", inner.size() == 3 and outer_t != null and outer_t.get_meta("tower_tier", "") == "outer")
	if outer_t == null:
		return
	var lost_inner = hp_lost(inner_t, func(): spell(h, inner_t, 50.0))
	var lost_tc = hp_lost(tc, func(): spell(h, tc, 50.0))
	check("towers: an inner tower and the Town Center take no damage while the outer towers stand", lost_inner == 0 and lost_tc == 0, "(%d %d)" % [lost_inner, lost_tc])
	spell(h, outer_t, 1000000.0)
	lost_inner = hp_lost(inner_t, func(): spell(h, inner_t, 50.0))
	lost_tc = hp_lost(tc, func(): spell(h, tc, 50.0))
	check("towers: once a road's outer tower falls its inner tower can be hit, not yet the Town Center", not outer_t.is_alive() and lost_inner > 0 and lost_tc == 0, "(%d %d)" % [lost_inner, lost_tc])
	spell(h, inner_t, 1000000.0)
	lost_tc = hp_lost(tc, func(): spell(h, tc, 50.0))
	check("towers: with one road's inner tower down the Town Center can be hit", not inner_t.is_alive() and lost_tc > 0, "(%d)" % lost_tc)
	tc.hp = tc.hp_max


func _test_outposts(h):
	var ok_sites = true
	for st in _match.tower_state:
		var plot = MapGen.outpost_plot(st.site.pos)
		var d = plot.distance_to(st.site.pos * Vector3(1, 0, 1))
		if d < 4.0 or d > 14.0 or _match.placement_blocker("forward_barracks", plot) != "":
			ok_sites = false
			print("outpost plot off: ", st.site.name, " d=", d, " ", _match.placement_blocker("forward_barracks", plot))
	check("outposts: every forgotten tower has a clear outpost plot beside it", ok_sites)
	var foe_p = enemy_hero().player
	var site = _match.tower_state[0].site
	check("outposts: no outpost plots before a tower is held", _match.outpost_plots(_me).is_empty())
	var tower = _match.spawn_building(_me, "watchtower", site.pos, false)
	var plot = MapGen.outpost_plot(site.pos)
	check("outposts: holding a forgotten tower gives your team its plot, not the enemy", _match.outpost_plots(_me).size() == 1 and _match.outpost_plots(foe_p).is_empty())
	_me.add_resources({"wood": 2000, "stone": 2000, "gold": 2000})
	var err = _match._cmd_build({"player": _me.slot_index, "building": "well", "pos": _me.town_centers()[0].global_position})
	check("outposts: an outpost away from its plot is refused", "outpost" in err, "(%s)" % err)
	err = _match._cmd_build({"player": foe_p.slot_index, "building": "supply_camp", "pos": plot})
	check("outposts: the enemy can't build on your tower's plot", err != "", "(%s)" % err)
	err = _match._cmd_build({"player": _me.slot_index, "building": "supply_camp", "pos": plot + Vector3(1, 0, 1)})
	check("outposts: a click near the plot builds the outpost on it", err == "" and _match.plot_taken(plot), "(%s)" % err)
	for b in _me.buildings("supply_camp"):
		b.cancel_construction()
	var well = _match.spawn_building(_me, "well", plot, false)
	h.global_position = plot + Vector3(2, 0, 0)
	SpatialGrid._built_frame = -1
	h.hp = h.hp_max * 0.5
	var before = h.hp
	_match._wells_tick(1.0)
	check("outposts: a Healing Well heals your hero nearby", h.hp > before, "(%d -> %d)" % [before, h.hp])
	well.queue_free()
	tower.queue_free()
	h.hp = h.hp_max


func _test_plots():
	var plots = _match.city_plots(_me)
	var free = _match.free_plots(_me, "siege_works")
	check("plots: the city has fixed build plots, all clear at the start", plots.size() >= 12 and free.size() == plots.size(), "(%d of %d free)" % [free.size(), plots.size()])
	_me.add_resources({"gold": 5000})
	var tcp = _me.town_centers()[0].global_position
	var err = _match._cmd_build({"player": _me.slot_index, "building": "barracks", "pos": tcp})
	check("plots: a barracks away from any plot is refused", "plot" in err, "(%s)" % err)
	err = _match._cmd_build({"player": _me.slot_index, "building": "barracks", "pos": plots[0] + Vector3(1.5, 0, 1.0)})
	check("plots: a click near a free plot builds on it", err == "" and _match.plot_taken(plots[0]), "(%s)" % err)
	check("plots: a taken plot is no longer offered", not plots[0] in _match.free_plots(_me, "barracks"))
	for b in _me.buildings("barracks"):
		if not b.is_constructed():
			b.cancel_construction()
