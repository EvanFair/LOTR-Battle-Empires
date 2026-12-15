extends Control
## M4 / B4-B6: scoreboard and clock (top right), kill feed under it, enemy hero strip, ally team
## frames (right edge), kill banners (top centre) and the hold-Tab score table. One full-screen
## Control on the HUD root; it ignores the mouse except on the frames.

const HudTheme = preload("res://source/lotr/hud/widgets/HudTheme.gd")
const PortraitFrame = preload("res://source/lotr/hud/widgets/PortraitFrame.gd")
const Icons = preload("res://source/lotr/art/Icons.gd")

const FEED_LINES = 5
const FEED_TIME = 20.0  # s a kill-feed line stays
const BANNER_TIME = 3.0
const ALLY = Color("5aa9ff")
const ENEMY = Color("ff5a4a")

var match_node = null
var hud = null
var _score_label = null
var _feed = null
var _enemy_strip = null
var _enemy_icons = {}  # hero -> TextureRect
var _frames_box = null
var _frames = {}  # hero -> {root, portrait, hp, mana, name}
var _banner = null
var _banner_text = null
var _banner_killer = null
var _banner_victim = null
var _banner_tween = null
var _table = null
var _table_grid = null


func build(m, owner_hud):
	match_node = m
	hud = owner_hud
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# scoreboard (top right)
	var plate = PanelContainer.new()
	plate.add_theme_stylebox_override("panel", HudTheme.plate_box())
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var col = VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	plate.add_child(col)
	_score_label = RichTextLabel.new()
	_score_label.bbcode_enabled = true
	_score_label.fit_content = true
	_score_label.scroll_active = false
	_score_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_score_label.custom_minimum_size = Vector2(420, 0)
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_label.add_theme_font_size_override("normal_font_size", 18)
	col.add_child(_score_label)
	_enemy_strip = HBoxContainer.new()
	_enemy_strip.alignment = BoxContainer.ALIGNMENT_END
	_enemy_strip.add_theme_constant_override("separation", 6)
	col.add_child(_enemy_strip)
	# kill feed (under the scoreboard)
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_feed)
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.position.y = 118
	# ally team frames (right edge, middle)
	_frames_box = VBoxContainer.new()
	_frames_box.add_theme_constant_override("separation", 10)
	add_child(_frames_box)
	_frames_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_frames_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_frames_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_banner()
	_build_table()


# --- scoreboard ---------------------------------------------------------------------------------
func _my_team():
	var p = match_node.local_player
	return p.team if p != null else 1


func _heroes():
	return get_tree().get_nodes_in_group("heroes").filter(func(h): return is_instance_valid(h) and h.player != null)


func refresh(clock: String):
	var team = _my_team()
	var ours = 0
	var theirs = 0
	for p in match_node.players_by_slot.values():
		if p.is_neutral:
			continue
		if p.team == team:
			ours += p.score.k
		else:
			theirs += p.score.k
	var line = "[right][color=#5aa9ff]Allies %d[/color]  :  [color=#ff5a4a]%d  Enemies[/color]" % [ours, theirs]
	var me = match_node.local_player
	if me != null:
		var s = me.score
		line += "     %d / %d / %d    LH %d" % [s.k, s.d, s.a, s.lh]
	line += "     %s    [color=#a09b8c]%d fps[/color][/right]" % [clock, Engine.get_frames_per_second()]
	if _score_label.text != line:
		_score_label.text = line
	_refresh_enemies(team)
	_refresh_frames(team)
	if _table.visible:
		_refresh_table()


func _portrait_tex(hero_key):
	var path = "res://assets/art/portraits/%s.png" % hero_key
	return load(path) if ResourceLoader.exists(path) else null


func _refresh_enemies(team):
	for h in _heroes():
		if h.player.team == team or h.player.is_neutral:
			continue
		if not _enemy_icons.has(h):
			var icon = TextureRect.new()
			icon.texture = _portrait_tex(h.hero_key)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon.custom_minimum_size = Vector2(40, 40)
			icon.material = HudTheme.circle_mask_material(0.03)
			icon.mouse_filter = Control.MOUSE_FILTER_PASS
			var timer = HudTheme.label(icon, "", 15, Color("ff9a90"), "head")
			timer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			timer.add_theme_constant_override("outline_size", 5)
			timer.name = "Timer"
			_enemy_strip.add_child(icon)
			_enemy_icons[h] = icon
		var ic = _enemy_icons[h]
		var dead = h.dead
		var seen = h.is_visible_in_tree() and not dead
		ic.modulate = Color(1, 1, 1) if seen else Color(0.45, 0.45, 0.45)
		var t = ic.get_node("Timer")
		t.text = str(ceili(max(0.0, h.respawn_at - GameData.now()))) if dead else ""
		ic.tooltip_text = "%s (level %d)%s" % [GameData.HEROES.get(h.hero_key, {}).get("name", h.hero_key), h.level, "" if seen else ", out of sight"]


