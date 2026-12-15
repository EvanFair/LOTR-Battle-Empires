extends Node
## Local player input. Turns mouse and keyboard into Commands; never changes game state itself.
## See docs/CONTROLS.md for why the scheme looks like this.
##   Right-click ground / enemy ... move / attack (green / red marker)
##   A then left-click ............ attack-move (fight anything met on the way)
##   S / H ........................ stop / hold position
##   Q W E R ...................... abilities: hold to see range and aim, release to cast
##   Left-drag / click a soldier .. select squadrons anywhere (a squad is picked if any of its
##                                  soldiers is in the box); Shift adds; Esc or click ground clears
##   Right-click (squads selected) . selected squadrons attack the enemy / move there
##   G ............................ selected squadrons (or all) follow your hero
##   Tab / Ctrl+A ................. cycle through / select all your squadrons
##   T X N J ...................... selected squads: Attack (click enemy) / Move (click point) / Hold / Return
##   K L U ........................ selected squads: cycle formation / stance, Reinforce
##   Ctrl+1..9 / 1-4 and 9 ........ set / recall a control group (Shift+5..8 recall 5-8; double-tap centres)
##   B ............................ in base: base panel; outside: Recall (6s channel)
##   Alt + left-click ............. ping wheel for your team (Alt+Shift: quick danger ping)
##   Left-click house/villager .... resource bubbles
##   Y / Space .................... camera lock toggle / snap to hero

signal selected_squad_changed(squad_id)
signal mode_changed(mode)
signal selection_changed

const UNIT_LAYER = 2

var camera_locked = true
var minimap_peek = false  # camera unlocked by a minimap click: re-lock on the next hero move
var selected_squads = []  # squad ids
var selected_squad:  # first selected (0 = none); kept for the HUD
	get:
		return selected_squads[0] if not selected_squads.is_empty() else 0
var selected_building = null  # a clicked building (the selection panel shows it)
var groups = {}  # control group number -> {"squads": [ids], "building": net_id}
var _group_tap = {}  # number -> msec of the last recall (double-tap centres the camera)
var _drag_start = null  # screen position where a left-drag began
var _highlighted = []
var mode = ""  # "", "squad_attack", "squad_defend", "place", "attack_move"
var placing_building = ""

var indicators = null
var aiming = ""  # ability key being aimed (held)

var _match = null
var _camera = null
var _ghost = null

const IndicatorsScript = preload("res://source/lotr/hud/Indicators.gd")
const Cursors = preload("res://source/lotr/hud/widgets/Cursors.gd")

var _cursor_left = 0.0


func _ready():
	_match = get_parent()
	_camera = _match.find_child("IsometricCamera3D")
	MatchSignals.terrain_targeted.connect(_on_minimap_move)
	indicators = IndicatorsScript.new()
	indicators.name = "Indicators"
	_match.add_child.call_deferred(indicators)


func local_player():
	return _match.local_player


func hero():
	var p = local_player()
	return p.hero if p != null and p.hero != null and is_instance_valid(p.hero) else null


func _submit(cmd: Dictionary):
	cmd["player"] = local_player().slot_index
	CommandBus.submit(cmd)


# --- camera -----------------------------------------------------------------------------------
func _process(delta):
	_cursor_left -= delta
	if _cursor_left <= 0.0:
		_cursor_left = 0.08
		Cursors.update(self)
	var h = hero()
	if camera_locked and h != null and h.is_alive():
		_camera.set_position_safely(h.global_position)
	if mode == "place" and _ghost != null:
		var point = _mouse_ground()
		if point != null:
			if placing_building in MapGen.PLOT_BUILDINGS or GameData.BUILDINGS[placing_building].get("outpost", false):
				var plot = _match.plot_for(local_player(), point, placing_building)
				_ghost.visible = plot != null  # only shows over a free plot (M8)
				if plot != null:
					point = plot
			_ghost.global_position = point
	var alive_ids = my_squads().map(func(s): return s.id)
	var still = selected_squads.filter(func(id): return id in alive_ids)
	if still.size() != selected_squads.size():
		set_selection(still, selected_building)
	if selected_building != null and (not is_instance_valid(selected_building) or not selected_building.is_alive()):
		set_selection(selected_squads)
	_refresh_highlights()
	_match.hud.draw_drag_box(_drag_start, get_viewport().get_mouse_position() if _drag_start != null else null)
	_update_indicators(h)


