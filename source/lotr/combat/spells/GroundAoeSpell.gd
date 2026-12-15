extends "res://source/lotr/combat/Spell.gd"
## A telegraphed circle at a point.


func validate(_match_node, _d, target_pos, _target_unit) -> String:
	return "Pick a point" if target_pos == null else ""


func effect(match_node, d, target_pos, _target_unit) -> String:
	return HeroAbilities._ground_aoe(match_node, hero, d, target_pos)
