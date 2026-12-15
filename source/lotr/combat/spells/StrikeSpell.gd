extends "res://source/lotr/combat/Spell.gd"
## One enemy unit (strike, execute_strike, pin_shot).


func validate(_match_node, d, _target_pos, target_unit) -> String:
	return HeroAbilities._enemy_target(hero, target_unit, d.get("range", 2.5) + 0.8)


func effect(match_node, d, _target_pos, target_unit) -> String:
	return HeroAbilities._strike(match_node, hero, d, target_unit)
