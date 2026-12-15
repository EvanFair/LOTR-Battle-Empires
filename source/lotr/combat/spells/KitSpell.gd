extends "res://source/lotr/combat/Spell.gd"
## M6: the v4 hero kits (data/HeroKits.gd). One script for every new ability kind; effect() picks
## the behaviour from the kind. Hits are worked out at cast time (a dash's tween only moves the
## hero), so every kind is deterministic and testable in one frame. Zones (fields, traps, cages,
## trails) are KitSpell.Zone nodes under the match that tick on their own.

const AIM = {
	"lunge": "unit", "combo_strike": "unit", "chain_knockup": "unit", "execute": "unit",
	"execute_retreat": "unit", "seal": "unit",
	"parry": "self", "horn": "self", "undying": "self", "weapon_toggle": "self", "terror": "self",
	"telegraph_nova": "self", "team_charge": "self", "knockback_blast": "self", "cage": "self",
	"heal_zone": "point", "field": "point", "leap_zone": "point", "arc_missile": "point",
	"curse": "point", "ally_leap": "point",
	"double_strike": "line", "mark_shot": "line", "trap_line": "line", "cleave": "line",
	"mark_dash": "line", "charge": "line", "cone": "line", "spike_volley": "line",
	"stealth_dash": "line", "fault_line": "line", "cone_brittle": "line", "collision_charge": "line",
	"knockup_line": "line", "hook": "line", "wave": "line", "blink_shot": "line",
}
const TRAP_LIFE = 20.0
const BLINK_SHOT_REACH = 9.0

var _refund = 0.0  # fraction of the cooldown given back (Aragorn's lunge on a hero)
var _marked = null  # Éomer's spear target, Gothmog's hooked enemy (for the recast)
var zones = []  # live zones (tests step them by hand)


# --- targeting ------------------------------------------------------------------------------------
func validate(_match_node, d, target_pos, target_unit) -> String:
	match AIM.get(d.kind, "point"):
		"unit":
			if d.kind == "mark_dash" or d.kind == "hook":
				return ""
			return HeroAbilities._enemy_target(hero, target_unit, d.get("range", 2.5) + 0.8)
		"line", "point":
			return "Pick a point" if target_pos == null and d.kind != "cleave" else ""
	return ""


func _tree():
	return hero.get_tree()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _dir(target_pos) -> Vector3:
	var dir = Vector3.ZERO
	if target_pos != null:
		dir = _flat(target_pos - hero.global_position)
	if dir.length() < 0.1:
		dir = _flat(-hero.global_transform.basis.z)
	return dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)


func _enemies(pos: Vector3, r: float) -> Array:
	return Combat.enemies_in_radius(hero, pos, r, _tree())


func _radius_of(u) -> float:
	var r = u.get("radius")
	return r if r != null else 0.4


func _in_segment(a: Vector3, b: Vector3, width: float) -> Array:
	var out = []
	var mid = (a + b) * 0.5
	var reach = a.distance_to(b) * 0.5 + width + 1.0
	for e in _enemies(mid, reach):
		var p = Vector2(e.global_position.x, e.global_position.z)
		var c = Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if p.distance_to(c) <= width * 0.5 + _radius_of(e):
			out.append(e)
	return out


func _in_cone(dir: Vector3, reach: float, arc: float) -> Array:
	var out = []
	var half = deg_to_rad(arc) * 0.5
	for e in _enemies(hero.global_position, reach + 0.5):
		var to = _flat(e.global_position - hero.global_position)
		if to.length() < 1.0 or absf(dir.angle_to(to)) <= half:
			out.append(e)
	return out


func _hit(target, d: Dictionary, mult = 1.0, extra = {}):
	"""HeroAbilities.hit with the kit's keys: "duration" is how long slows and weakens last."""
	var a = {"kind": d.kind, "damage": d.get("damage", 0.0), "damage_type": d.get("damage_type", "physical"),
		"hero_bonus": d.get("hero_bonus", 1.0)}
	for k in ["stun", "root", "slow", "weaken"]:
		if d.has(k):
			a[k] = d[k]
	a["slow_time"] = d.get("slow_time", d.get("duration", 2.0))
	if d.has("missing_hp"):
		a["missing_hp_bonus"] = d.missing_hp
	for k in extra:
		a[k] = extra[k]
	HeroAbilities.hit(hero, target, a, mult)