func _update_indicators(h):
	if indicators == null or not indicators.is_inside_tree():
		return
	var alive = h != null and h.is_alive()
	if mode == "place_wall" and _wall_start != null:
		var cursor = _mouse_ground()
		if cursor != null:
			var length = min(_wall_start.distance_to(cursor), GameData.WALL_MAX_LENGTH)
			indicators.show_aim(_wall_start, {"mode": "line", "range": length, "width": 0.9}, cursor)
		return
	if alive and aiming != "" and h.ability(aiming) != null:
		indicators.show_aim(h.global_position, HeroAbilities.aim(h.ability(aiming)), _mouse_ground())
	elif alive and mode == "attack_move":
		indicators.show_aim(h.global_position, {"mode": "self", "radius": h.attack_range + 0.5}, null)
	else:
		indicators.hide_aim()
	indicators.hide_command_ring()  # squads can be ordered from anywhere now
	if alive and h.recall_until > 0.0:
		indicators.show_recall(h.global_position, h.recall_left() / h.RECALL_TIME)
	else:
		indicators.hide_recall()


func set_camera_locked(value: bool):
	camera_locked = value


# --- input ------------------------------------------------------------------------------------
const GAME_SPEEDS = [1.0, 2.0, 5.0]


func _cycle_game_speed():
	"""Testing aid: F8 cycles 1x / 2x / 5x. Host only (the host runs the simulation)."""
	if not _match.is_host():
		return
	var i = (GAME_SPEEDS.find(Engine.time_scale) + 1) % GAME_SPEEDS.size()
	Engine.time_scale = GAME_SPEEDS[i]
	# more physics steps per frame so 5x still simulates every tick
	Engine.max_physics_steps_per_frame = int(8 * GAME_SPEEDS[i])
	_match.broadcast_toast("Game speed: %dx" % int(GAME_SPEEDS[i]))


func _exit_tree():
	Engine.time_scale = 1.0


func _unhandled_input(event):
	if _match.ended or local_player() == null:
		return
	if event is InputEventKey and not event.pressed and aiming != "" and mode != "cast":
		if OS.get_keycode_string(event.physical_keycode) == aiming:
			var key = aiming
			aiming = ""
			_cast(key)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_handle_right_click()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if mode == "" and not Input.is_key_pressed(KEY_ALT):
				_drag_start = event.position  # click or box-select, decided on release
			else:
				_handle_left_click()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _drag_start != null:
		var start = _drag_start
		_drag_start = null
		if start.distance_to(event.position) < 8.0:
			_handle_left_click()
		else:
			_box_select(Rect2(start, Vector2.ZERO).expand(event.position), Input.is_key_pressed(KEY_SHIFT))
		get_viewport().set_input_as_handled()


