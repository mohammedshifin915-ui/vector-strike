class_name CharacterRegistry
extends RefCounted
## Authoritative registry of selectable VECTOR STRIKE characters (Male & Female operators).

const CHARACTERS := {
	"op_vanguard_m": {
		"id": "op_vanguard_m",
		"name": "VANGUARD",
		"gender": "MALE",
		"bio": "Frontline tactical breacher equipped with armored combat gear.",
		"model_path": "res://assets/characters/swat_operator.glb",
		"body_scale": Vector3(1.0, 1.0, 1.0),
		"primary_tint": Color(0.24, 0.28, 0.34),
		"default_outfit": "outfit_default",
	},
	"op_ghost_m": {
		"id": "op_ghost_m",
		"name": "SPECTRE",
		"gender": "MALE",
		"bio": "Recon specialist trained for urban infiltration and long-range overwatch.",
		"model_path": "res://assets/characters/bot_trooper.glb",
		"body_scale": Vector3(1.03, 1.01, 1.03),
		"primary_tint": Color(0.32, 0.30, 0.25),
		"default_outfit": "outfit_urban_night",
	},
	"op_valkyrie_f": {
		"id": "op_valkyrie_f",
		"name": "VALKYRIE",
		"gender": "FEMALE",
		"bio": "High-mobility assault operative specialized in rapid flanking.",
		"model_path": "res://assets/characters/swat_operator.glb",
		"body_scale": Vector3(0.93, 0.98, 0.93),
		"primary_tint": Color(0.20, 0.34, 0.44),
		"default_outfit": "outfit_arctic_ops",
	},
	"op_nova_f": {
		"id": "op_nova_f",
		"name": "NOVA",
		"gender": "FEMALE",
		"bio": "Close-quarters strike specialist with agile tactical loadout.",
		"model_path": "res://assets/characters/bot_trooper.glb",
		"body_scale": Vector3(0.91, 0.97, 0.91),
		"primary_tint": Color(0.46, 0.20, 0.22),
		"default_outfit": "outfit_crimson_elite",
	},
}

const ORDERED_IDS := ["op_vanguard_m", "op_ghost_m", "op_valkyrie_f", "op_nova_f"]


static func is_valid_character(char_id: String) -> bool:
	return CHARACTERS.has(char_id)


static func get_character(char_id: String) -> Dictionary:
	if not CHARACTERS.has(char_id):
		return (CHARACTERS["op_vanguard_m"] as Dictionary).duplicate()
	return (CHARACTERS[char_id] as Dictionary).duplicate()


static func get_all_characters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid: String in ORDERED_IDS:
		out.append((CHARACTERS[cid] as Dictionary).duplicate())
	return out
