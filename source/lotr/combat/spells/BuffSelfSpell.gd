extends "res://source/lotr/combat/Spell.gd"
## Stat buffs and healing on the hero.


func effect(_match_node, d, _target_pos, _target_unit) -> String:
	return HeroAbilities._buff_self(hero, d)
