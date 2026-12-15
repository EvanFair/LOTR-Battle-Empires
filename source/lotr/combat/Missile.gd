class_name Missile
extends Node3D
## A7: host-side missiles and telegraphed areas. Skillshots fly at a set speed and hit only the
## units they actually reach, so they can be dodged; ground areas show a warning ring to everyone
## first and land after a short delay. Hits run on the host only; clients get the visuals through
## LotrMatch.fx ("skillshot" with the flight speed, "telegraph" with the delay).
##
##   Missile.line(hero, start, dir, range, width, pierce, on_hit)   # on_hit(target)
##   Missile.telegraph(hero, point, radius, delay, on_land)          # on_land(point)

const SPEED = 22.0  # skillshot flight speed, units per second (clients draw at the same speed)
const TELEGRAPH_TIME = 0.5  # default warning time for ground areas, seconds

var owner_unit = null
var dir = Vector3.FORWARD
var travelled = 0.0
var max_range = 10.0
var half_width = 0.5
var pierce = false
var on_hit: Callable
var _hit = {}
# telegraph mode
var land_at = -1.0
var radius = 0.0
var on_land: Callable


static func line(hero, start: Vector3, direction: Vector3, reach: float, width: float, pierces: bool, callback: Callable):
	var m = Missile.new()
	m.owner_unit = hero
	m.dir = Vector3(direction.x, 0.0, direction.z).normalized()
	m.max_range = reach
	m.half_width = width * 0.5
	m.pierce = pierces
	m.on_hit = callback
	hero.get_tree().get_first_node_in_group("lotr_match").add_child(m)
	m.global_position = Vector3(start.x, 0.0, start.z)
	return m


static func telegraph(hero, point: Vector3, area_radius: float, delay: float, callback: Callable):
	var m = Missile.new()
	m.owner_unit = hero
	m.radius = area_radius
	m.land_at = GameData.now() + delay
	m.on_land = callback
	hero.get_tree().get_first_node_in_group("lotr_match").add_child(m)
	m.global_position = Vector3(point.x, 0.0, point.z)
	return m


func _physics_process(delta):
	if owner_unit == null or not is_instance_valid(owner_unit):
		queue_free()
		return
	if land_at >= 0.0:
		if GameData.now() >= land_at:
			on_land.call(global_position)
			queue_free()
		return
	var step = minf(SPEED * delta, max_range - travelled)
	var a = global_position
	var b = a + dir * step
	var hits = []
	for enemy in Combat.enemies_in_radius(owner_unit, (a + b) * 0.5, step * 0.5 + half_width + 1.0, get_tree()):
		if _hit.has(enemy.get_instance_id()):
			continue
		var p = Vector2(enemy.global_position.x, enemy.global_position.z)
		var closest = Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		var r = enemy.get("radius")
		if p.distance_to(closest) <= half_width + (r if r != null else 0.4):
			hits.append([a.distance_to(enemy.global_position), enemy])
	hits.sort_custom(func(x, y): return x[0] < y[0])
	for h in hits:
		_hit[h[1].get_instance_id()] = true
		on_hit.call(h[1])
		if not pierce:
			queue_free()
			return
	global_position = b
	travelled += step
	if travelled >= max_range - 0.001:
		queue_free()