func _handle_key(event: InputEventKey):
	var key = event.physical_keycode
	match key:
		KEY_Q, KEY_W, KEY_E, KEY_R:
			if event.ctrl_pressed:
				learn_ability(OS.get_keycode_string(key))
			else:
				_start_aim(OS.get_keycode_string(key))
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_9:
			if event.ctrl_pressed:
				set_control_group(key - KEY_0)
			else:
				recall_control_group(key - KEY_0)
		KEY_5, KEY_6, KEY_7, KEY_8:
			if event.ctrl_pressed:
				set_control_group(key - KEY_0)
			elif event.shift_pressed:
				recall_control_group(key - KEY_0)  # plain 5-8 are the hero's items
			else:
				use_item(key - KEY_5)
		KEY_A:
			if event.ctrl_pressed:
				set_selection(my_squads().map(func(s): return s.id))
				return
			if hero() != null and hero().is_alive():
				_start_mode("attack_move")
		KEY_H:
			_submit({"type": "hero_hold"})
		KEY_TAB:
			_cycle_squad()
		KEY_G:
			_follow_me()
		KEY_T:
			_start_mode("squad_attack")
		KEY_X:
			_start_mode("squad_defend")
		KEY_N:
			_squad_order("hold")
		KEY_J:
			_squad_order("return")
		KEY_K:
			_cycle_formation()
		KEY_L:
			_cycle_stance()
		KEY_U:
			_squad_cmd("squad_reinforce", {"mode": "now"})
		KEY_F8:
			_cycle_game_speed()
		KEY_Y:
			camera_locked = not camera_locked
		KEY_SPACE:
			camera_locked = true
		KEY_S:
			_submit({"type": "hero_stop"})
		KEY_V:
			_match.hud.toggle_build_menu(true)
		KEY_B:
			if _match.hud.in_base() or _match.hud.base_panel_open():
				_match.hud.toggle_build_menu()
			else:
				_submit({"type": "recall"})
		KEY_ESCAPE:
			if aiming != "":
				aiming = ""
				if mode == "cast":
					cancel_mode()
			elif mode == "" and (not selected_squads.is_empty() or selected_building != null):
				set_selection([])
			elif mode == "":
				return  # let the match menu have it
			else:
				cancel_mode()
		_:
			return
	get_viewport().set_input_as_handled()


func _handle_right_click():
	if aiming != "":
		aiming = ""  # right-click cancels an aimed ability (MOBA convention)
		if mode == "cast":
			cancel_mode()
		return
	if mode != "":
		cancel_mode()
		return
	var unit = _unit_under_mouse()
	var h = hero()
	if not selected_squads.is_empty():
		# squads are selected: right-click orders them, not the hero
		if unit != null and Teams.is_enemy(local_player(), unit.player):
			_squad_order("attack", {"target": unit.net_id})
			indicators.attack_marker(unit)
		else:
			var dest = _mouse_ground()
			if dest != null:
				_squad_order("move", {"pos": dest})
				indicators.move_marker(dest)
		return
	if unit != null and h != null and h.is_enemy_of(unit):
		_submit({"type": "hero_attack", "target": unit.net_id})
		_flash(unit)
		indicators.attack_marker(unit)
		return
	var point = _mouse_ground()
	if point != null:
		_submit({"type": "hero_move", "pos": point})
		indicators.set_attack_target(null)
		indicators.move_marker(point)
		if minimap_peek:
			minimap_peek = false
			camera_locked = true


