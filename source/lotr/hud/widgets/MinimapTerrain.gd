extends Node2D
## M4 / B3: the map drawn under the minimap's dots: meadow, the dirt roads, both cities, the
## forgotten tower sites and the troll pits and lairs. Drawn once (the map doesn't change);
## the fog of war mask sits on top of it.

const PX = 2.0  # minimap pixels per world metre (Minimap.MINIMAP_PIXELS_PER_WORLD_METER)
const MEADOW = Color("4d6b33")
const ROAD = Color("a08658")
const CITY = Color("c8b88a")

var lanes = []


func _v(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) * PX


func _draw():
	draw_rect(Rect2(Vector2.ZERO, Vector2(MapGen.SIZE, MapGen.SIZE) * PX), MEADOW)
	for lane in lanes:
		var pts = PackedVector2Array()
		for p in lane.points:
			pts.append(_v(p))
		draw_polyline(pts, ROAD, 3.2 * PX, true)
	for spawn in MapGen.spawn_points():
		draw_circle(_v(spawn), 14.0 * PX, Color(CITY, 0.55))
	for site in MapGen.tower_sites():
		draw_rect(Rect2(_v(site.pos) - Vector2(3, 3), Vector2(6, 6)), Color("d9d2bf"))
	for camp in MapGen.camp_sites():
		var color = Color("8a5a3a") if camp.camp == "troll" else Color("2f4a22")
		if camp.camp != "herd":
			draw_circle(_v(camp.pos), 3.5 * PX, color)
	draw_circle(_v(MapGen.boss_site()), 4.5 * PX, Color("7a2a20"))  # M8 boss pit