func _closest(units: Array, pos: Vector3):
	var best = null
	var best_d = INF
	for u in units:
		var dd = u.global_position.distance_to(pos)
		if dd < best_d:
			best_d = dd
			best = u
	return best


func _shove(u, dir: Vector3, dist: float) -> bool:
	"""Knock a unit back along dir. Returns true when a wall or a building stopped it."""
	if u == null or not is_instance_valid(u) or not u.is_alive() or u.status.unstoppable or u.unit_kind == "building":
		return false
	var want = u.global_position + dir * dist
	var dest = want
	var blocked = false
	var movement = hero.find_child("Movement")
	if movement != null:
		dest = NavigationServer3D.map_get_closest_point(movement.get_navigation_map(), want)
		if _flat(dest - want).length() > 0.4:
			blocked = true
	for b in _tree().get_nodes_in_group("units"):
		if b.unit_kind == "building" and b.is_alive() and _flat(b.global_position - want).length() < b.stats_size() * 0.5 + 0.6:
			blocked = true
			dest = b.global_position - dir * (b.stats_size() * 0.5 + 0.8)
			break
	dest.y = u.global_position.y
	u.global_position = dest
	u.bm.add(KnockupBuff.new(0.25), hero)
	return blocked


# --- casting --------------------------------------------------------------------------------------
func effect(match_node, d, target_pos, target_unit) -> String:
	_refund = 0.0
	match d.kind:
		"lunge":
			return _lunge(match_node, d, target_unit)
		"parry":
			hero.bm.add(ParryBuff.new(d), hero)
			match_node.fx("nova", hero.global_position, hero.global_position + Vector3(1.0, 0, 0))
			return ""
		"double_strike":
			return _double_strike(match_node, d, target_pos)
		"horn":
			return _horn(match_node, d)
		"ally_leap":
			return _ally_leap(match_node, d, target_pos)
		"undying":
			hero.bm.add(UnstoppableBuff.new(d.duration), hero)
			hero.bm.add(UndyingBuff.new(d.duration), hero)
			return ""
		"mark_shot":
			return _shot(match_node, d, target_pos, "_mark_shot_hit")
		"trap_line":
			return _trap_line(match_node, d, target_pos)
		"cleave", "cone":
			return _cone(match_node, d, target_pos)
		"heal_zone":
			return _heal_zone(match_node, d, target_pos)
		"field":
			var point = HeroAbilities._clamp_point(hero, target_pos, d.range)
			_zone(match_node, "field", d, point, d.radius, d.duration, 0.5)
			match_node.fx("nova", point, point + Vector3(d.radius, 0, 0))
			return ""
		"team_charge":
			return _team_charge(match_node, d, target_pos)
		"mark_dash":
			return _mark_dash(match_node, d, target_pos)
		"charge":
			return _charge(match_node, d, target_pos)
		"chain_knockup":
			return _chain(match_node, d, target_unit)
		"combo_strike":
			HeroAbilities._strike(match_node, hero, {"range": d.range}, target_unit)
			_hit(target_unit, d)
			if is_instance_valid(target_unit) and target_unit.is_alive():
				target_unit.bm.add(MarkBuff.new(0.1, 4.0), hero)
			return ""
		"execute":
			return _execute(match_node, d, target_unit)
		"execute_retreat":
			return _execute_retreat(match_node, d, target_unit)
		"leap_zone":
			var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance, 0.35)
			if dest is String:
				return dest
			_zone(match_node, "slow_zone", d, dest, d.radius, d.duration, 0.5)
			match_node.fx("nova", dest, dest + Vector3(d.radius, 0, 0))
			return ""
		"telegraph_nova":
			return _shriek(match_node, d)
		"spike_volley":
			return _volley(match_node, d, target_pos)
		"curse":
			return _curse(match_node, d, target_pos)
		"stealth_dash":
			var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance)
			if dest is String:
				return dest
			hero.bm.add(AmbushStealth.new(d.stealth, d.damage), hero)
			return ""
		"fault_line":
			var dir = _dir(target_pos)
			var a = hero.global_position
			var b = a + dir * d.range
			match_node.fx("skillshot", a, b)
			for e in _in_segment(a, b, d.width):
				_hit(e, d)
			return ""
		"cone_brittle":
			hero.bm.add(UnstoppableBuff.new(d.unstoppable), hero)
			for e in _in_cone(_dir(target_pos), d.range, d.arc):
				_hit(e, d)
				if e.is_alive():
					e.bm.add(BrittleBuff.new(d.brittle, 3.0), hero)
			match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.range, 0, 0))
			return ""
		"collision_charge":
			return _collision_charge(match_node, d, target_pos)
		"knockup_line":
			return _knockup_line(match_node, d, target_pos)
		"hook":
			return _hook(match_node, d, target_pos)
		"arc_missile":
			var a = d.duplicate()
			a["delay"] = d.get("telegraph", 0.6)
			a["fx"] = "nova"
			return HeroAbilities._ground_aoe(match_node, hero, a, target_pos)
		"seal":
			target_unit.bm.add(SealBuff.new(d), hero)
			match_node.fx("arrow", hero.global_position, target_unit.global_position)
			return ""
		"knockback_blast":
			match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.radius, 0, 0))
			for e in _enemies(hero.global_position, d.radius):
				_hit(e, d)
				_shove(e, _dir(e.global_position), d.knockback)
			return ""
		"wave":
			return _wave(match_node, d, target_pos)
		"blink_shot":
			return _blink_shot(match_node, d, target_pos)
		"terror":
			for e in _enemies(hero.global_position, d.radius):
				if e.unit_kind == "troop":
					e.bm.add(FearBuff.new(d.troop_flee), hero)
				elif e.unit_kind == "hero":
					e.bm.add(SlowBuff.new(1.0 - d.hero_slow, d.duration), hero)
			match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.radius, 0, 0))
			return ""
		"cage":
			for e in _enemies(hero.global_position, d.radius):
				_hit(e, d)
			_zone(match_node, "cage", d, hero.global_position, d.radius, d.duration, 0.25)
			match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.radius, 0, 0))
			return ""
	return "Unknown ability"


