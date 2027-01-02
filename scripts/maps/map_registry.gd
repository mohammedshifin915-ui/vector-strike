class_name MapRegistry
extends RefCounted
## Authoritative registry of playable VECTOR STRIKE arena maps.

const MAPS := {
	"arena_01": {
		"id": "arena_01",
		"name": "DUSTYARD",
		"description": "Green industrial military yard with warehouses, containers and balanced lanes.",
		"scene": "res://scenes/maps/dustyard/dustyard.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_dustyard.png",
	},
	"arena_02": {
		"id": "arena_02",
		"name": "SNOW BASE",
		"description": "Remote Arctic military installation with snowdrifts, hangar and research lab.",
		"scene": "res://scenes/maps/snow_base/snow_base.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_snow_base.png",
	},
	"arena_03": {
		"id": "arena_03",
		"name": "CITY ARENA",
		"description": "Modern urban combat zone with multi-storey buildings, parking deck and streets.",
		"scene": "res://scenes/maps/city_arena/city_arena.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_city_arena.png",
	},
	"arena_04": {
		"id": "arena_04",
		"name": "MILITARY BASE",
		"description": "Operational military base with central hangar, guard towers, fuel depot and APCs.",
		"scene": "res://scenes/maps/military_base/military_base.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_military_base.png",
	},
	"arena_05": {
		"id": "arena_05",
		"name": "JUNGLE RUINS",
		"description": "Dense tropical rainforest with ancient temple ruins, river crossings and abandoned research facility.",
		"scene": "res://scenes/maps/jungle_ruins/jungle_ruins.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_jungle_ruins.png",
	},
	"arena_06": {
		"id": "arena_06",
		"name": "SKYFALL AIRPORT",
		"description": "Overgrown abandoned international airport with terminal, aircraft hangar, runway and ATC tower.",
		"scene": "res://scenes/maps/skyfall_airport/arena_06_skyfall_airport.tscn",
		"preview": "res://assets/textures/ui/map_previews/preview_skyfall_airport.png",
	},
}

const ORDERED_IDS := ["arena_01", "arena_02", "arena_03", "arena_04", "arena_05", "arena_06"]


static func is_valid_map(map_id: String) -> bool:
	return MAPS.has(map_id)


static func is_valid_scene_path(scene_path: String) -> bool:
	for mid: String in ORDERED_IDS:
		if str(MAPS[mid]["scene"]) == scene_path:
			return true
	return false


static func get_map_scene(map_id: String) -> String:
	if not MAPS.has(map_id):
		return ""
	return str(MAPS[map_id]["scene"])


static func get_map_info(map_id: String) -> Dictionary:
	if not MAPS.has(map_id):
		return {}
	return (MAPS[map_id] as Dictionary).duplicate()


static func get_all_maps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mid: String in ORDERED_IDS:
		out.append((MAPS[mid] as Dictionary).duplicate())
	return out
