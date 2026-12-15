extends "res://source/lotr/combat/Spell.gd"
## Summoned troops.


func effect(match_node, d, target_pos, _target_unit) -> String:
	return HeroAbilities._summon(match_node, hero, d, target_pos)
