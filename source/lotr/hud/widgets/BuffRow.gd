extends Control
## The row of buff / debuff icons above the champion panel. Reads the hero's buff_list() (one entry
## per buff key, built from the BuffManager on the host and from the replicated slow state on clients),
## plus Recall, which is not a buff.

const HudTheme = preload("res://source/lotr/hud/widgets/HudTheme.gd")
const BuffIcon = preload("res://source/lotr/hud/widgets/BuffIcon.gd")
const Tooltips = preload("res://source/lotr/hud/widgets/Tooltips.gd")

const ICON_PX = 34.0
const RECALL = ["recall", "Recalling", "Returning to the Town Center. Moving, casting or taking damage cancels it."]

var _icons = {}  # id -> BuffIcon
var _totals = {}  # id -> longest remaining time seen (the duration)


func update_from(h):
	var now = GameData.now()
	var entries = {}
	if h != null and not h.dead:
		if h.recall_until > now:
			entries["recall"] = {"spec": RECALL, "left": h.recall_until - now, "total": 0.0, "debuff": false, "stacks": 1}
		for b in h.buff_list():
			var left = b.remaining if b.remaining < 9000.0 else 0.0
			var total = b.duration if b.duration > 0.0 and b.duration < 9000.0 else 0.0
			var ic = b.icon if b.icon != "" else ("weaken" if b.negative else "damage_up")
			var title = b.title if b.title != "" else b.key.capitalize()
			entries[b.key] = {
				"spec": [ic, title, b.tooltip], "left": left, "total": total,
				"debuff": b.negative, "stacks": b.stacks,
			}
	for id in _icons.keys():
		if not entries.has(id):
			_icons[id].queue_free()
			_icons.erase(id)
			_totals.erase(id)
	var x = 0.0
	for id in entries:
		var e = entries[id]
		var icon = _icons.get(id)
		if icon == null:
			icon = BuffIcon.new()
			icon.build(ICON_PX)
			add_child(icon)
			_icons[id] = icon
			icon.tip = _tip.bind(e.spec, id)
		_totals[id] = e.total if e.total > 0.0 else maxf(_totals.get(id, 0.0), e.left)
		icon.position = Vector2(x, 0)
		var frac = e.left / maxf(0.01, _totals[id]) if _totals[id] > 0.0 else 1.0
		icon.apply(HudTheme.status_tex(e.spec[0]), frac, e.stacks, e.debuff)
		x += ICON_PX + 4.0
	size = Vector2(maxf(x, 1.0), ICON_PX)


func _tip(spec, id):
	var left = 0.0
	var icon = _icons.get(id)
	var text = "[color=#c8c0b0]%s[/color]" % spec[2]
	return Tooltips.make(spec[1], "", text, 240.0, HudTheme.RED if (icon != null and icon.debuff) else HudTheme.HEAL_GREEN)
