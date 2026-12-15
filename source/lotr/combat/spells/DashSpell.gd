extends "res://source/lotr/combat/Spell.gd"
## A quick move toward a point.


func _init():
	animate = false


func effect(_match_node, d, target_pos, _target_unit) -> String:
	return HeroAbilities._dash(hero, d, target_pos)