# --- team frames --------------------------------------------------------------------------------
func _refresh_frames(team):
	var me = match_node.local_player
	for h in _heroes():
		if h.player.team != team or h.player == me or h.player.is_neutral:
			continue
		if not _frames.has(h):
			_frames[h] = _make_frame(h)
		var f = _frames[h]
		f.portrait.apply(h)
		f.hp.max_value = max(1, h.hp_max)
		f.hp.value = h.hp
		f.mana.max_value = max(1.0, h.mana_max)
		f.mana.value = h.mana
		var ult = h.ability("R")
		f.ult.visible = ult != null and h.ability_rank("R") > 0 and h.cooldown_left("R") <= 0.0 and not h.dead


func _make_frame(h) -> Dictionary:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.alignment = BoxContainer.ALIGNMENT_END
	_frames_box.add_child(row)
	var bars = VBoxContainer.new()
	bars.custom_minimum_size = Vector2(78, 0)
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bars)
	var name = HudTheme.label(bars, GameData.HEROES.get(h.hero_key, {}).get("name", h.hero_key), 12, HudTheme.TEXT, "body")
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hp = _sliver(bars, Color("3fbf4f"))
	var mana = _sliver(bars, Color("3f7fdf"))
	var ult = HudTheme.label(bars, "R ready", 11, HudTheme.GOLD_BRIGHT, "body")
	ult.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var portrait = PortraitFrame.new()
	portrait.build(64)
	row.add_child(portrait)
	row.tooltip_text = "Click to look at %s. Alt+click to ping." % name.text
	row.gui_input.connect(func(ev): _frame_input(ev, h))
	return {"root": row, "portrait": portrait, "hp": hp, "mana": mana, "ult": ult}


func _sliver(parent, color: Color) -> ProgressBar:
	var bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(78, 6)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", HudTheme.flat_box(color, Color(0, 0, 0, 0), 0, 1, 0))
	bar.add_theme_stylebox_override("background", HudTheme.flat_box(Color(0.02, 0.02, 0.03, 0.9), HudTheme.GOLD_DIM, 1, 1, 0))
	parent.add_child(bar)
	return bar


func _frame_input(ev, h):
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if not is_instance_valid(h):
		return
	if ev.alt_pressed and hud.has_method("minimap_ping"):
		hud.minimap_ping(h.global_position)
	elif match_node.get("_camera") != null:
		match_node._camera.set_position_safely(h.global_position)
	accept_event()


# --- announcements ------------------------------------------------------------------------------
func _build_banner():
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel", HudTheme.plate_box())
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = 110
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.add_child(row)
	_banner_killer = _round_icon(row, 52)
	_banner_text = HudTheme.label(row, "", 26, Color("ffe9a8"), "head")
	_banner_text.add_theme_constant_override("outline_size", 6)
	_banner_victim = _round_icon(row, 52)
	_banner.visible = false


func _round_icon(parent, size) -> TextureRect:
	var icon = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.custom_minimum_size = Vector2(size, size)
	icon.material = HudTheme.circle_mask_material(0.03)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


func banner_title(ev) -> String:
	"""What the banner says, from the local player's side."""
	var me = match_node.local_player
	var victim = match_node.player_for_slot(ev.victim)
	var ally_died = me != null and victim != null and victim.team == me.team
	match ev.kind:
		"first_blood":
			return "First Blood!"
		"shut_down":
			return "Shut down!"
		"multi":
			return "%s!" % ev.text
		"executed":
			return "Executed"
	if me != null and victim == me:
		return "You have been slain"
	return "Ally slain" if ally_died else "Enemy slain"


func show_announcement(ev: Dictionary):
	var killer = match_node.player_for_slot(ev.killer) if ev.killer >= 0 else null
	if ev.kind == "event":
		_show_event(ev, killer)
		return
	var victim = match_node.player_for_slot(ev.victim)
	if victim == null:
		return
	var me = match_node.local_player
	var ally_died = me != null and victim.team == me.team
	_banner_text.text = banner_title(ev)
	_banner_text.add_theme_color_override("font_color", Color("ff9a90") if ally_died else Color("ffe9a8"))
	_banner_killer.texture = _portrait_tex(killer.hero_key) if killer != null and ev.killer_hero else null
	_banner_killer.visible = _banner_killer.texture != null
	_banner_victim.texture = _portrait_tex(victim.hero_key)
	_banner_victim.visible = true
	_pop_banner()
	Sfx.play("kill" if not ally_died else "ui_click")
	_add_feed_line(killer if ev.killer_hero else null, victim, ev)


