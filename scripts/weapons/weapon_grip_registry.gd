class_name WeaponGripRegistry
extends RefCounted
## Per-character and per-weapon grip, support-hand, and muzzle alignment specs.

const CHARACTER_GRIP_OFFSETS := {
	"op_vanguard_m": Vector3(0.015, 0.01, -0.02),
	"op_ghost_m": Vector3(0.012, 0.01, -0.02),
	"op_atlas_m": Vector3(0.024, 0.015, -0.025),
	"op_valkyrie_f": Vector3(0.008, 0.005, -0.015),
	"op_nova_f": Vector3(0.006, 0.005, -0.015),
	"op_kira_f": Vector3(0.008, 0.005, -0.015),
}

const WEAPON_SPECS := {
	"assault_rifle": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.02, -0.30),
		"muzzle_offset": Vector3(0.0, 0.09, -0.58),
		"sprint_rot_deg": Vector3(-16.0, 32.0, -14.0),
		"reload_rot_deg": Vector3(-24.0, 22.0, 18.0),
	},
	"bot_rifle": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.02, -0.30),
		"muzzle_offset": Vector3(0.0, 0.09, -0.58),
		"sprint_rot_deg": Vector3(-16.0, 32.0, -14.0),
		"reload_rot_deg": Vector3(-24.0, 22.0, 18.0),
	},
	"pistol": {
		"two_handed": false,
		"support_offset": Vector3(0.0, -0.02, -0.04),
		"muzzle_offset": Vector3(0.0, 0.08, -0.19),
		"sprint_rot_deg": Vector3(-22.0, 20.0, -10.0),
		"reload_rot_deg": Vector3(-28.0, 15.0, 20.0),
	},
	"shotgun": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.04, -0.36),
		"muzzle_offset": Vector3(0.0, 0.096, -0.62),
		"sprint_rot_deg": Vector3(-16.0, 34.0, -14.0),
		"reload_rot_deg": Vector3(-22.0, 24.0, 20.0),
	},
	"smg_viper": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.02, -0.26),
		"muzzle_offset": Vector3(0.0, 0.084, -0.41),
		"sprint_rot_deg": Vector3(-18.0, 28.0, -12.0),
		"reload_rot_deg": Vector3(-24.0, 20.0, 18.0),
	},
	"m80_marksman": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.04, -0.36),
		"muzzle_offset": Vector3(0.0, 0.09, -0.68),
		"sprint_rot_deg": Vector3(-14.0, 34.0, -14.0),
		"reload_rot_deg": Vector3(-20.0, 22.0, 18.0),
	},
	"sniper_vanguard": {
		"two_handed": true,
		"support_offset": Vector3(0.0, 0.04, -0.38),
		"muzzle_offset": Vector3(0.0, 0.092, -0.84),
		"sprint_rot_deg": Vector3(-12.0, 36.0, -14.0),
		"reload_rot_deg": Vector3(-18.0, 22.0, 18.0),
	},
}


static func get_character_grip_offset(character_id: String) -> Vector3:
	return CHARACTER_GRIP_OFFSETS.get(character_id, Vector3(0.012, 0.008, -0.018)) as Vector3


static func get_weapon_spec(weapon_id: String) -> Dictionary:
	return (WEAPON_SPECS.get(weapon_id, WEAPON_SPECS["assault_rifle"]) as Dictionary)


static func get_muzzle_offset(weapon_id: String) -> Vector3:
	return get_weapon_spec(weapon_id).get("muzzle_offset", Vector3(0.0, 0.09, -0.58)) as Vector3
