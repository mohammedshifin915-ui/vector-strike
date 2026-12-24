class_name CosmeticRegistry
extends RefCounted
## Modular outfits and bone-attached accessories for VECTOR STRIKE character customization.

const OUTFITS := {
	"outfit_default": {
		"id": "outfit_default",
		"name": "Standard Tactical",
		"jacket": Color(0.24, 0.27, 0.32),
		"pants": Color(0.18, 0.20, 0.23),
		"boots": Color(0.10, 0.10, 0.11),
		"roughness": 0.72,
	},
	"outfit_desert_tac": {
		"id": "outfit_desert_tac",
		"name": "Desert Jacket",
		"jacket": Color(0.56, 0.48, 0.34),
		"pants": Color(0.40, 0.35, 0.26),
		"boots": Color(0.22, 0.18, 0.14),
		"roughness": 0.78,
	},
	"outfit_arctic_ops": {
		"id": "outfit_arctic_ops",
		"name": "Arctic Ops Parka",
		"jacket": Color(0.68, 0.74, 0.80),
		"pants": Color(0.32, 0.36, 0.42),
		"boots": Color(0.14, 0.16, 0.18),
		"roughness": 0.68,
	},
	"outfit_urban_night": {
		"id": "outfit_urban_night",
		"name": "Urban Night Suit",
		"jacket": Color(0.14, 0.16, 0.19),
		"pants": Color(0.11, 0.12, 0.15),
		"boots": Color(0.08, 0.08, 0.09),
		"roughness": 0.62,
	},
	"outfit_ranger_casual": {
		"id": "outfit_ranger_casual",
		"name": "Ranger Military Shirt",
		"jacket": Color(0.26, 0.34, 0.24),
		"pants": Color(0.28, 0.26, 0.22),
		"boots": Color(0.18, 0.14, 0.11),
		"roughness": 0.80,
	},
	"outfit_crimson_elite": {
		"id": "outfit_crimson_elite",
		"name": "Crimson Strike",
		"jacket": Color(0.48, 0.16, 0.18),
		"pants": Color(0.15, 0.15, 0.18),
		"boots": Color(0.10, 0.10, 0.11),
		"roughness": 0.65,
	},
}

const ACCESSORIES := {
	"head": [
		{"id": "none", "name": "No Headgear"},
		{"id": "helmet_tactical", "name": "Tactical Helmet", "color": Color(0.22, 0.25, 0.22)},
		{"id": "cap_operator", "name": "Operator Cap", "color": Color(0.34, 0.30, 0.24)},
		{"id": "helmet_heavy", "name": "Ballistic Helmet", "color": Color(0.15, 0.17, 0.20)},
	],
	"face": [
		{"id": "none", "name": "No Eyewear/Mask"},
		{"id": "glasses_tactical", "name": "Tactical Glasses", "color": Color(0.12, 0.22, 0.30)},
		{"id": "mask_stealth", "name": "Stealth Mask", "color": Color(0.14, 0.15, 0.17)},
		{"id": "goggles_nvg", "name": "Combat Goggles", "color": Color(0.18, 0.42, 0.34)},
	],
	"back": [
		{"id": "none", "name": "No Backpack"},
		{"id": "pack_assault", "name": "Assault Backpack", "color": Color(0.28, 0.30, 0.24)},
		{"id": "pack_comms", "name": "Comms Radio Pack", "color": Color(0.20, 0.22, 0.25)},
	],
	"vest": [
		{"id": "none", "name": "No Tactical Vest"},
		{"id": "vest_plate", "name": "Plate Carrier", "color": Color(0.24, 0.26, 0.22)},
		{"id": "vest_light", "name": "Recon Chest Rig", "color": Color(0.32, 0.28, 0.22)},
	],
}


static func get_outfit(outfit_id: String) -> Dictionary:
	if not OUTFITS.has(outfit_id):
		return (OUTFITS["outfit_default"] as Dictionary).duplicate()
	return (OUTFITS[outfit_id] as Dictionary).duplicate()


static func get_all_outfits() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for oid: String in OUTFITS.keys():
		out.append((OUTFITS[oid] as Dictionary).duplicate())
	return out


static func get_accessories_for_slot(slot: String) -> Array:
	return (ACCESSORIES.get(slot, []) as Array).duplicate(true)


static func is_valid_accessory(slot: String, acc_id: String) -> bool:
	for entry: Dictionary in ACCESSORIES.get(slot, []):
		if str(entry.get("id", "")) == acc_id:
			return true
	return false


static func sanitize_loadout(raw: Dictionary) -> Dictionary:
	var cid := str(raw.get("character_id", "op_vanguard_m"))
	if not CharacterRegistry.is_valid_character(cid):
		cid = "op_vanguard_m"
	var oid := str(raw.get("outfit_id", "outfit_default"))
	if not OUTFITS.has(oid):
		oid = "outfit_default"
	var head_id := str(raw.get("head", "helmet_tactical"))
	if not is_valid_accessory("head", head_id):
		head_id = "none"
	var face_id := str(raw.get("face", "none"))
	if not is_valid_accessory("face", face_id):
		face_id = "none"
	var back_id := str(raw.get("back", "none"))
	if not is_valid_accessory("back", back_id):
		back_id = "none"
	var vest_id := str(raw.get("vest", "vest_plate"))
	if not is_valid_accessory("vest", vest_id):
		vest_id = "none"
	return {
		"character_id": cid,
		"outfit_id": oid,
		"head": head_id,
		"face": face_id,
		"back": back_id,
		"vest": vest_id,
	}
