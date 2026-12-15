class_name Spell
extends RefCounted
## M2 / A6: one learned ability on one hero. Host only (clients keep a copy filled by set_net for
## the HUD). Holds the cast state machine READY -> CASTING (windup) -> CHANNELING -> COOLDOWN,
## recast windows, charges and toggles. What the ability does lives in effect(), which the
## generic kind classes in spells/ override (StrikeSpell, NovaSpell, ...). A hero's own script at
## spells/<hero_key>/<KEY>.gd (M6) replaces the generic class for that one ability.
##
## Ability data keys this reads (all optional): windup (s, CASTING time before the effect),
## cancellable (default true: a move order during the windup cancels it, nothing is spent),
## channel (s, CHANNELING time after the effect; moving or CC interrupts it), charges (ammo, each
## recharges over the cooldown), recasts (array of data overrides, one per recast, each usable for
## RECAST_WINDOW s after the cast before it; the cooldown starts when the window closes), toggle
## (true: each cast flips the spell on/off; mana is spent turning it on).

enum State { READY, CASTING, CHANNELING, COOLDOWN }

const RECAST_WINDOW = 3.0
const KIND_SCRIPTS = {
	"strike": "res://source/lotr/combat/spells/StrikeSpell.gd",
	"execute_strike": "res://source/lotr/combat/spells/StrikeSpell.gd",
	"pin_shot": "res://source/lotr/combat/spells/StrikeSpell.gd",
	"nova": "res://source/lotr/combat/spells/NovaSpell.gd",
	"ground_aoe": "res://source/lotr/combat/spells/GroundAoeSpell.gd",
	"skillshot": "res://source/lotr/combat/spells/SkillshotSpell.gd",
	"dash": "res://source/lotr/combat/spells/DashSpell.gd",
	"leap": "res://source/lotr/combat/spells/LeapSpell.gd",
	"buff_self": "res://source/lotr/combat/spells/BuffSelfSpell.gd",
	"rally_aura": "res://source/lotr/combat/spells/RallySpell.gd",
	"heal_allies": "res://source/lotr/combat/spells/RallySpell.gd",
	"summon": "res://source/lotr/combat/spells/SummonSpell.gd",
	"team_haste": "res://source/lotr/combat/spells/TeamHasteSpell.gd",
}

var hero
var key = ""
var animate = true  # play the hero's cast animation (dash and leap play their own)
var state = State.READY
var charges = 1
var recast_index = 0  # 0: next cast is the first; n: next cast is recast n
var recast_until = 0.0
var toggled = false
var _charge_ready_at = 0.0
var _cast_end = 0.0
var _channel_end = 0.0
var _pending = null  # {match, data, pos, unit} while CASTING / CHANNELING
var custom_data = null  # tests and scripted spells: use this dict instead of the hero's ability data


static func make(owner_hero, ability_key: String) -> Spell:
	var base = owner_hero.ability(ability_key)
	var spell = null
	if base != null:
		var own = "res://source/lotr/combat/spells/%s/%s.gd" % [owner_hero.hero_key, ability_key]
		if ResourceLoader.exists(own):
			spell = load(own).new()
		elif base.has("spell_script"):
			spell = load(base.spell_script).new()  # M6: kit kinds (KitSpell.gd)
		elif KIND_SCRIPTS.has(base.get("kind", "")):
			spell = load(KIND_SCRIPTS[base.kind]).new()
	if spell == null:
		spell = Spell.new()
	spell.hero = owner_hero
	spell.key = ability_key
	spell.charges = spell.max_charges()
	return spell


# --- data ---------------------------------------------------------------------------------------
func base_data():
	return custom_data if custom_data != null else hero.ability(key)


func rank() -> int:
	return 1 if custom_data != null else hero.ability_rank(key)


func data(index = -1) -> Dictionary:
	"""Ability data at the learned rank, with the current recast's overrides on top."""
	var base = base_data()
	var d = GameData.ability_at_rank(base, max(1, rank()))
	if index < 0:
		index = recast_index
	var recasts = base.get("recasts", [])
	if index > 0 and index <= recasts.size():
		for k in recasts[index - 1]:
			d[k] = recasts[index - 1][k]
	return d


func max_charges() -> int:
	var base = base_data()
	return int(base.get("charges", 1)) if base != null else 1


func max_recasts() -> int:
	return base_data().get("recasts", []).size()


func is_toggle() -> bool:
	return base_data().get("toggle", false)


func in_recast() -> bool:
	return recast_until > 0.0


func cooldown_time(d) -> float:
	return d.cooldown * hero.stats.cooldown_scale()


# --- casting ------------------------------------------------------------------------------------
func check(d) -> String:
	"""Why this spell can't be cast right now ("" if it can)."""
	if not hero.is_alive():
		return "Your hero is dead"
	if rank() < 1:
		return "Learn %s first (Ctrl+%s)" % [d.name, key]
	if state == State.CASTING or state == State.CHANNELING:
		return "Already casting %s" % d.name
	var turning_off = is_toggle() and toggled
	if not in_recast() and hero.cooldown_left(key) > 0.0:
		return "%s is on cooldown (%ds)" % [d.name, ceili(hero.cooldown_left(key))]
	if not turning_off and hero.mana < d.mana:
		return "Not enough mana for %s" % d.name
	if not hero.status.can_cast:
		if hero.status.stunned or hero.status.airborne:
			return "You are stunned"
		return "You are silenced" if hero.status.silenced else "You cannot cast right now"
	return ""