func _handle_left_click():
	if Input.is_key_pressed(KEY_ALT):
		var p = _mouse_ground()
		if p != null:
			if Input.is_key_pressed(KEY_SHIFT) or _match.hud == null or not _match.hud.has_method("open_ping_wheel"):
				_submit({"type": "ping", "pos": p, "danger": Input.is_key_pressed(KEY_SHIFT)})
			else:
				_match.hud.open_ping_wheel(p)  # M4: pick On my way / Danger / Attack here / Missing
		get_viewport().set_input_as_handled()
		return
	match mode:
		"place_wall":
			var point = _mouse_ground()
			if point == null:
				return
			if _wall_start == null:
				_wall_start = point
			else:
				_submit({"type": "build_wall", "building": placing_building, "from": _wall_start, "to": point})
				if Input.is_key_pressed(KEY_SHIFT):
					_wall_start = point  # Shift keeps drawing from where the last wall ended
				else:
					cancel_mode()
			get_viewport().set_input_as_handled()
		"cast":
			var key = aiming
			aiming = ""
			cancel_mode()
			if key != "":
				_cast(key)
			get_viewport().set_input_as_handled()
		"attack_move":
			var unit = _unit_under_mouse()
			if unit != null and hero() != null and hero().is_enemy_of(unit):
				_submit({"type": "hero_attack", "target": unit.net_id})
				indicators.attack_marker(unit)
			else:
				var point = _mouse_ground()
				if point != null:
					_submit({"type": "hero_attack_move", "pos": point})
					indicators.set_attack_target(null)
					indicators._shrinking_ring(point, indicators.ATTACK_COLOR, 1.1, 0.6)
			cancel_mode()
			get_viewport().set_input_as_handled()
		"squad_attack":
			var unit = _unit_under_mouse()
			if unit != null and hero() != null and hero().is_enemy_of(unit):
				_squad_order("attack", {"target": unit.net_id})
				_flash(unit)
			cancel_mode()
		"squad_defend":
			var point = _mouse_ground()
			if point != null:
				_squad_order("defend", {"pos": point})
				_match.hud.ping(point)
			cancel_mode()
		"place":
			var point = _mouse_ground()
			if point != null:
				_submit({"type": "build", "building": placing_building, "pos": point})
			if not Input.is_key_pressed(KEY_SHIFT):
				cancel_mode()
		_:
			var unit = _unit_under_mouse()
			if unit != null and unit.player == local_player() and unit.get("unit_kind") == "troop":
				var sid = squad_of(unit)
				if sid != 0:
					var sel = selected_squads.duplicate() if Input.is_key_pressed(KEY_SHIFT) else []
					if sid in sel and Input.is_key_pressed(KEY_SHIFT):
						sel.erase(sid)  # Shift-click toggles
					elif not sid in sel:
						sel.append(sid)
					set_selection(sel)
				return
			var mine = unit != null and (unit.player == local_player() or (unit.get("unit_kind") == "building" and Teams.is_ally(unit.player, local_player())))
			if not mine:
				if not Input.is_key_pressed(KEY_SHIFT):
					set_selection([])
				if unit == null:
					_open_plot_menu()
				return
			var house = null
			if unit.get("building_key") == "village_house":
				house = unit
			elif unit.get("unit_kind") == "villager" and unit.house != null and is_instance_valid(unit.house):
				house = unit.house
			if house != null:
				_match.hud.show_bubbles(house)
			elif unit.get("unit_kind") == "building":
				set_selection([], unit)
				if not unit.is_constructed():
					_match.hud.show_building(unit)  # the cancel-construction panel


func _open_plot_menu():
	"""M8: a click on an empty build plot opens a ring of the buildings that fit it."""
	var point = _mouse_ground()
	if point == null or _match.hud == null or not _match.hud.has_method("open_plot_menu"):
		return
	var plot = _match.plot_for(local_player(), point, "barracks", 2.6)
	if plot != null:
		_match.hud.open_plot_menu(plot, MapGen.PLOT_BUILDINGS)
		return
	plot = _match.plot_for(local_player(), point, "supply_camp", 2.6)
	if plot != null:
		_match.hud.open_plot_menu(plot, GameData.BUILDINGS.keys().filter(func(k): return GameData.BUILDINGS[k].get("outpost", false)))


func _on_minimap_move(point):
	# right-click on the minimap moves the hero there
	if point == null or local_player() == null or _match.ended:
		return
	if not selected_squads.is_empty():
		_squad_order("move", {"pos": point})  # selected squads go there instead of the hero
		indicators.move_marker(point)
		return
	_submit({"type": "hero_move", "pos": point})
	indicators.move_marker(point)
	minimap_peek = false
	camera_locked = true