func _show_event(ev, player):
	"""Tower claimed, Lair cleared, a troll slain, city under attack, a new Age."""
	var me = match_node.local_player
	var team = int(ev.get("team", -1))
	if team >= 0 and (me == null or me.team != team):
		return
	var bad = ev.text == "Your city is under attack" or (player != null and me != null and player.team != me.team)
	_banner_text.text = ev.text
	_banner_text.add_theme_color_override("font_color", Color("ff9a90") if bad else Color("ffe9a8"))
	_banner_killer.texture = _portrait_tex(player.hero_key) if player != null and ev.killer_hero else null
	_banner_killer.visible = _banner_killer.texture != null
	_banner_victim.texture = null
	_banner_victim.visible = false
	_pop_banner()


func _pop_banner():
	_banner.visible = true
	_banner.modulate.a = 1.0
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = _banner.create_tween()
	_banner_tween.tween_interval(BANNER_TIME)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func(): _banner.visible = false)


func _hero_name(player) -> String:
	return GameData.HEROES.get(player.hero_key, {}).get("name", player.player_name)


func _add_feed_line(killer, victim, ev):
	var me = match_node.local_player
	var line = RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.custom_minimum_size = Vector2(260, 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("normal_font_size", 16)
	var vcol = "#5aa9ff" if me != null and victim.team == me.team else "#ff5a4a"
	var who = "Executed"
	if killer != null:
		var kcol = "#5aa9ff" if me != null and killer.team == me.team else "#ff5a4a"
		who = "[color=%s]%s[/color]" % [kcol, _hero_name(killer)]
	elif ev.killer >= 0:
		who = "Tower" if ev.kind == "slain" else "Executed"
	line.text = "[right]%s  killed  [color=%s]%s[/color][/right]" % [who, vcol, _hero_name(victim)]
	_feed.add_child(line)
	while _feed.get_child_count() > FEED_LINES:
		_feed.get_child(0).free()
	var tween = line.create_tween()
	tween.tween_interval(FEED_TIME)
	tween.tween_property(line, "modulate:a", 0.0, 0.6)
	tween.tween_callback(line.queue_free)


# --- hold-Tab score table -----------------------------------------------------------------------
func _build_table():
	_table = PanelContainer.new()
	_table.add_theme_stylebox_override("panel", HudTheme.plate_box())
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 0)
	_table.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_table.grow_vertical = Control.GROW_DIRECTION_BOTH
	_table_grid = GridContainer.new()
	_table_grid.columns = 7
	_table_grid.add_theme_constant_override("h_separation", 22)
	_table_grid.add_theme_constant_override("v_separation", 6)
	_table.add_child(_table_grid)
	_table.visible = false


func set_table_visible(on: bool):
	_table.visible = on
	if on:
		_refresh_table()


func _refresh_table():
	for c in _table_grid.get_children():
		c.free()
	for head in ["Hero", "Level", "K / D / A", "Last hits", "Items", "Gold earned", "Player"]:
		HudTheme.label(_table_grid, head, 14, HudTheme.GOLD, "head_reg")
	var team = _my_team()
	var players = match_node.players_by_slot.values().filter(func(p): return not p.is_neutral and p.hero != null and is_instance_valid(p.hero))
	players.sort_custom(func(a, b): return (0 if a.team == team else 1) * 10 + a.slot_index < (0 if b.team == team else 1) * 10 + b.slot_index)
	for p in players:
		var h = p.hero
		var color = ALLY if p.team == team else ENEMY
		var cell = HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		_table_grid.add_child(cell)
		var icon = _round_icon(cell, 28)
		icon.texture = _portrait_tex(h.hero_key)
		HudTheme.label(cell, _hero_name(p), 14, color, "body")
		HudTheme.label(_table_grid, str(h.level), 14)
		HudTheme.label(_table_grid, "%d / %d / %d" % [p.score.k, p.score.d, p.score.a], 14)
		HudTheme.label(_table_grid, str(p.score.lh), 14)
		var items = HBoxContainer.new()
		items.add_theme_constant_override("separation", 2)
		_table_grid.add_child(items)
		for it in h.items:
			var t = TextureRect.new()
			t.texture = Icons.item(it.key)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.custom_minimum_size = Vector2(22, 22)
			items.add_child(t)
		HudTheme.label(_table_grid, str(p.score.gold), 14)
		HudTheme.label(_table_grid, p.player_name + (" (bot)" if p.is_bot else ""), 14, HudTheme.TEXT_DIM)
