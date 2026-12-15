class_name Passives
## M6: the 12 hero passives from HeroKits (plan Part D). Each is a permanent, hidden-from-cleanse
## buff on the hero (key "passive") built by make(); the Buff hooks do the work. Host only: Hero
## attaches it in _ready and again on respawn (death clears every buff).
## Numbers come from HeroKits.KITS[hero].passive, so balance lives in the table.

const KEY = "passive"


static func make(hero_key: String):
	var p = HeroKits.KITS.get(hero_key, {}).get("passive", {})
	var b = null
	match p.get("kind", ""):
		"new_side_hit":
			b = HeirOfIsildur.new()
		"nth_hit_stun":
			b = ShieldOfGondor.new()
		"takedown_rush":
			b = RangersEye.new()
		"stacking_hits":
			b = LordOfTheMark.new()
		"spell_flow":
			b = Marshal.new()
		"shroud":
			b = Dernhelm.new()
		"souls":
			b = Lieutenant.new()
		"mark_detonate":
			b = MorgulWound.new()
		"poison":
			b = Venom.new()
		"tempered":
			b = FightingUruk.new()
		"resonance":
			b = VoiceOfSaruman.new()
		"hunter":
			b = Hunter.new()
	if b != null:
		b.d = p
		b.title = p.get("name", "")
		b.tooltip = p.get("desc", "")
	return b


static func attach(hero):
	if hero.puppet or hero.bm.has_key(KEY):
		return
	var b = make(hero.hero_key)
	if b != null:
		hero.bm.add(b, hero)


static func on_unit_died(unit):
	"""Gothmog's souls: every unit that dies near a hero with the souls passive feeds it."""
	if unit == null or not unit.is_inside_tree():
		return
	for h in unit.get_tree().get_nodes_in_group("heroes"):
		if h == unit or not h.is_alive() or h.puppet:
			continue
		var p = h.bm.get_buff(KEY)
		if p != null and p is Lieutenant:
			p.feed(unit)


static func _behind(attacker, target) -> bool:
	"""Attacker stands in the half-space behind the target's facing (-Z forward)."""
	var fwd = -target.global_transform.basis.z
	var to_attacker = attacker.global_position - target.global_position
	fwd.y = 0.0
	to_attacker.y = 0.0
	if fwd.length() < 0.01 or to_attacker.length() < 0.01:
		return false
	return fwd.normalized().dot(to_attacker.normalized()) < -0.3


# --- base --------------------------------------------------------------------------------------
class Passive extends Buff:
	var d = {}

	func _init():
		key = Passives.KEY
		duration = 0.0
		persists_through_death = true
		non_dispellable = true
		stacks_exclusive = false
		add_type = Buff.AddType.REPLACE_EXISTING

	func now() -> float:
		return GameData.now()


# Aragorn: hitting a hero from a side not used in the last 4s: bonus true damage and a heal
class HeirOfIsildur extends Passive:
	var sides = {}  # target instance id -> {side: time}

	func on_damage_dealt(ctx):
		if ctx.kind != Combat.BASIC or ctx.target == null or ctx.target.unit_kind != "hero":
			return
		var rel = host.global_position - ctx.target.global_position
		var side = int(posmod(int(round(atan2(rel.x, rel.z) / (PI / 2.0))), 4))
		var tid = ctx.target.get_instance_id()
		var seen = sides.get(tid, {})
		var fresh_side = now() - seen.get(side, -100.0) > d.get("window", 4.0)
		seen[side] = now()
		sides[tid] = seen
		if fresh_side:
			Combat.deal_damage(host, ctx.target, d.get("true_damage", 30), Combat.TRUE, Combat.SPELL, ["no_counter", "passive"])
			Combat.heal(host, host, d.get("heal", 25))


# Boromir: every 4th allied hit on a marked target stuns it; blocks the first hit every 8s
class ShieldOfGondor extends Passive:
	var _next_block = 0.0

	func on_hit(ctx):
		var t = ctx.target
		if t == null or not is_instance_valid(t) or not t.is_alive() or t.unit_kind == "building":
			return
		if t.bm.has_key("concussion_immune"):
			return
		var mine = t.bm.get_buff("concussion", host)
		if mine != null:
			mine.count_hit()
			return
		if t.bm.has_key("concussion"):
			return
		var m = ConcussionMark.new()
		m.hits_needed = int(d.get("hits", 4))
		m.stun = d.get("stun", 1.25)
		m.immune = d.get("immune", 7.0)
		t.bm.add(m, host)
		m.count_hit()  # Boromir's own hit is the first

	func on_before_damage_taken(ctx):
		if now() < _next_block or ctx.src == null or ctx.kind != Combat.BASIC:
			return
		_next_block = now() + d.get("block_every", 8.0)
		ctx.cancelled = true