func on_toggle(match_node, d, on: bool):
	"""Faramir: on = sword (more armour); off = bow (his normal long range)."""
	hero.bm.remove_by_key("faramir_stance")
	if on:
		var stance = StatModBuff.new("faramir_stance", 0.0).best_flat("armour", Stats.points_from_fraction(d.get("sword_armor_add", 0.15)))
		stance.persists_through_death = true
		stance.title = "Sword"
		hero.bm.add(stance, hero)
	hero.rebuild_stats()
	match_node.fx("cast", hero.global_position, hero.global_position)


func _start_cooldown(d):
	super(d)
	if _refund > 0.0 and hero.cooldowns.get(key, 0.0) > GameData.now():
		var left = hero.cooldowns[key] - GameData.now()
		hero.cooldowns[key] = GameData.now() + left * (1.0 - _refund)
	_refund = 0.0


# --- the kinds ------------------------------------------------------------------------------------
func _lunge(match_node, d, target):
	var mult = d.get("stealth_mult", 1.0) if hero.status.stealthed else 1.0
	var to = _flat(target.global_position - hero.global_position)
	if to.length() > 1.4:
		HeroAbilities._move_hero_to(hero, target.global_position - to.normalized() * 1.0, d.range + 1.0)
	match_node.fx("hit", hero.global_position, target.global_position)
	var was_hero = target.unit_kind == "hero"
	_hit(target, d, mult)
	if was_hero and d.has("hero_refund"):
		_refund = d.hero_refund
	return ""


func _double_strike(match_node, d, target_pos):
	var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance)
	if dest is String:
		return dest
	var target = _closest(_enemies(dest, 2.5), dest)
	if target != null:
		match_node.fx("hit", dest, target.global_position)
		_hit(target, d)
		_hit(target, d, 1.0, {"slow": 1.0})  # the second strike: damage only
	return ""


func _horn(match_node, d):
	match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.radius, 0, 0))
	for u in _tree().get_nodes_in_group("units"):
		if u.unit_kind != "troop" or not u.is_alive() or u.global_position.distance_to(hero.global_position) > d.radius:
			continue
		if Teams.is_ally(u.player, hero.player):
			var b = StatModBuff.new("horn_of_gondor", d.duration).best_flat("armour", Stats.points_from_fraction(d.ally_armor_add))
			u.bm.add(b, hero)
		elif hero.is_enemy_of(u):
			u.bm.add(FearBuff.new(d.troop_flee), hero)
	return ""


