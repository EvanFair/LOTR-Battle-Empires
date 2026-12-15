extends "res://source/lotr/combat/Spell.gd"
## A missile along a line.


func validate(_match_node, _d, target_pos, _target_unit) -> String:
	return "Pick a direction" if target_pos == null else ""


func effect(match_node, d, target_pos, _target_unit) -> String:
	return HeroAbilities._skillshot(match_node, hero, d, target_pos)
