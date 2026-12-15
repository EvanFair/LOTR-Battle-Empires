extends "res://source/lotr/combat/Spell.gd"
## Everything around the hero.


func effect(match_node, d, _target_pos, _target_unit) -> String:
	return HeroAbilities._nova(match_node, hero, d)