func _ally_leap(match_node, d, target_pos):
	var point = HeroAbilities._clamp_point(hero, target_pos, d.range + 1.0)
	var best = null
	var best_d = 3.0
	for u in _tree().get_nodes_in_group("units"):
		if u == hero or not u.is_alive() or u.unit_kind not in ["hero", "troop"] or not Teams.is_ally(u.player, hero.player):
			continue
		var dd = _flat(u.global_position - point).length()
		if dd < best_d and u.global_position.distance_to(hero.global_position) <= d.range + 1.5:
			best_d = dd
			best = u
	if best == null:
		return "Pick an allied hero or squad"
	var to = _flat(best.global_position - hero.global_position)
	if to.length() > 1.5:
		var dest = HeroAbilities._move_hero_to(hero, best.global_position - to.normalized() * 1.0, d.range + 1.5, 0.35)
		if dest is String:
			return dest
	Combat.shield(hero, best, float(d.shield), d.duration, "shield_leap")
	best.bm.add(StatModBuff.new("shield_leap_armour", d.duration).best_flat("armour", Stats.points_from_fraction(d.armor_add)), hero)
	match_node.fx("nova", best.global_position, best.global_position + Vector3(1.5, 0, 0))
	return ""


func _shot(match_node, d, target_pos, method: String, pierce = false):
	var dir = _dir(target_pos)
	var start = hero.global_position
	hero._face(start + dir)
	match_node.fx("skillshot", start, start + dir * d.range)
	Missile.line(hero, start, dir, d.range, d.get("width", 0.6), pierce, Callable(self, method).bind(match_node, d))
	return ""


func _mark_shot_hit(target, match_node, d):
	if not is_instance_valid(hero):
		return
	match_node.fx("hit", target.global_position, target.global_position)
	_hit(target, d)
	if target.is_alive():
		target.bm.add(ArcherMark.new(d.archer_bonus, d.duration), hero)
	return ""


func _trap_line(match_node, d, target_pos):
	var dir = _dir(target_pos)
	for i in range(int(d.count)):
		var at = hero.global_position + dir * (2.0 + d.spacing * i)
		var z = _zone(match_node, "trap", d, at, 0.9, TRAP_LIFE, 0.1)
		z.armed_at = GameData.now() + d.get("arm", 0.6)
		match_node.fx("telegraph", at, Vector3(0.9, d.get("arm", 0.6), 0.0))
	return ""


func _cone(match_node, d, target_pos):
	var dir = _dir(target_pos)
	hero._face(hero.global_position + dir)
	var reach = d.get("range", d.get("radius", 3.0))
	for e in _in_cone(dir, reach, d.get("arc", 90.0)):
		_hit(e, d)
	match_node.fx("nova", hero.global_position, hero.global_position + Vector3(reach, 0, 0))
	return ""


func _heal_zone(match_node, d, target_pos):
	var point = HeroAbilities._clamp_point(hero, target_pos, d.range)
	match_node.fx("nova", point, point + Vector3(d.radius, 0, 0))
	for u in _tree().get_nodes_in_group("units"):
		if not u.is_alive() or u.unit_kind not in ["hero", "troop"] or not Teams.is_ally(u.player, hero.player):
			continue
		if _flat(u.global_position - point).length() <= d.radius:
			Combat.heal(hero, u, float(d.heal))
			if d.has("shield"):
				Combat.shield(hero, u, float(d.shield), d.duration, "arise_riders")
	return ""


func _team_charge(match_node, d, _target_pos):
	for h in _tree().get_nodes_in_group("heroes"):
		if not h.is_alive() or not Teams.is_ally(h.player, hero.player):
			continue
		h.bm.add(HasteBuff.new(d.haste - 1.0, d.duration, 0.0, "ride_of_the_rohirrim"), hero)
		if d.get("cleanse", false):
			h.bm.cleanse(Buff.CC_MASK)
	if d.has("horde"):
		_summon_horde(match_node, d, hero.global_position + _dir(null) * 12.0)
	match_node.fx("nova", hero.global_position, hero.global_position + Vector3(6.0, 0, 0))
	return ""


func _summon_horde(match_node, d, where):
	var s = HeroKits.SUMMONS.get(d.horde, {})
	var a = {"count": int(d.get("count", 5)), "range": 30.0, "duration": d.get("duration", 10.0),
		"unit_class": s.get("class", "infantry"), "summon_name": s.get("name", d.name), "horde": d.horde}
	return HeroAbilities._summon(match_node, hero, a, where)


