extends "res://source/lotr/combat/Spell.gd"
## Allies around the hero (rally_aura, heal_allies).


func effect(match_node, d, _target_pos, _target_unit) -> String:
	return HeroAbilities._rally(match_node, hero, d)
