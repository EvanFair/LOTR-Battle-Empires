class_name Score
## M4 / B5-B6: kills, deaths, assists, last hits and gold earned per player (player.score), and the
## announcements a kill triggers (First Blood, Double kill, Shut down, ...). Host only; the score
## replicates in the slow player packet and announcements through match.announce().

const MULTI_KILL_WINDOW = 10.0  # s between hero kills for a double / triple kill
const SHUTDOWN_STREAK = 3  # killing a hero on this many kills without dying is a Shut down
const MULTI_NAMES = {2: "Double kill", 3: "Triple kill", 4: "Quadra kill", 5: "Penta kill"}


static func blank() -> Dictionary:
	return {"k": 0, "d": 0, "a": 0, "lh": 0, "gold": 0, "streak": 0, "dstreak": 0, "multi": 0, "last_kill": -100.0}


static func on_kill(match_node, attacker, victim):
	"""Called from Combat._reward_kill for every kill (before rewards, so neutral and tower kills
	still count the victim's death)."""
	var killer_player = attacker.player if attacker != null and is_instance_valid(attacker) else null
	var killer_is_hero = attacker != null and is_instance_valid(attacker) and attacker.get("unit_kind") == "hero"
	if victim.unit_kind != "hero":
		if killer_is_hero and Teams.is_enemy(killer_player, victim.player) and victim.unit_kind in ["troop", "creature", "villager"]:
			killer_player.score.lh += 1
		return
	var vs = victim.player.score
	vs.d += 1
	var victim_streak = vs.streak
	# kill gold (Combat._reward_hero_kill) reads the streaks as they were before this death
	victim.last_credit["victim_streak"] = victim_streak
	victim.last_credit["victim_dstreak"] = int(vs.get("dstreak", 0))
	vs.dstreak = int(vs.get("dstreak", 0)) + 1
	vs.streak = 0
	vs.multi = 0
	if killer_player == null or not Teams.is_enemy(killer_player, victim.player) or killer_player.is_neutral:
		_announce(match_node, "executed", null, victim)
		return
	for helper in victim.last_credit.get("assists", []):
		if is_instance_valid(helper) and helper.get("unit_kind") == "hero" and helper.player != killer_player:
			helper.player.score.a += 1
	if not killer_is_hero:
		_announce(match_node, "slain", attacker, victim)
		return
	var ks = killer_player.score
	var now = GameData.now()
	ks.k += 1
	ks.streak += 1
	ks.dstreak = 0
	ks.multi = ks.multi + 1 if now - ks.last_kill <= MULTI_KILL_WINDOW else 1
	ks.last_kill = now
	if not match_node.get_meta("first_blood", false):
		match_node.set_meta("first_blood", true)
		_announce(match_node, "first_blood", attacker, victim)
	elif victim_streak >= SHUTDOWN_STREAK:
		_announce(match_node, "shut_down", attacker, victim)
	elif ks.multi >= 2:
		_announce(match_node, "multi", attacker, victim, MULTI_NAMES.get(min(ks.multi, 5)))
	else:
		_announce(match_node, "slain", attacker, victim)


const CITY_ALERT_EVERY = 30.0  # s between "Your city is under attack" banners per team


static func event(match_node, title: String, team = -1, slot = -1):
	"""A banner that isn't a hero kill: "Tower claimed", "Lair cleared", "Age advanced", ...
	team >= 0 shows it to that team only; slot >= 0 puts that player's hero portrait on it."""
	if match_node == null or not match_node.has_method("announce"):
		return
	match_node.announce({"kind": "event", "text": title, "team": team, "killer": slot, "killer_hero": slot >= 0, "victim": -1})


static func city_hit(building):
	if building.player == null or not building.player.has_method("in_base") or not building.player.in_base(building.global_position):
		return  # lane towers are not "the city"
	var match_node = building.get_tree().get_first_node_in_group("lotr_match")
	if match_node == null:
		return
	var key = "city_alert_%d" % building.player.team
	var now = GameData.now()
	if now - float(match_node.get_meta(key, -1000.0)) < CITY_ALERT_EVERY:
		return
	match_node.set_meta(key, now)
	event(match_node, "Your city is under attack", building.player.team)


static func team_kills(match_node, team) -> int:
	var total = 0
	for p in match_node.players_by_slot.values():
		if p.team == team and not p.is_neutral:
			total += p.score.k
	return total


static func _announce(match_node, kind: String, killer, victim, text = ""):
	if match_node == null or not match_node.has_method("announce"):
		return
	match_node.announce({
		"kind": kind, "text": text,
		"killer": killer.player.slot_index if killer != null and is_instance_valid(killer) and killer.player != null else -1,
		"killer_hero": killer.get("unit_kind") == "hero" if killer != null and is_instance_valid(killer) else false,
		"victim": victim.player.slot_index,
	})