func _mark_dash(match_node, d, target_pos):
	if recast_index == 0:
		_marked = null
		_shot(match_node, d, target_pos, "_spear_hit")
		return ""
	if _marked == null or not is_instance_valid(_marked) or not _marked.is_alive() or not _marked.bm.has_key("spear_mark"):
		return "No marked target"
	var t = _marked
	var to = _flat(t.global_position - hero.global_position)
	var dest = HeroAbilities._move_hero_to(hero, t.global_position - to.normalized() * 1.0, d.range + 2.0)
	if dest is String:
		return dest
	match_node.fx("hit", hero.global_position, t.global_position)
	_hit(t, d)
	if is_instance_valid(t):
		t.bm.remove_by_key("spear_mark")
	_marked = null
	return ""


func _spear_hit(target, match_node, d):
	if not is_instance_valid(hero):
		return
	match_node.fx("hit", target.global_position, target.global_position)
	_hit(target, d)
	if target.is_alive():
		var m = MarkBuff.new(0.0, Spell.RECAST_WINDOW)
		m.key = "spear_mark"
		target.bm.add(m, hero)
		_marked = target


func _charge(match_node, d, target_pos):
	var start = hero.global_position
	var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance, 0.3)
	if dest is String:
		return dest
	var dir = _dir(dest)
	for e in _in_segment(start, dest, 1.6):
		_hit(e, d)
		_shove(e, dir, d.get("knockback", 0.0))
	if d.has("trail_damage"):
		var z = _zone(match_node, "trail", d, start, 0.8, d.get("trail_time", 3.0), 0.5)
		z.end_point = dest
	return ""


func _chain(match_node, d, target):
	var hit_ids = {}
	var current = target
	var count = 0
	while current != null and count < int(d.get("chain_max", 1)):
		hit_ids[current.get_instance_id()] = true
		match_node.fx("hit", hero.global_position if count == 0 else current.global_position, current.global_position)
		_hit(current, d)
		if is_instance_valid(current) and current.is_alive():
			current.bm.add(KnockupBuff.new(d.knockup), hero)
		count += 1
		var from = current.global_position
		var nxt = null
		var best = INF
		for e in _enemies(from, d.get("chain_radius", 4.0)):
			if hit_ids.has(e.get_instance_id()):
				continue
			var dd = e.global_position.distance_to(from)
			if dd < best:
				best = dd
				nxt = e
		current = nxt
	return ""


func _execute(match_node, d, target):
	var mult = 1.0
	var extra = {}
	if target.hp < target.hp_max * d.get("low_hp", 0.0):
		mult = d.get("low_hp_mult", 1.0)
	var vs = d.get("vs", {})
	if target.unit_kind == "hero" and vs.has(target.get("hero_key")):
		var special = vs[target.hero_key]
		mult *= special.get("mult", 1.0)
		if special.get("true_damage", false):
			extra["damage_type"] = "true"
	match_node.fx("hit", hero.global_position, target.global_position)
	if extra.has("damage_type"):
		Combat.deal_damage(hero, target, d.damage * mult, Combat.TRUE, Combat.SPELL, ["no_counter"])
	else:
		_hit(target, d, mult)
	if d.has("untargetable"):
		hero.bm.add(UntargetableBuff.new(d.untargetable), hero)
	return ""


func _execute_retreat(match_node, d, target):
	match_node.fx("hit", hero.global_position, target.global_position)
	if target.hp < target.hp_max * d.get("low_hp", 0.0):
		Combat.deal_damage(hero, target, maxf(d.damage, target.hp + 1.0), Combat.TRUE, Combat.SPELL, ["no_counter"])
	else:
		_hit(target, d)
	if not target.is_alive() and d.has("kill_heal"):
		Combat.heal(hero, hero, hero.hp_max * d.kill_heal)
	var away = _flat(hero.global_position - target.global_position)
	if away.length() < 0.1:
		away = -_dir(null)
	HeroAbilities._move_hero_to(hero, hero.global_position + away.normalized() * d.retreat, d.retreat, 0.3)
	return ""


