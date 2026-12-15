extends "res://source/lotr/combat/Spell.gd"
## Speed for allies around the hero.


func effect(match_node, d, _target_pos, _target_unit) -> String:
	return HeroAbilities._team_haste(match_node, hero, d)