# --- abilities --------------------------------------------------------------------------------
func _start_aim(key: String):
	var h = hero()
	if h == null:
		return
	var a = h.ability(key)
	if a == null:
		_match.toast.emit("%s has no %s ability yet" % [h.display_name, key])
		return
	# unusable abilities don't even start aiming (playtest feedback)
	if h.ability_rank(key) < 1:
		_match.toast.emit("Learn %s first: Ctrl+%s" % [a.name, key])
		return
	if h.cooldown_left(key) > 0.0:
		_match.toast.emit("%s is on cooldown (%ds)" % [a.name, ceili(h.cooldown_left(key))])
		return
	if h.mana < a.mana:
		_match.toast.emit("Not enough mana for %s (%d/%d)" % [a.name, int(h.mana), a.mana])
		return
	if mode != "":
		cancel_mode()
	aiming = key  # indicator shows while the key is held; releasing casts


func _cast(key: String):
	var h = hero()
	if h == null:
		return
	var ability = h.ability(key)
	if ability == null:
		_match.toast.emit("%s has no %s ability yet" % [h.display_name, key])
		return
	var cmd = {"type": "cast", "key": key}
	var point = _mouse_ground()
	if point != null:
		cmd["pos"] = point
	var unit = _unit_under_mouse()
	if HeroAbilities.aim(ability).mode == "unit":
		if unit == null or not h.is_enemy_of(unit):
			unit = _closest_enemy_to_cursor(point, 3.0)
		if unit == null:
			_match.toast.emit("Hover over an enemy to use %s" % ability.name)
			return
		cmd["target"] = unit.net_id
		indicators.attack_marker(unit)
	_submit(cmd)


func arm_ability(key: String):
	_start_aim(key)
	if aiming == key:
		mode = "cast"
		mode_changed.emit(mode)


func use_item(slot: int):
	var h = hero()
	if h == null or slot >= h.items.size():
		return
	var cmd = {"type": "use_item", "slot": slot}
	var point = _mouse_ground()
	if point != null:
		cmd["pos"] = point  # aims a far-sight item (Palantir Shard); others ignore it
	_submit(cmd)


func learn_ability(key: String):
	_submit({"type": "learn", "key": key})


func _closest_enemy_to_cursor(point, radius):
	if point == null or hero() == null:
		return null
	var best = null
	var best_d = radius
	for u in get_tree().get_nodes_in_group("units"):
		if u.visible and u.is_alive() and hero().is_enemy_of(u):
			var d = u.global_position.distance_to(point)
			if d < best_d:
				best_d = d
				best = u
	return best


# --- squadrons ---------------------------------------------------------------------------------
func my_squads() -> Array:
	if local_player() == null:
		return []
	var mine = _match.replicator.squad_summaries().filter(func(s): return s.player == local_player().slot_index)
	mine.sort_custom(func(a, b): return a.id < b.id)
	return mine


func squads_in_range() -> Array:
	return my_squads()  # orders work from anywhere now; kept for older callers


func _squad_summary(squad_id) -> Dictionary:
	for s in my_squads():
		if s.id == squad_id:
			return s
	return {}


func squad_of(unit) -> int:
	for s in my_squads():
		if unit.net_id in s.get("members", []):
			return s.id
	return 0


func set_selection(ids: Array, building = null):
	selected_squads = ids
	selected_building = building if building != null and is_instance_valid(building) else null
	selected_squad_changed.emit(selected_squad)
	selection_changed.emit()


func select_squad(squad_id, add = false):
	var sel = selected_squads.duplicate() if add else []
	if squad_id in sel:
		sel.erase(squad_id)
	else:
		sel.append(squad_id)
	set_selection(sel)


func narrow_to(squad_id):
	"""Selection panel: click a portrait to keep only that horde."""
	set_selection([squad_id])


func remove_squad(squad_id):
	"""Selection panel: Shift-click a portrait to drop it from the selection."""
	var sel = selected_squads.duplicate()
	sel.erase(squad_id)
	set_selection(sel)