func _shriek(match_node, d):
	match_node.fx("nova", hero.global_position, hero.global_position + Vector3(d.radius, 0, 0))
	var passive = HeroKits.kit(hero.hero_key).get("passive", {})
	for e in _enemies(hero.global_position, d.radius):
		if d.get("detonates_marks", false) and e.bm.has_key("morgul_mark"):
			e.bm.remove_by_key("morgul_mark")
			Passives.detonate(hero, e, passive)
		_hit(e, d, 1.0, {"damage_type": "magic"})
		if e.is_alive() and d.has("fear"):
			e.bm.add(FearBuff.new(d.fear), hero)
	return ""


func _volley(match_node, d, target_pos):
	var dir = _dir(target_pos)
	var n = int(d.get("count", 3))
	var spread = deg_to_rad(d.get("spread", 20.0))
	for i in range(n):
		var off = 0.0 if n <= 1 else lerpf(-spread * 0.5, spread * 0.5, float(i) / (n - 1))
		var di = dir.rotated(Vector3.UP, off)
		match_node.fx("skillshot", hero.global_position, hero.global_position + di * d.range)
		Missile.line(hero, hero.global_position, di, d.range, 0.5, false, Callable(self, "_plain_hit").bind(match_node, d))
	return ""


func _plain_hit(target, match_node, d):
	if not is_instance_valid(hero):
		return
	match_node.fx("hit", target.global_position, target.global_position)
	_hit(target, d)


func _curse(match_node, d, target_pos):
	var point = HeroAbilities._clamp_point(hero, target_pos, d.range)
	var target = _closest(_enemies(point, d.get("radius", 1.0) + 1.0), point)
	if target == null:
		return "No enemy there"
	target.bm.add(CurseBuff.new(d), hero)
	match_node.fx("arrow", hero.global_position, target.global_position)
	return ""


func _collision_charge(match_node, d, target_pos):
	var start = hero.global_position
	var dir = _dir(target_pos)
	var victim = null
	var reach = d.distance
	for e in _in_segment(start, start + dir * d.distance, 1.4):
		var dd = e.global_position.distance_to(start)
		if dd < reach:
			reach = dd
			victim = e
	var stop_at = start + dir * maxf(0.6, (reach - 1.0) if victim != null else d.distance)
	var dest = HeroAbilities._move_hero_to(hero, stop_at, d.distance, 0.3)
	if dest is String:
		return dest
	if victim != null:
		_hit(victim, d)
		if _shove(victim, dir, 2.5) and victim.is_alive():
			victim.bm.add(StunBuff.new(), hero, d.wall_stun)
	return ""


func _knockup_line(match_node, d, target_pos):
	var start = hero.global_position
	var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance, 0.3)
	if dest is String:
		return dest
	match_node.fx("skillshot", start, dest)
	for e in _in_segment(start, dest, 1.8):
		_hit(e, d)
		if e.is_alive():
			e.bm.add(KnockupBuff.new(d.get("knockup", 1.0)), hero)
	return ""


func _hook(match_node, d, target_pos):
	if recast_index == 0:
		_marked = null
		_shot(match_node, d, target_pos, "_hook_hit")
		return ""
	if _marked == null or not is_instance_valid(_marked) or not _marked.is_alive():
		return "Nothing hooked"
	var t = _marked
	var to = _flat(t.global_position - hero.global_position)
	if to.length() > 1.4:
		var dest = HeroAbilities._move_hero_to(hero, t.global_position - to.normalized() * 1.0, to.length())
		if dest is String:
			return dest
	_marked = null
	return ""


func _hook_hit(target, match_node, d):
	if not is_instance_valid(hero):
		return
	match_node.fx("hit", target.global_position, target.global_position)
	_hit(target, d)
	if target.is_alive():
		var to = _flat(hero.global_position - target.global_position)
		_shove(target, to.normalized(), to.length() * 0.5)
		_marked = target


func _wave(match_node, d, target_pos):
	var dir = _dir(target_pos)
	var start = hero.global_position
	var reach = minf(d.get("range", 60.0), 80.0)
	match_node.fx("skillshot", start, start + dir * reach)
	Missile.line(hero, start, dir, reach, d.width, true, Callable(self, "_wave_hit").bind(match_node, d))
	return ""


func _wave_hit(target, match_node, d):
	if not is_instance_valid(hero):
		return
	match_node.fx("hit", target.global_position, target.global_position)
	_hit(target, d, 1.0 if target.unit_kind == "hero" else d.get("non_hero_mult", 1.0), {"damage_type": "magic"})


