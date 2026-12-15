extends "res://source/lotr/combat/Spell.gd"
## Jump to a point and hit everything around the landing spot.


func _init():
	animate = false


func effect(match_node, d, target_pos, _target_unit) -> String:
	return HeroAbilities._leap(match_node, hero, d, target_pos)