# --- control groups (Ctrl+n sets, n recalls, double-tap centres the camera) -----------------------------------
func set_control_group(n: int):
	if selected_squads.is_empty() and selected_building == null:
		groups.erase(n)
		return
	groups[n] = {"squads": selected_squads.duplicate(), "building": selected_building.net_id if selected_building != null else 0}
	_match.toast.emit("Group %d: %d horde%s%s" % [n, selected_squads.size(), "" if selected_squads.size() == 1 else "s", " + building" if selected_building != null else ""])


func recall_control_group(n: int) -> bool:
	"""Select a stored group; true when this was a double-tap (the camera went to it)."""
	var g = groups.get(n)
	if g == null:
		return false
	var alive_ids = my_squads().map(func(s): return s.id)
	var ids = g.squads.filter(func(id): return id in alive_ids)
	var b = _match.by_net_id(g.building) if g.building != 0 else null
	if b != null and not b.is_alive():
		b = null
	g.squads = ids  # forget the dead
	var now = Time.get_ticks_msec()
	var again = now - _group_tap.get(n, -10000) < 450
	_group_tap[n] = now
	set_selection(ids, b)
	if again:
		var p = group_center(ids, b)
		if p != null and _camera != null:
			_camera.set_position_safely(p)
			camera_locked = false
			return true
	return false


func group_center(ids: Array, b = null):
	var sum = Vector3.ZERO
	var n = 0
	for s in my_squads():
		if s.id in ids:
			sum += Vector3(s.x, 0, s.z)
			n += 1
	if n == 0:
		return b.global_position if b != null else null
	return sum / n


func _cycle_formation():
	if not _ensure_squad():
		return
	var s = _squad_summary(selected_squad)
	if s.is_empty():
		return
	var forms = Formations.available_for(s.cclass, s.spear)
	var ups = local_player().upgrades
	var i = forms.find(s.formation)
	for step in range(1, forms.size() + 1):
		var key = forms[(i + step) % forms.size()]
		var need = GameData.FORMATIONS[key].get("needs", "")
		if need == "" or ups.get(need, false):
			_squad_cmd("squad_formation", {"formation": key})
			_match.toast.emit("Formation: %s" % GameData.FORMATIONS[key].name)
			return


func _cycle_stance():
	if not _ensure_squad():
		return
	var s = _squad_summary(selected_squad)
	if s.is_empty():
		return
	var key = GameData.STANCE_ORDER[(GameData.STANCE_ORDER.find(s.stance) + 1) % GameData.STANCE_ORDER.size()]
	_squad_cmd("squad_stance", {"stance": key})
	_match.toast.emit("Stance: %s" % GameData.STANCES[key].name)


func _squad_cmd(type: String, extra: Dictionary):
	if not _ensure_squad():
		return
	var cmd = {"type": type, "squads": selected_squads.duplicate()}
	cmd.merge(extra)
	_submit(cmd)


func _box_select(rect: Rect2, add: bool):
	var sel = selected_squads.duplicate() if add else []
	for s in my_squads():
		for id in s.get("members", []):
			var u = _match.by_net_id(id)
			if u != null and u.visible and not _camera.is_position_behind(u.global_position) and rect.has_point(_camera.unproject_position(u.global_position)):
				if not s.id in sel:
					sel.append(s.id)
				break  # one soldier in the box selects the whole squadron
	set_selection(sel)


func _refresh_highlights():
	var want = []
	for s in my_squads():
		if s.id in selected_squads:
			for id in s.get("members", []):
				var u = _match.by_net_id(id)
				if u != null:
					want.append(u)
	for u in _highlighted:
		if is_instance_valid(u) and not u in want:
			var hl = u.find_child("Highlight")
			if hl != null:
				hl.unforce()
	for u in want:
		if not u in _highlighted:
			var hl = u.find_child("Highlight")
			if hl != null:
				hl.force()
	_highlighted = want


func _cycle_squad():
	var list = my_squads()
	if list.is_empty():
		set_selection([])
		_match.toast.emit("You have no squadrons yet. Train some at a Barracks.")
		return
	var idx = -1
	for i in range(list.size()):
		if list[i].id == selected_squad:
			idx = i
	set_selection([list[(idx + 1) % list.size()].id])


