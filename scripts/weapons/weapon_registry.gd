class_name WeaponRegistry
extends RefCounted
## Authoritative registry of all VECTOR STRIKE weapons (AR, Pistol, Shotgun, SMG, M80 Marksman, Sniper).

const WEAPON_PATHS := {
	"assault_rifle": "res://resources/weapons/weapon_assault_rifle.tres",
	"pistol": "res://resources/weapons/weapon_pistol.tres",
	"shotgun": "res://resources/weapons/weapon_shotgun.tres",
	"smg_viper": "res://resources/weapons/weapon_smg.tres",
	"m80_marksman": "res://resources/weapons/weapon_m80.tres",
	"sniper_vanguard": "res://resources/weapons/weapon_sniper.tres",
}

const ORDERED_IDS := [
	"assault_rifle",
	"pistol",
	"shotgun",
	"smg_viper",
	"m80_marksman",
	"sniper_vanguard",
]

static var _cache: Dictionary = {}


static func is_valid_weapon(weapon_id: String) -> bool:
	return WEAPON_PATHS.has(weapon_id)


static func get_weapon(weapon_id: String) -> WeaponData:
	if not WEAPON_PATHS.has(weapon_id):
		return null
	if _cache.has(weapon_id):
		return _cache[weapon_id] as WeaponData
	var w := ResourceLoader.load(str(WEAPON_PATHS[weapon_id])) as WeaponData
	if w != null:
		_cache[weapon_id] = w
	return w


static func get_all_weapon_ids() -> Array[String]:
	var out: Array[String] = []
	for wid: String in ORDERED_IDS:
		out.append(wid)
	return out