class ConcussionMark extends Buff:
	var hits_needed = 4
	var hits = 0
	var stun = 1.25
	var immune = 7.0

	func _init():
		key = "concussion"
		type = Buff.MARK
		negative = true
		duration = 4.0
		add_type = Buff.AddType.REPLACE_EXISTING

	func count_hit():
		hits += 1
		if hits >= hits_needed and host != null and is_instance_valid(host):
			var h = host
			var s = source
			remove()
			h.bm.add(StunBuff.new(stun), s)
			var imm = StatModBuff.new("concussion_immune", immune)
			imm.hidden = true
			h.bm.add(imm, s)

	func on_before_damage_taken(ctx):
		if ctx.src == null or source == null or not is_instance_valid(source) or ctx.src == source:
			return  # Boromir's own hits are counted by his passive's on_hit path
		if Teams.is_ally(ctx.src.player, source.player):
			count_hit()


# Faramir: after a hero takedown, a burst of speed and attack speed
class RangersEye extends Passive:
	func on_kill(victim, _ctx):
		if victim != null and victim.unit_kind == "hero":
			host.bm.add(HasteBuff.new(d.get("speed_mult", 1.4) - 1.0, d.get("duration", 6.0),
				d.get("attack_speed_mult", 1.5) - 1.0, "rangers_eye"), host)


# Théoden: consecutive basic attacks on one target stack bonus damage
class LordOfTheMark extends Passive:
	var n_stacks = 0
	var last_target = null
	var last_at = -100.0

	func on_damage_dealt(ctx):
		if ctx.kind != Combat.BASIC:
			return
		if ctx.target != last_target or now() - last_at > d.get("reset", 3.0):
			n_stacks = 0
		last_target = ctx.target
		last_at = now()
		ctx.amount += d.get("per_stack", 6) * n_stacks
		n_stacks = mini(n_stacks + 1, int(d.get("max_stacks", 4)))


# Éomer: after any ability, the next 2 basic attacks are 40% faster
class Marshal extends Passive:
	var charges = 0

	func on_cast(_ability_key):
		charges = int(d.get("attacks", 2))
		host.bm.add(StatModBuff.new("marshal_flow", 4.0).best_mult("attack_speed", d.get("attack_speed_mult", 1.4)), host)

	func on_hit(_ctx):
		if charges <= 0:
			return
		charges -= 1
		if charges == 0:
			host.bm.remove_by_key("marshal_flow")


# Éowyn: stealthed after 4s out of combat unless enemies are close; attacks from behind deal more
class Dernhelm extends Passive:
	var last_combat = 0.0

	func _init():
		super()
		tick_rate = 0.5

	func on_tick(_dt):
		if host == null or not host.is_alive() or host.bm.has_key("stealth"):
			return
		if now() - last_combat < d.get("delay", 4.0):
			return
		var r = d.get("blocked_radius", 5.0)
		for u in host.get_tree().get_nodes_in_group("units"):
			if u.is_alive() and u.unit_kind != "building" and Teams.is_enemy(u.player, host.player) \
					and u.global_position.distance_to(host.global_position) <= r:
				return
		host.bm.add(StealthBuff.new(30.0), host)

	func on_damage_dealt(ctx):
		last_combat = now()
		if ctx.kind == Combat.BASIC and ctx.target != null and Passives._behind(host, ctx.target):
			ctx.amount *= d.get("behind_mult", 1.1)

	func on_before_damage_taken(_ctx):
		last_combat = now()
		host.bm.remove_by_key("stealth")


# Gothmog: souls from every unit dying nearby: +armour and +damage per stack
class Lieutenant extends Passive:
	var souls = 0

	func feed(unit):
		if unit.global_position.distance_to(host.global_position) > d.get("radius", 15.0):
			return
		if souls >= int(d.get("max_stacks", 60)):
			return
		souls += 1
		value = souls
		host.rebuild_stats()

	func on_update_stats(s):
		s.add_flat(Stats.S.ARMOUR, Stats.points_from_fraction(d.get("armor_per", 0.005)) * souls)
		s.add_flat(Stats.S.ATTACK_DAMAGE, d.get("damage_per", 0.2) * souls)