func _follow_me():
	var ids = selected_squads if not selected_squads.is_empty() else my_squads().map(func(s): return s.id)
	if ids.is_empty():
		_match.toast.emit("You have no squadrons yet")
		return
	_submit({"type": "squad_order", "squads": ids, "order": "follow"})
	_match.toast.emit("%d squadron%s following you" % [ids.size(), "" if ids.size() == 1 else "s"])


func _ensure_squad():
	if selected_squads.is_empty():
		_match.toast.emit("Select squadrons first: drag a box, click a soldier, or press Tab")
		return false
	return true


func _squad_order(order: String, extra = {}):
	if not _ensure_squad():
		return
	var cmd = {"type": "squad_order", "squads": selected_squads.duplicate(), "order": order}
	cmd.merge(extra)
	_submit(cmd)


func _start_mode(new_mode):
	if new_mode.begins_with("squad") and not _ensure_squad():
		return
	mode = new_mode
	mode_changed.emit(mode)


# --- building placement ---------------------------------------------------------------------
var _wall_start = null


func start_placing(building_key: String):
	cancel_mode()
	placing_building = building_key
	if GameData.BUILDINGS[building_key].get("wall", false):
		mode = "place_wall"  # click the start, click the end
		_wall_start = null
		mode_changed.emit(mode)
		return
	mode = "place"
	var template = UnitFactory.create(
		{"kind": "building", "building": building_key, "faction": local_player().faction}
	)
	_ghost = template.find_child("Geometry")
	template.remove_child(_ghost)
	template.free()
	for node in _ghost.find_children("*", "MeshInstance3D", true, false):
		node.transparency = 0.55
	_match.add_child(_ghost)
	if building_key in MapGen.PLOT_BUILDINGS or GameData.BUILDINGS[building_key].get("outpost", false):
		_show_plots(building_key)
	mode_changed.emit(mode)


var _plot_markers = []


func _show_plots(building_key: String):
	"""Flat gold rings on the city's free plots while placing a plot building."""
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.78, 0.3, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var outpost = GameData.BUILDINGS[building_key].get("outpost", false)
	for pos in (_match.free_outpost_plots(local_player(), building_key) if outpost else _match.free_plots(local_player(), building_key)):
		var ring = MeshInstance3D.new()
		var mesh = CylinderMesh.new()
		mesh.top_radius = 2.4
		mesh.bottom_radius = 2.4
		mesh.height = 0.05
		ring.mesh = mesh
		ring.material_override = mat
		_match.add_child(ring)
		ring.global_position = pos + Vector3(0, 0.06, 0)
		_plot_markers.append(ring)


func _hide_plots():
	for m in _plot_markers:
		if is_instance_valid(m):
			m.queue_free()
	_plot_markers.clear()


func cancel_mode():
	mode = ""
	placing_building = ""
	_wall_start = null
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_hide_plots()
	mode_changed.emit(mode)


# --- picking ----------------------------------------------------------------------------------
func _mouse_ground():
	var mouse = get_viewport().get_mouse_position()
	var point = _camera.get_ray_intersection(mouse)
	if point == null:
		return null
	point.x = clamp(point.x, 0.5, MapGen.SIZE - 0.5)
	point.z = clamp(point.z, 0.5, MapGen.SIZE - 0.5)
	return point


func _unit_under_mouse():
	var mouse = get_viewport().get_mouse_position()
	var origin = _camera.project_ray_origin(mouse)
	var query = PhysicsRayQueryParameters3D.create(
		origin, origin + _camera.project_ray_normal(mouse) * 500.0, UNIT_LAYER
	)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit = _camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var node = hit.collider
	if node.has_method("is_alive") and node.is_alive() and node.visible:
		return node
	return null


func _flash(unit):
	var t = unit.find_child("Targetability")
	if t != null and t.has_method("animate"):
		t.animate()