func cast(match_node, target_pos, target_unit) -> String:
	var d = data()
	var err = check(d)
	if err != "":
		return err
	if is_toggle():
		return _flip(match_node, d)
	var windup = float(d.get("windup", 0.0))
	if windup > 0.0:
		err = validate(match_node, d, target_pos, target_unit)
		if err != "":
			return err
		state = State.CASTING
		_cast_end = GameData.now() + windup
		_pending = {"match": match_node, "data": d, "pos": target_pos, "unit": target_unit}
		if target_pos != null:
			hero._face(target_pos)
		hero.notify_cast(animate)
		return ""
	return _finish(match_node, d, target_pos, target_unit)


func _finish(match_node, d, target_pos, target_unit) -> String:
	var result = effect(match_node, d, target_pos, target_unit)
	if result != "":
		state = State.READY
		return result
	hero.mana -= d.mana
	if recast_index < max_recasts():
		recast_index += 1
		recast_until = GameData.now() + RECAST_WINDOW
		hero.cooldowns[key] = 0.0
	else:
		_close_recast()
	var channel = float(d.get("channel", 0.0))
	if channel > 0.0:
		state = State.CHANNELING
		_channel_end = GameData.now() + channel
		_pending = {"match": match_node, "data": d, "pos": target_pos, "unit": target_unit}
	else:
		state = State.READY
		_pending = null
	if float(d.get("windup", 0.0)) <= 0.0:
		hero.notify_cast(animate)
	hero.bm.fire_cast(key)
	match_node.fx("cast", hero.global_position, hero.global_position)
	return ""


func _close_recast():
	recast_index = 0
	recast_until = 0.0
	_start_cooldown(data(0))


func _start_cooldown(d):
	var now = GameData.now()
	var cd = cooldown_time(d)
	if max_charges() > 1:
		charges -= 1
		if _charge_ready_at <= now:
			_charge_ready_at = now + cd
		hero.cooldowns[key] = 0.0 if charges > 0 else _charge_ready_at
	else:
		hero.cooldowns[key] = now + cd


func _flip(match_node, d) -> String:
	toggled = not toggled
	if toggled:
		hero.mana -= d.mana
	on_toggle(match_node, d, toggled)
	hero.cooldowns[key] = GameData.now() + cooldown_time(d)
	hero.notify_cast(animate)
	hero.bm.fire_cast(key)
	return ""


func cancel() -> bool:
	"""A move order: cancels a cancellable windup (nothing is spent) and interrupts a channel."""
	if state == State.CASTING and _pending.data.get("cancellable", true):
		state = State.READY
		_pending = null
		return true
	if state == State.CHANNELING:
		_interrupt()
		return true
	return false


func _interrupt():
	var p = _pending
	state = State.READY
	_pending = null
	on_channel_end(p.match, p.data, true)


func tick():
	"""Every host frame (Hero._physics_process)."""
	var now = GameData.now()
	var limit = max_charges()
	if limit > 1 and charges < limit and _charge_ready_at > 0.0 and now >= _charge_ready_at:
		charges += 1
		_charge_ready_at = now + cooldown_time(data(0)) if charges < limit else 0.0
		hero.cooldowns[key] = 0.0
	if recast_until > 0.0 and now >= recast_until:
		_close_recast()
	if state == State.CASTING:
		if not hero.is_alive() or not hero.status.can_cast:
			state = State.READY  # stunned or killed during the windup: nothing is spent
			_pending = null
		elif now >= _cast_end:
			var p = _pending
			var err = _finish(p.match, p.data, p.pos, p.unit)
			if err != "" and hero.player != null:
				p.match.toast_player(hero.player.slot_index, err)
	elif state == State.CHANNELING:
		if not hero.is_alive() or not hero.status.can_cast:
			_interrupt()
		elif now >= _channel_end:
			var p = _pending
			state = State.READY
			_pending = null
			on_channel_end(p.match, p.data, false)


# --- what the ability does (override) -----------------------------------------------------------
func validate(_match_node, _d, _target_pos, _target_unit) -> String:
	"""Checked when a windup starts, so a bad target fails at once rather than after the windup."""
	return ""


func effect(_match_node, _d, _target_pos, _target_unit) -> String:
	return "Unknown ability"


func on_toggle(_match_node, _d, _on: bool):
	pass


func on_channel_end(_match_node, _d, _interrupted: bool):
	pass


# --- network (host -> clients, for the HUD) -----------------------------------------------------
func to_net():
	"""[] when there is nothing beyond the cooldown to show."""
	if max_charges() <= 1 and not in_recast() and not toggled and state == State.READY:
		return []
	return [charges, max(0.0, recast_until - GameData.now()), toggled, state]


func set_net(arr):
	if arr.is_empty():
		charges = max_charges()
		recast_until = 0.0
		toggled = false
		state = State.READY
		return
	charges = arr[0]
	recast_until = GameData.now() + arr[1] if arr[1] > 0.0 else 0.0
	toggled = arr[2]
	state = arr[3]