# Witch-king: hits mark; the next hit detonates for magic damage and grievous wounds.
# Survives a lethal blow once per 90s, except against Éowyn.
class MorgulWound extends Passive:
	var _cheat_ready = 0.0

	func on_hit(ctx):
		var t = ctx.target
		if t == null or not is_instance_valid(t) or not t.is_alive():
			return
		var m = t.bm.get_buff("morgul_mark", host)
		if m != null:
			m.remove()
			Passives.detonate(host, t, d)
		else:
			var mk = MarkBuff.new(0.0, 4.0)
			mk.key = "morgul_mark"
			t.bm.add(mk, host)

	func on_before_damage_taken(ctx):
		if now() < _cheat_ready or ctx.amount < host.hp:
			return
		if ctx.src != null and ctx.src.unit_kind == "hero" and ctx.src.hero_key in d.get("cheat_death_not", []):
			return
		_cheat_ready = now() + d.get("cheat_death_every", 90.0)
		ctx.amount = maxf(0.0, host.hp - 1.0)


# Shelob: basic attacks poison; she regenerates while hidden
class Venom extends Passive:
	func _init():
		super()
		tick_rate = 1.0

	func on_hit(ctx):
		var t = ctx.target
		if t != null and is_instance_valid(t) and t.is_alive() and t.unit_kind != "building":
			var dot = DotBuff.new(d.get("dps", 8), d.get("duration", 3.0), 1.0, Combat.MAGIC)
			dot.key = "venom"
			t.bm.add(dot, host)

	func on_tick(_dt):
		if host != null and host.is_alive() and host.status.stealthed:
			Combat.heal(host, host, host.stats.max_hp * d.get("stealth_regen", 0.02))


# Uglúk: +armour and magic resist; attacks faster below half health
class FightingUruk extends Passive:
	func _init():
		super()
		tick_rate = 0.5

	func on_update_stats(s):
		s.add_flat(Stats.S.ARMOUR, Stats.points_from_fraction(d.get("armor_add", 0.2)))
		s.add_flat(Stats.S.MAGIC_RESIST, d.get("mr_add", 20))
		if host != null and host.hp < host.stats.max_hp * d.get("low_hp", 0.5):
			s.add_mult(Stats.S.ATTACK_SPEED, d.get("low_hp_attack_speed", 1.3))

	func on_tick(_dt):
		var low = host.hp < host.stats.max_hp * d.get("low_hp", 0.5)
		if low != (value > 0.0):
			value = 1.0 if low else 0.0
			host.rebuild_stats()


# Saruman: spell hits grant attack speed and cut his other cooldowns by 1s (once per cast)
class VoiceOfSaruman extends Passive:
	var last_cast = ""
	var refunded = false
	var n_stacks = 0
	var last_at = -100.0

	func on_cast(ability_key):
		last_cast = ability_key
		refunded = false

	func on_damage_dealt(ctx):
		if ctx.kind != Combat.SPELL or ctx.tags.has("passive"):
			return
		if now() - last_at > 4.0:
			n_stacks = 0
		last_at = now()
		n_stacks = mini(n_stacks + 1, int(d.get("max_stacks", 4)))
		host.bm.add(StatModBuff.new("voice_resonance", 4.0).best_mult("attack_speed", 1.0 + d.get("attack_speed_per", 0.08) * n_stacks), host)
		if not refunded:
			refunded = true
			Passives.cut_cooldowns(host, d.get("cdr", 1.0), last_cast)


# Lurtz: more damage against slowed or rooted targets; attack speed stacks on hit
class Hunter extends Passive:
	var n_stacks = 0
	var last_at = -100.0

	func on_damage_dealt(ctx):
		if ctx.target != null and ctx.target.bm.has_type(Buff.SLOW | Buff.ROOT | Buff.STUN):
			ctx.amount *= d.get("vs_impaired", 1.15)

	func on_hit(_ctx):
		if now() - last_at > 4.0:
			n_stacks = 0
		last_at = now()
		n_stacks = mini(n_stacks + 1, int(d.get("max_stacks", 5)))
		host.bm.add(StatModBuff.new("hunter_stacks", 4.0).best_mult("attack_speed", 1.0 + d.get("attack_speed_per", 0.06) * n_stacks), host)


static func detonate(hero, target, d: Dictionary):
	Combat.deal_damage(hero, target, d.get("damage", 40), Combat.MAGIC, Combat.SPELL, ["no_counter", "passive"])
	if target.is_alive():
		target.bm.add(GrievousWoundsBuff.new(d.get("grievous", 0.5), d.get("grievous_time", 3.0)), hero)


static func cut_cooldowns(hero, seconds: float, except_key = ""):
	for k in hero.cooldowns:
		if k != except_key and hero.cooldowns[k] > GameData.now():
			hero.cooldowns[k] = maxf(GameData.now(), hero.cooldowns[k] - seconds)