func _blink_shot(match_node, d, target_pos):
	var dest = HeroAbilities._move_hero_to(hero, target_pos, d.distance, 0.1)
	if dest is String:
		return dest
	var target = _closest(_enemies(dest, BLINK_SHOT_REACH), dest)
	if target != null:
		match_node.fx("arrow", dest, target.global_position)
		_hit(target, d)
	return ""


# --- zones ----------------------------------------------------------------------------------------
func _zone(match_node, mode: String, d, center: Vector3, r: float, life: float, tick_every: float):
	var z = Zone.new()
	z.spell = self
	z.mode = mode
	z.data = d
	z.center = _flat(center)
	z.radius = r
	z.until = GameData.now() + life
	z.tick_every = tick_every
	zones.append(z)
	match_node.add_child(z)
	z.global_position = z.center
	return z


func _units_in_zone(z) -> Array:
	var out = []
	for u in _tree().get_nodes_in_group("units"):
		if not u.is_alive() or u.unit_kind in ["building", "villager"] and z.mode != "trap":
			continue
		var p = _flat(u.global_position)
		var dist = INF
		if z.end_point != null:
			var c = Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(z.center.x, z.center.z), Vector2(z.end_point.x, z.end_point.z))
			dist = Vector2(p.x, p.z).distance_to(c)
		else:
			dist = p.distance_to(z.center)
		if dist <= z.radius + _radius_of(u) * 0.5:
			out.append(u)
	return out


func zone_tick(z):
	if not is_instance_valid(hero):
		return
	var d = z.data
	match z.mode:
		"field":
			for u in _units_in_zone(z):
				if Teams.is_ally(u.player, hero.player):
					u.bm.add(HasteBuff.new(d.ally_haste - 1.0, 0.75, 0.0, "glory"), hero)
				elif hero.is_enemy_of(u):
					u.bm.add(SlowBuff.new(1.0 - d.enemy_slow, 0.75, "glory_slow"), hero)
		"slow_zone":
			for u in _units_in_zone(z):
				if hero.is_enemy_of(u):
					u.bm.add(SlowBuff.new(1.0 - d.slow, 0.75, "fell_beast_slow"), hero)
		"trail":
			for u in _units_in_zone(z):
				if hero.is_enemy_of(u):
					Combat.deal_damage(hero, u, d.trail_damage * z.tick_every, Combat.PHYSICAL, Combat.SPELL, ["no_counter", "aoe"])
		"trap":
			if GameData.now() < z.armed_at:
				return
			for u in _units_in_zone(z):
				if hero.is_enemy_of(u) and u.unit_kind in ["hero", "troop"]:
					_hit(u, d, 1.0, {"root": d.root} if u.unit_kind == "hero" else {})
					z.until = 0.0  # one use
					return
		"cage":
			for u in _units_in_zone(z):
				if u.unit_kind == "troop" and Teams.is_ally(u.player, hero.player):
					u.bm.add(StatModBuff.new("siege_fury", 0.5).best_flat("damage_vs_buildings", d.troop_siege - 1.0), hero)
			# enemies at the bars are held in
			for e in _enemies(z.center, z.radius + 1.5):
				var off = _flat(e.global_position - z.center)
				if off.length() > z.radius - 0.3 and off.length() < z.radius + 1.5 and e.unit_kind == "hero":
					var inside = z.center + off.normalized() * (z.radius - 0.5)
					inside.y = e.global_position.y
					e.global_position = inside


class Zone extends Node3D:
	var spell = null
	var mode = ""
	var data = {}
	var center = Vector3.ZERO
	var end_point = null
	var radius = 1.0
	var until = 0.0
	var tick_every = 0.5
	var armed_at = 0.0
	var _left = 0.0

	func _physics_process(delta):
		if spell == null or spell.hero == null or not is_instance_valid(spell.hero) or GameData.now() >= until:
			if spell != null:
				spell.zones.erase(self)
			queue_free()
			return
		_left -= delta
		if _left <= 0.0:
			_left = tick_every
			spell.zone_tick(self)
			if GameData.now() >= until:
				spell.zones.erase(self)
				queue_free()


