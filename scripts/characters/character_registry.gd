class_name CharacterRegistry
extends RefCounted
## Authoritative registry of selectable VECTOR STRIKE characters (3 Male, 3 Female realistic human operators).

const CHARACTERS := {
	"op_vanguard_m": {
		"id": "op_vanguard_m",
		"name": "VANGUARD",
		"gender": "MALE",
		"bio": "Frontline tactical breacher equipped with olive plate carrier and combat comms.",
		"model_path": "res://assets/characters/humans/op_vanguard_m.glb",
		"body_scale": Vector3(1.0, 1.0, 1.0),
		"primary_tint": Color(0.28, 0.33, 0.24),
		"gear_tint": Color(0.20, 0.24, 0.18),
		"signature_gear": "breacher_pads",
		"default_outfit": "outfit_default",
	},
	"op_ghost_m": {
		"id": "op_ghost_m",
		"name": "SPECTRE",
		"gender": "MALE",
		"bio": "Recon specialist trained for urban infiltration and long-range overwatch.",
		"model_path": "res://assets/characters/humans/op_ghost_m.glb",
		"body_scale": Vector3(0.99, 1.0, 0.99),
		"primary_tint": Color(0.22, 0.26, 0.32),
		"gear_tint": Color(0.16, 0.20, 0.26),
		"signature_gear": "recon_comms",
		"default_outfit": "outfit_default",
	},
	"op_atlas_m": {
		"id": "op_atlas_m",
		"name": "ATLAS",
		"gender": "MALE",
		"bio": "Heavy assault operator outfitted for arid desert operations.",
		"model_path": "res://assets/characters/humans/op_atlas_m.glb",
		"body_scale": Vector3(1.03, 1.01, 1.02),
		"primary_tint": Color(0.54, 0.46, 0.32),
		"gear_tint": Color(0.36, 0.31, 0.22),
		"signature_gear": "heavy_pauldrons",
		"default_outfit": "outfit_default",
	},
	"op_valkyrie_f": {
		"id": "op_valkyrie_f",
		"name": "VALKYRIE",
		"gender": "FEMALE",
		"bio": "High-mobility assault operative specialized in rapid flanking.",
		"model_path": "res://assets/characters/humans/op_valkyrie_f.glb",
		"body_scale": Vector3(1.0, 1.0, 1.0),
		"primary_tint": Color(0.42, 0.48, 0.54),
		"gear_tint": Color(0.24, 0.28, 0.34),
		"signature_gear": "tactical_belt",
		"default_outfit": "outfit_default",
	},
	"op_nova_f": {
		"id": "op_nova_f",
		"name": "NOVA",
		"gender": "FEMALE",
		"bio": "Close-quarters strike specialist with agile stealth tactical loadout.",
		"model_path": "res://assets/characters/humans/op_nova_f.glb",
		"body_scale": Vector3(0.99, 1.01, 0.99),
		"primary_tint": Color(0.24, 0.22, 0.26),
		"gear_tint": Color(0.18, 0.17, 0.20),
		"signature_gear": "stealth_rig",
		"default_outfit": "outfit_default",
	},
	"op_kira_f": {
		"id": "op_kira_f",
		"name": "KIRA",
		"gender": "FEMALE",
		"bio": "Field tactical specialist equipped with ranger combat fatigues and plate armor.",
		"model_path": "res://assets/characters/humans/op_kira_f.glb",
		"body_scale": Vector3(1.0, 1.0, 1.0),
		"primary_tint": Color(0.32, 0.38, 0.26),
		"gear_tint": Color(0.24, 0.29, 0.20),
		"signature_gear": "ranger_kit",
		"default_outfit": "outfit_default",
	},
}

const ORDERED_IDS := [
	"op_vanguard_m",
	"op_ghost_m",
	"op_atlas_m",
	"op_valkyrie_f",
	"op_nova_f",
	"op_kira_f",
]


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