# --- buffs ----------------------------------------------------------------------------------------
class ParryBuff extends Buff:
	var d = {}

	func _init(data = {}):
		d = data
		key = "parry"
		type = Buff.SHIELD
		duration = d.get("window", 0.75)
		title = d.get("name", "Parry")
		tooltip = "Blocks the next hit."
		_apply_info()

	func on_before_damage_taken(ctx):
		if ctx.src == null or ctx.kind == Combat.DOT or removed:
			return
		ctx.cancelled = true
		ctx.amount = 0.0
		var src = ctx.src
		if d.has("damage") and is_instance_valid(src) and src.is_alive() and host.is_enemy_of(src):
			Combat.deal_damage(host, src, d.damage, Combat.PHYSICAL, Combat.SPELL, ["no_counter", "parry"])
			if d.has("stun_if_cc") and src.is_alive() and src.unit_kind == "hero" and ctx.kind == Combat.SPELL:
				src.bm.add(StunBuff.new(), host, d.stun_if_cc)
		if d.has("shield"):
			Combat.shield(host, host, float(d.shield), 3.0, "shield_wall")
		remove()


class UndyingBuff extends Buff:
	func _init(seconds = 3.0):
		key = "undying"
		type = Buff.UNSTOPPABLE
		duration = seconds
		title = "Last Stand"
		tooltip = "Cannot die."
		_apply_info()

	func on_before_damage_taken(ctx):
		if host != null and ctx.amount >= host.hp:
			ctx.amount = maxf(0.0, host.hp - 1.0)


class UntargetableBuff extends Buff:
	func _init(seconds = 0.65):
		key = "untargetable"
		duration = seconds
		title = "Untargetable"
		_apply_info()

	func on_update_status(status):
		status.invulnerable = true
		status.can_be_targeted = false


class ArcherMark extends Buff:
	func _init(bonus = 0.2, seconds = 4.0):
		key = "archer_mark"
		type = Buff.MARK
		negative = true
		value = bonus
		duration = seconds
		title = "Marked"
		tooltip = "Takes more damage from archers; revealed."
		_apply_info()

	func on_update_status(status):
		status.revealed = true

	func on_before_damage_taken(ctx):
		if ctx.src != null and is_instance_valid(ctx.src) and ctx.src.get("unit_class") == "archer":
			ctx.amount *= 1.0 + value


class BrittleBuff extends Buff:
	func _init(mult = 1.15, seconds = 3.0):
		key = "brittle"
		negative = true
		value = mult
		duration = seconds
		title = "Brittle"
		tooltip = "Takes more damage."
		_apply_info()

	func on_before_damage_taken(ctx):
		ctx.amount *= value


class AmbushStealth extends StealthBuff:
	var bonus = 0.0
	var _cast_grace = 0.0

	func _init(seconds = 2.0, extra = 0.0):
		super(seconds)
		key = "lurk"
		bonus = extra
		_cast_grace = GameData.now() + 0.1

	func on_cast(_ability_key):
		if GameData.now() > _cast_grace:
			remove()

	func on_damage_dealt(ctx):
		if ctx.kind == Combat.BASIC:
			ctx.amount += bonus
		remove()


class SealBuff extends Buff:
	var d = {}

	func _init(data = {}):
		d = data
		key = "seal"
		type = Buff.MARK
		negative = true
		duration = d.get("duration", 4.0)
		title = "Lightning Seal"
		tooltip = "The caster's next spell detonates it."
		_apply_info()

	func on_before_damage_taken(ctx):
		if removed or ctx.src == null or ctx.src != source or ctx.kind != Combat.SPELL or ctx.tags.has("seal"):
			return
		remove()
		Combat.deal_damage(source, host, d.get("damage", 80.0), Combat.MAGIC, Combat.SPELL, ["no_counter", "seal"])
		if is_instance_valid(source):
			source.mana = minf(source.mana_max, source.mana + d.get("mana_refund", 0.0))


class CurseBuff extends Buff:
	var d = {}

	func _init(data = {}):
		d = data
		key = "web"
		negative = true
		duration = d.get("duration", 4.0)
		tick_rate = 0.1
		title = "Web"
		tooltip = "Slowed; pulled in if it lasts."
		_apply_info()

	func _elapsed() -> float:
		return GameData.now() - applied_at

	func on_update_stats(s):
		if _elapsed() < d.get("charm_after", 2.0):
			s.add_mult(Stats.S.MOVE_SPEED, d.get("early_slow", 0.6))

	func on_tick(_dt):
		if _elapsed() >= d.get("charm_after", 2.0):
			if host != null and is_instance_valid(host) and host.is_alive() and source != null and is_instance_valid(source):
				host.bm.add(CharmBuff.new(1.0), source)
			remove()
